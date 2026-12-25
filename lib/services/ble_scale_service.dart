import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/scale_packet.dart';

enum BleScannerStatus {
  idle,
  requestingPermission,
  bluetoothOff,
  permissionDenied,
  scanning,
  error,
}

/// Passive BLE advertisement scanner for Xiaomi Mi Body Composition Scale 2 (XMTZC05HM).
///
/// Streams every advertisement packet immediately (including unstable in-flight
/// weights) so the UI can render fluid real-time weight updates and balance tests.
class BleScaleService {
  BleScaleService();

  static final Guid _uuid181B = Guid('0000181b-0000-1000-8000-00805f9b34fb');
  static final Guid _uuid181D = Guid('0000181d-0000-1000-8000-00805f9b34fb');

  final StreamController<ScalePacket> _packetController =
      StreamController<ScalePacket>.broadcast();
  final StreamController<BleScannerStatus> _statusController =
      StreamController<BleScannerStatus>.broadcast();

  Stream<ScalePacket> get packets => _packetController.stream;
  Stream<BleScannerStatus> get statusStream => _statusController.stream;

  BleScannerStatus _status = BleScannerStatus.idle;
  BleScannerStatus get status => _status;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  StreamSubscription<List<ScanResult>>? _scanSub;
  StreamSubscription<BluetoothAdapterState>? _adapterSub;
  Timer? _restartWatchdog;
  bool _disposed = false;
  bool _simulating = false;

  /// Tracks the latest processed ScanResult.timeStamp per BLE device ID.
  /// FlutterBluePlus.onScanResults re-emits the cumulative list of all seen
  /// devices whenever ANY nearby BLE device advertises; filtering by timestamp
  /// ensures we only emit genuinely new packets from the scale itself.
  final Map<String, DateTime> _lastSeenResultTs = {};

  /// Tracks the last raw payload hex per device so repeated identical idle
  /// `weightRemoved` keepalive broadcasts from XMTZC05HM don't spam diagnostics.
  final Map<String, String> _lastIdleRawHex = {};

  void _setStatus(BleScannerStatus next, {String? error}) {
    _status = next;
    _errorMessage = error;
    if (!_statusController.isClosed) {
      _statusController.add(next);
    }
  }

  Future<bool> _ensurePermissions() async {
    if (kIsWeb) return false;
    if (Platform.isAndroid) {
      _setStatus(BleScannerStatus.requestingPermission);
      final statuses = await [
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
        Permission.locationWhenInUse,
      ].request();

      final scanOk = statuses[Permission.bluetoothScan]?.isGranted == true ||
          statuses[Permission.bluetoothScan]?.isLimited == true;
      final locOk = statuses[Permission.locationWhenInUse]?.isGranted == true;
      // On Android 12+, bluetoothScan is sufficient; on Android <=11, location is required.
      if (!scanOk && !locOk) {
        _setStatus(
          BleScannerStatus.permissionDenied,
          error: '请授予定位/附近设备蓝牙扫描权限以接收体脂秤广播',
        );
        return false;
      }
      return true;
    }
    return true;
  }

  Future<void> startScanning() async {
    if (_disposed) return;
    if (kIsWeb) {
      _setStatus(
        BleScannerStatus.error,
        error: 'Web 环境不支持被动扫描广播，请在 Android / iOS / macOS 运行',
      );
      return;
    }

    try {
      final supported = await FlutterBluePlus.isSupported;
      if (!supported) {
        _setStatus(
          BleScannerStatus.error,
          error: '当前设备不支持低功耗蓝牙 (BLE)',
        );
        return;
      }

      final ok = await _ensurePermissions();
      if (!ok) return;

      _adapterSub?.cancel();
      _adapterSub = FlutterBluePlus.adapterState.listen((state) {
        if (state == BluetoothAdapterState.on) {
          _beginRawScan();
        } else if (state == BluetoothAdapterState.off) {
          _setStatus(
            BleScannerStatus.bluetoothOff,
            error: '系统蓝牙已关闭，请开启蓝牙后自动恢复监听',
          );
        } else if (state == BluetoothAdapterState.unauthorized) {
          _setStatus(
            BleScannerStatus.permissionDenied,
            error: '未获得系统蓝牙权限，请在系统设置中允许访问蓝牙',
          );
        }
      });

      final current = await FlutterBluePlus.adapterState.first.timeout(
        const Duration(seconds: 3),
        onTimeout: () => BluetoothAdapterState.unknown,
      );
      if (current == BluetoothAdapterState.on) {
        await _beginRawScan();
      } else if (current == BluetoothAdapterState.off) {
        _setStatus(
          BleScannerStatus.bluetoothOff,
          error: '系统蓝牙未开启，打开后即可自动捕捉体脂秤信号',
        );
      } else {
        // Attempt scan anyway; platform adapter stream will update status
        await _beginRawScan();
      }
    } catch (e) {
      _setStatus(BleScannerStatus.error, error: '蓝牙初始化失败：$e');
    }
  }

  Future<void> _beginRawScan() async {
    if (_disposed) return;
    try {
      await _scanSub?.cancel();
      _scanSub = FlutterBluePlus.onScanResults.listen(
        _handleScanResults,
        onError: (Object err) {
          _setStatus(BleScannerStatus.error, error: '蓝牙监听异常：$err');
        },
      );

      await FlutterBluePlus.startScan(
        continuousUpdates: true,
        continuousDivisor: 1,
        androidScanMode: AndroidScanMode.lowLatency,
        androidUsesFineLocation: false,
      );
      _setStatus(BleScannerStatus.scanning);

      // Android throttles very long uninterrupted BLE scans (~25-30 min).
      // Refresh gently every 18 minutes while active.
      _restartWatchdog?.cancel();
      _restartWatchdog = Timer.periodic(const Duration(minutes: 18), (_) async {
        if (_disposed || _status != BleScannerStatus.scanning) return;
        try {
          await FlutterBluePlus.stopScan();
          await Future<void>.delayed(const Duration(milliseconds: 300));
          await FlutterBluePlus.startScan(
            continuousUpdates: true,
            continuousDivisor: 1,
            androidScanMode: AndroidScanMode.lowLatency,
            androidUsesFineLocation: false,
          );
        } catch (_) {}
      });
    } catch (e) {
      _setStatus(BleScannerStatus.error, error: '启动蓝牙扫描失败：$e');
    }
  }

  void _handleScanResults(List<ScanResult> results) {
    for (final r in results) {
      final adv = r.advertisementData;
      final sd = adv.serviceData;
      if (sd.isEmpty) continue;

      final deviceId = r.device.remoteId.str;
      final prevTs = _lastSeenResultTs[deviceId];
      if (prevTs != null && !r.timeStamp.isAfter(prevTs)) {
        // Stale cached ScanResult re-emitted due to another unrelated BLE device
        continue;
      }

      final name = adv.advName.isNotEmpty
          ? adv.advName
          : r.device.platformName;

      ScalePacket? packet;
      for (final entry in sd.entries) {
        final keyStr = entry.key.str.toLowerCase();
        if (entry.key == _uuid181B || keyStr == '181b') {
          packet = ScalePacket.parse181B(
            entry.value,
            deviceName: name.isEmpty ? 'MIBFS' : name,
            deviceId: deviceId,
            rssi: r.rssi,
          );
          break;
        } else if (entry.key == _uuid181D || keyStr == '181d') {
          packet = ScalePacket.parse181D(
            entry.value,
            deviceName: name.isEmpty ? 'MI_SCALE' : name,
            deviceId: deviceId,
            rssi: r.rssi,
          );
          break;
        }
      }

      if (packet != null && !_packetController.isClosed) {
        _lastSeenResultTs[deviceId] = r.timeStamp;

        // XMTZC05HM periodically repeats the exact same `weightRemoved=true`
        // keepalive frame while sitting idle on the floor. Emit the first one
        // so the weighing session closes cleanly, then suppress identical repeats.
        if (packet.weightRemoved) {
          if (_lastIdleRawHex[deviceId] == packet.rawHex) {
            continue;
          }
          _lastIdleRawHex[deviceId] = packet.rawHex;
        } else {
          _lastIdleRawHex.remove(deviceId);
        }

        _packetController.add(packet);
      }
    }
  }

  Future<void> stopScanning() async {
    _restartWatchdog?.cancel();
    await _scanSub?.cancel();
    _lastSeenResultTs.clear();
    _lastIdleRawHex.clear();
    try {
      await FlutterBluePlus.stopScan();
    } catch (_) {}
    if (_status == BleScannerStatus.scanning) {
      _setStatus(BleScannerStatus.idle);
    }
  }

  /// Build synthetic 13-byte 0x181B payload matching real XMTZC05HM firmware format.
  static List<int> buildMock181BBytes({
    required double weightKg,
    int? impedance,
    required bool stabilized,
    bool weightRemoved = false,
  }) {
    final now = DateTime.now();
    const ctrl0 = 0x02; // kg
    var ctrl1 = 0x00;
    if (stabilized) ctrl1 |= (1 << 5);
    if (impedance != null) ctrl1 |= (1 << 1);
    if (weightRemoved) ctrl1 |= (1 << 7);

    final rawW = (weightKg * 200.0).round().clamp(0, 65535);
    final rawImp = (impedance ?? 0).clamp(0, 65535);

    return <int>[
      ctrl0,
      ctrl1,
      now.year & 0xFF,
      (now.year >> 8) & 0xFF,
      now.month,
      now.day,
      now.hour,
      now.minute,
      now.second,
      rawImp & 0xFF,
      (rawImp >> 8) & 0xFF,
      rawW & 0xFF,
      (rawW >> 8) & 0xFF,
    ];
  }

  /// Simulate a realistic human weighing stream (ticking -> stabilized -> impedance).
  Future<void> simulateHumanWeighing({
    required double targetWeightKg,
    int targetImpedance = 495,
    bool withImpedance = true,
  }) async {
    if (_simulating || _disposed) return;
    _simulating = true;
    try {
      final rng = math.Random();
      final ramp = <double>[
        targetWeightKg * 0.28,
        targetWeightKg * 0.61,
        targetWeightKg * 0.89,
        targetWeightKg + 0.65,
        targetWeightKg - 0.32,
        targetWeightKg + 0.18,
        targetWeightKg - 0.08,
        targetWeightKg + 0.04,
        targetWeightKg,
      ];

      for (final w in ramp) {
        if (_disposed) return;
        final raw = buildMock181BBytes(
          weightKg: double.parse(w.toStringAsFixed(2)),
          stabilized: false,
        );
        final pkt = ScalePacket.parse181B(
          raw,
          deviceName: 'MIBFS (模拟)',
          deviceId: 'SIM-XMTZC05HM',
          rssi: -52 - rng.nextInt(6),
          isSimulated: true,
        );
        if (pkt != null) _packetController.add(pkt);
        await Future<void>.delayed(const Duration(milliseconds: 190));
      }

      // Stabilized, now measuring impedance
      for (var i = 0; i < 4; i++) {
        if (_disposed) return;
        final raw = buildMock181BBytes(
          weightKg: targetWeightKg,
          stabilized: true,
        );
        final pkt = ScalePacket.parse181B(
          raw,
          deviceName: 'MIBFS (模拟)',
          deviceId: 'SIM-XMTZC05HM',
          rssi: -53,
          isSimulated: true,
        );
        if (pkt != null) _packetController.add(pkt);
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }

      if (withImpedance) {
        final rawDone = buildMock181BBytes(
          weightKg: targetWeightKg,
          impedance: targetImpedance,
          stabilized: true,
        );
        final pktDone = ScalePacket.parse181B(
          rawDone,
          deviceName: 'MIBFS (模拟)',
          deviceId: 'SIM-XMTZC05HM',
          rssi: -51,
          isSimulated: true,
        );
        if (pktDone != null) _packetController.add(pktDone);
      }

      await Future<void>.delayed(const Duration(milliseconds: 900));
      final rawOff = buildMock181BBytes(
        weightKg: 0,
        stabilized: false,
        weightRemoved: true,
      );
      final pktOff = ScalePacket.parse181B(
        rawOff,
        deviceName: 'MIBFS (模拟)',
        deviceId: 'SIM-XMTZC05HM',
        rssi: -55,
        isSimulated: true,
      );
      if (pktOff != null) _packetController.add(pktOff);
    } finally {
      _simulating = false;
    }
  }

  /// Simulate small object weighing (e.g. parcel / cat / coffee beans: 0.1kg..9.9kg).
  Future<void> simulateSmallObjectWeighing({
    required double targetWeightKg,
  }) async {
    if (_simulating || _disposed) return;
    _simulating = true;
    try {
      final steps = [
        targetWeightKg * 0.45,
        targetWeightKg * 1.08,
        targetWeightKg * 0.97,
        targetWeightKg,
      ];
      for (var i = 0; i < steps.length; i++) {
        if (_disposed) return;
        final raw = buildMock181BBytes(
          weightKg: double.parse(steps[i].toStringAsFixed(3)),
          stabilized: i == steps.length - 1,
        );
        final pkt = ScalePacket.parse181B(
          raw,
          deviceName: 'MIBFS (模拟)',
          deviceId: 'SIM-XMTZC05HM',
          rssi: -49,
          isSimulated: true,
        );
        if (pkt != null) _packetController.add(pkt);
        await Future<void>.delayed(const Duration(milliseconds: 220));
      }
    } finally {
      _simulating = false;
    }
  }

  /// Simulate a closed-eye single-foot balance test sequence.
  Future<void> simulateBalanceSequence({
    required double userWeightKg,
    int holdSeconds = 12,
  }) async {
    if (_simulating || _disposed) return;
    _simulating = true;
    try {
      final rng = math.Random();
      final totalTicks = holdSeconds * 5; // 200ms per packet
      for (var i = 0; i < totalTicks; i++) {
        if (_disposed) return;
        // Realistic subtle vertical force oscillation during single-foot stand
        final wobble = (math.sin(i * 0.45) * 0.42) +
            (rng.nextDouble() - 0.5) * 0.55;
        final w = (userWeightKg + wobble).clamp(15.0, 200.0);
        final raw = buildMock181BBytes(
          weightKg: double.parse(w.toStringAsFixed(2)),
          stabilized: false,
        );
        final pkt = ScalePacket.parse181B(
          raw,
          deviceName: 'MIBFS (模拟)',
          deviceId: 'SIM-XMTZC05HM',
          rssi: -50,
          isSimulated: true,
        );
        if (pkt != null) _packetController.add(pkt);
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }

      // Other foot touches floor -> sudden sharp drop triggers stop!
      final dropRaw = buildMock181BBytes(
        weightKg: double.parse((userWeightKg * 0.42).toStringAsFixed(2)),
        stabilized: false,
      );
      final dropPkt = ScalePacket.parse181B(
        dropRaw,
        deviceName: 'MIBFS (模拟)',
        deviceId: 'SIM-XMTZC05HM',
        rssi: -51,
        isSimulated: true,
      );
      if (dropPkt != null) _packetController.add(dropPkt);

      await Future<void>.delayed(const Duration(milliseconds: 250));
      final offRaw = buildMock181BBytes(
        weightKg: 0,
        stabilized: false,
        weightRemoved: true,
      );
      final offPkt = ScalePacket.parse181B(
        offRaw,
        deviceName: 'MIBFS (模拟)',
        deviceId: 'SIM-XMTZC05HM',
        rssi: -53,
        isSimulated: true,
      );
      if (offPkt != null) _packetController.add(offPkt);
    } finally {
      _simulating = false;
    }
  }

  Future<void> dispose() async {
    _disposed = true;
    await stopScanning();
    await _adapterSub?.cancel();
    await _packetController.close();
    await _statusController.close();
  }
}
