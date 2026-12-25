import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/theme/app_theme.dart';
import '../models/body_metrics.dart';
import '../models/measurement_record.dart';
import '../models/scale_packet.dart';
import '../models/user_profile.dart';
import 'ai_advisor_service.dart';
import 'ble_scale_service.dart';
import 'database_service.dart';

/// Represents a weigh-in whose owner could not be unambiguously matched automatically.
class PendingUserAssignment {
  const PendingUserAssignment({
    required this.weightKg,
    required this.impedance,
    required this.rawHex,
    required this.source,
    required this.recordedAt,
    required this.candidateUsers,
    required this.reason,
  });

  final double weightKg;
  final int? impedance;
  final String rawHex;
  final String source;
  final DateTime recordedAt;
  final List<UserProfile> candidateUsers;
  final String reason;
}

/// Snapshot enabling one-tap Undo when frequent weigh-ins are merged.
class MergeUndoEvent {
  const MergeUndoEvent({
    required this.mergedRecordId,
    required this.previousSnapshot,
    required this.newWeightKg,
    required this.newImpedance,
    required this.newRecordedAt,
    required this.newSource,
    required this.newRawHex,
    required this.mergedCount,
  });

  final int mergedRecordId;
  final MeasurementRecord previousSnapshot;
  final double newWeightKg;
  final int? newImpedance;
  final DateTime newRecordedAt;
  final String newSource;
  final String newRawHex;
  final int mergedCount;
}

enum BalancePhase { idle, waitingForFoot, balancing, finished }

class AppController extends ChangeNotifier {
  AppController({
    required this.db,
    required this.ble,
  });

  final DatabaseService db;
  final BleScaleService ble;

  // --- Preferences & Theme ---
  ThemeMode _themeMode = ThemeMode.system;
  ThemeMode get themeMode => _themeMode;

  AppAccentPreset _accentPreset = AppAccentPreset.teal;
  AppAccentPreset get accentPreset => _accentPreset;

  WeightUnit _unit = WeightUnit.kg;
  WeightUnit get unit => _unit;

  /// Frequent weigh-in merge window in minutes (0 = disabled).
  int _mergeWindowMinutes = 5;
  int get mergeWindowMinutes => _mergeWindowMinutes;

  // --- AI Health Advisor Configuration ---
  final AiAdvisorService aiService = const AiAdvisorService();
  AiConfig _aiConfig = const AiConfig();
  AiConfig get aiConfig => _aiConfig;

  AiHealthReport? _lastAiReport;
  AiHealthReport? get lastAiReport => _lastAiReport;

  void setLastAiReport(AiHealthReport? report) {
    _lastAiReport = report;
    notifyListeners();
  }

  /// Auto-route weights under this threshold (kg) to Small Object mode.
  static const double smallObjectThresholdKg = 10.0;

  // --- Data State ---
  bool _initialized = false;
  bool get initialized => _initialized;

  List<UserProfile> _users = [];
  List<UserProfile> get users => List.unmodifiable(_users);

  int _activeUserId = 1;
  UserProfile get activeUser {
    for (final u in _users) {
      if (u.id == _activeUserId) return u;
    }
    return _users.first;
  }

  List<MeasurementRecord> _allMeasurements = [];
  List<MeasurementRecord> get activeUserMeasurements => _allMeasurements
      .where((m) => m.userId == activeUser.id)
      .toList(growable: false);

  List<BalanceRecord> _allBalanceRecords = [];
  List<BalanceRecord> get activeUserBalanceRecords => _allBalanceRecords
      .where((b) => b.userId == activeUser.id)
      .toList(growable: false);

  List<SmallObjectRecord> _smallObjects = [];
  List<SmallObjectRecord> get smallObjects => List.unmodifiable(_smallObjects);

  // --- Live Weighing Stream State ---
  BleScannerStatus _bleStatus = BleScannerStatus.idle;
  BleScannerStatus get bleStatus => _bleStatus;
  String? get bleError => ble.errorMessage;

  ScaleReadingStage _liveStage = ScaleReadingStage.idle;
  ScaleReadingStage get liveStage => _liveStage;

  double? _liveWeightKg;
  double? get liveWeightKg => _liveWeightKg;

  int? _liveImpedance;
  int? get liveImpedance => _liveImpedance;

  /// Rolling live samples for real-time animated waveform while stepping on scale.
  final List<double> _liveWaveSamples = [];
  List<double> get liveWaveSamples => List.unmodifiable(_liveWaveSamples);

  final List<ScalePacket> _recentPackets = [];
  List<ScalePacket> get recentPackets => List.unmodifiable(_recentPackets);
  int _totalPacketCount = 0;
  int get totalPacketCount => _totalPacketCount;

  /// Active tab index (0: Scale, 1: Trends, 2: Balance, 3: Tools)
  int _activeTabIndex = 0;
  int get activeTabIndex => _activeTabIndex;

  void setActiveTab(int index) {
    if (_activeTabIndex == index) return;
    _activeTabIndex = index;
    notifyListeners();
  }

  // --- Small Object Mode State ---
  double _smallObjectRawKg = 0.0;
  double get smallObjectRawKg => _smallObjectRawKg;

  double _tareWeightKg = 0.0;
  double get tareWeightKg => _tareWeightKg;

  double get smallObjectNetKg =>
      math.max(0.0, _smallObjectRawKg - _tareWeightKg);

  bool _smallObjectStabilized = false;
  bool get smallObjectStabilized => _smallObjectStabilized;

  // --- Balance Test State ---
  BalancePhase _balancePhase = BalancePhase.idle;
  BalancePhase get balancePhase => _balancePhase;

  int _balanceElapsedMs = 0;
  int get balanceElapsedMs => _balanceElapsedMs;

  double _balanceCurrentWeightKg = 0.0;
  double get balanceCurrentWeightKg => _balanceCurrentWeightKg;

  final List<double> _balanceWaveSamples = [];
  List<double> get balanceWaveSamples => List.unmodifiable(_balanceWaveSamples);

  BalanceRecord? _lastBalanceResult;
  BalanceRecord? get lastBalanceResult => _lastBalanceResult;

  Timer? _balanceClockTimer;
  DateTime? _balanceStartedAt;
  double _balanceTargetWeightKg = 65.0;
  final List<double> _balanceForceSamples = [];
  String _balanceSource = 'ble';

  // --- Multi-User Ambiguity & Merge Undo Events ---
  PendingUserAssignment? _pendingAssignment;
  PendingUserAssignment? get pendingAssignment => _pendingAssignment;

  final StreamController<String> _toastController =
      StreamController<String>.broadcast();
  Stream<String> get toasts => _toastController.stream;

  final StreamController<MergeUndoEvent> _mergeUndoController =
      StreamController<MergeUndoEvent>.broadcast();
  Stream<MergeUndoEvent> get mergeUndoEvents => _mergeUndoController.stream;

  // --- Weighing Session State Machine internals ---
  StreamSubscription<ScalePacket>? _packetSub;
  StreamSubscription<BleScannerStatus>? _bleStatusSub;
  Timer? _idleResetTimer;
  Timer? _stabilizedFallbackTimer;
  ScalePacket? _pendingStabilizedPacket;
  bool _sessionSavedFull = false;
  bool _sessionSavedWeightOnly = false;
  DateTime? _lastSavedAt;
  String? _lastSavedSig;

  Future<void> init({bool startBle = true}) async {
    final prefs = await SharedPreferences.getInstance();
    final themeIdx = prefs.getInt('theme_mode') ?? 0;
    _themeMode = ThemeMode.values[themeIdx.clamp(0, ThemeMode.values.length - 1)];
    final accentIdx = prefs.getInt('accent_preset') ?? 0;
    _accentPreset = AppAccentPreset
        .values[accentIdx.clamp(0, AppAccentPreset.values.length - 1)];
    _unit = prefs.getString('unit') == 'jin' ? WeightUnit.jin : WeightUnit.kg;
    _mergeWindowMinutes = prefs.getInt('merge_window_minutes') ?? 5;
    _activeUserId = prefs.getInt('active_user_id') ?? 1;

    final aiPresetIdx = prefs.getInt('ai_preset') ?? 0;
    final aiPreset = AiProviderPreset
        .values[aiPresetIdx.clamp(0, AiProviderPreset.values.length - 1)];
    _aiConfig = AiConfig(
      preset: aiPreset,
      baseUrl: prefs.getString('ai_base_url') ?? aiPreset.defaultBaseUrl,
      model: prefs.getString('ai_model') ?? aiPreset.defaultModel,
      apiKey: prefs.getString('ai_api_key') ?? '',
    );

    await _reloadAllFromDb();

    _bleStatusSub = ble.statusStream.listen((st) {
      _bleStatus = st;
      notifyListeners();
    });
    _packetSub = ble.packets.listen(_onBlePacket);

    _initialized = true;
    notifyListeners();

    if (startBle) {
      unawaited(ble.startScanning());
    }
  }

  Future<void> _reloadAllFromDb() async {
    _users = await db.getUsers();
    if (_users.isEmpty) {
      final created = await db.insertUser(
        UserProfile(
          id: 0,
          name: '我',
          sex: UserSex.male,
          heightCm: 175,
          birthYear: 1995,
          targetWeightKg: 68,
          baselineWeightKg: 70,
          createdAt: DateTime.now(),
        ),
      );
      _users = [created];
    }
    if (!_users.any((u) => u.id == _activeUserId)) {
      _activeUserId = _users.first.id;
    }
    _allMeasurements = await db.getMeasurements();
    _allBalanceRecords = await db.getBalanceRecords();
    _smallObjects = await db.getSmallObjects();
  }

  // --- Computed helpers ---
  BodyMetrics? metricsForRecord(MeasurementRecord record, [UserProfile? user]) {
    final profile = user ??
        _users.firstWhere(
          (u) => u.id == record.userId,
          orElse: () => activeUser,
        );
    return OpenScaleBodyMetricsCalculator.compute(
      weightKg: record.weightKg,
      profile: profile,
      impedance: record.impedance,
    );
  }

  double? latestWeightForUser(int userId) {
    for (final m in _allMeasurements) {
      if (m.userId == userId) return m.weightKg;
    }
    for (final u in _users) {
      if (u.id == userId) return u.baselineWeightKg;
    }
    return null;
  }

  String formatWeight(double kg, {WeightUnit? overrideUnit}) {
    final u = overrideUnit ?? _unit;
    if (u == WeightUnit.jin) {
      return (kg * 2.0).toStringAsFixed(1);
    }
    return kg.toStringAsFixed(2);
  }

  String unitLabel([WeightUnit? overrideUnit]) {
    final u = overrideUnit ?? _unit;
    return u == WeightUnit.jin ? '斤' : 'kg';
  }

  // --- Preferences Setters ---
  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('theme_mode', mode.index);
  }

  Future<void> setAccentPreset(AppAccentPreset preset) async {
    _accentPreset = preset;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('accent_preset', preset.index);
  }

  Future<void> setUnit(WeightUnit next) async {
    if (_unit == next) return;
    _unit = next;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('unit', next == WeightUnit.jin ? 'jin' : 'kg');
  }

  Future<void> setMergeWindowMinutes(int minutes) async {
    _mergeWindowMinutes = minutes;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('merge_window_minutes', minutes);
  }

  Future<void> updateAiConfig(AiConfig next) async {
    _aiConfig = next;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('ai_preset', next.preset.index);
    await prefs.setString('ai_base_url', next.baseUrl.trim());
    await prefs.setString('ai_model', next.model.trim());
    await prefs.setString('ai_api_key', next.apiKey.trim());
  }

  Future<void> selectUser(int userId) async {
    if (_activeUserId == userId) return;
    _activeUserId = userId;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('active_user_id', userId);
  }

  // --- Member CRUD ---
  Future<UserProfile> addUser(UserProfile draft) async {
    final inserted = await db.insertUser(draft);
    _users = await db.getUsers();
    _activeUserId = inserted.id;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('active_user_id', inserted.id);
    _emitToast('已添加成员「${inserted.name}」');
    return inserted;
  }

  Future<void> updateUser(UserProfile updated) async {
    await db.updateUser(updated);
    _users = await db.getUsers();
    notifyListeners();
    _emitToast('已更新「${updated.name}」的身体档案');
  }

  Future<void> deleteUser(int userId) async {
    if (_users.length <= 1) {
      _emitToast('至少需要保留一位成员');
      return;
    }
    await db.deleteUser(userId);
    await _reloadAllFromDb();
    notifyListeners();
    _emitToast('已删除成员及相关记录');
  }

  // --- BLE Packet Router ---
  void _onBlePacket(ScalePacket packet) {
    _totalPacketCount++;
    _recentPackets.insert(0, packet);
    if (_recentPackets.length > 20) {
      _recentPackets.removeLast();
    }

    // Route 1: Balance Test Mode takes priority while waiting or actively balancing
    if (_balancePhase == BalancePhase.waitingForFoot ||
        _balancePhase == BalancePhase.balancing) {
      _handleBalancePacket(packet);
      notifyListeners();
      return;
    }

    // Route 2: Small Object Mode (explicit Tools tab with small weight, OR any weight < 10 kg)
    if (_activeTabIndex == 3 ||
        (!packet.weightRemoved &&
            packet.weightKg > 0.02 &&
            packet.weightKg < smallObjectThresholdKg)) {
      _handleSmallObjectPacket(packet);
      // If user is on the Scale tab and placed a small object (<10kg), still show live weight
      if (_activeTabIndex != 3) {
        _liveWeightKg = packet.weightKg;
        _liveStage = packet.weightRemoved
            ? ScaleReadingStage.idle
            : ScaleReadingStage.measuring;
        _pushLiveWave(packet.weightKg);
        _scheduleIdleReset(const Duration(seconds: 4));
      }
      notifyListeners();
      return;
    }

    // Route 3: Standard Human Weighing Mode (Real-time ticking -> Locked -> Impedance -> Save)
    _handleHumanWeighingPacket(packet);
    notifyListeners();
  }

  void _pushLiveWave(double weightKg) {
    _liveWaveSamples.add(weightKg);
    if (_liveWaveSamples.length > 48) {
      _liveWaveSamples.removeAt(0);
    }
  }

  void _scheduleIdleReset(Duration delay) {
    _idleResetTimer?.cancel();
    _idleResetTimer = Timer(delay, () {
      _liveStage = ScaleReadingStage.idle;
      _liveWeightKg = null;
      _liveImpedance = null;
      _liveWaveSamples.clear();
      notifyListeners();
    });
  }

  void _handleHumanWeighingPacket(ScalePacket packet) {
    if (packet.weightRemoved) {
      // If user stepped off after stabilized weight without impedance, commit weight-only once
      if (_pendingStabilizedPacket != null &&
          !_sessionSavedFull &&
          !_sessionSavedWeightOnly) {
        final pending = _pendingStabilizedPacket!;
        _pendingStabilizedPacket = null;
        _sessionSavedWeightOnly = true;
        _stabilizedFallbackTimer?.cancel();
        _stabilizedFallbackTimer = null;
        unawaited(_finalizeHumanPacket(pending));
      }
      _sessionSavedFull = false;
      _sessionSavedWeightOnly = false;
      _scheduleIdleReset(const Duration(milliseconds: 2200));
      return;
    }

    _liveWeightKg = packet.weightKg;
    _liveImpedance = packet.impedance;
    _pushLiveWave(packet.weightKg);

    if (packet.isStabilized && packet.hasImpedance) {
      _liveStage = ScaleReadingStage.complete;
      _scheduleIdleReset(const Duration(seconds: 5));
      if (!_sessionSavedFull) {
        _sessionSavedFull = true;
        _sessionSavedWeightOnly = true;
        _stabilizedFallbackTimer?.cancel();
        _stabilizedFallbackTimer = null;
        _pendingStabilizedPacket = null;
        unawaited(_finalizeHumanPacket(packet));
      }
    } else if (packet.isStabilized) {
      _liveStage = ScaleReadingStage.stabilizedMeasuringFat;
      _scheduleIdleReset(const Duration(seconds: 9));
      if (!_sessionSavedFull && !_sessionSavedWeightOnly) {
        _pendingStabilizedPacket = packet;
        _stabilizedFallbackTimer ??=
            Timer(const Duration(milliseconds: 8500), () {
          if (_sessionSavedFull ||
              _sessionSavedWeightOnly ||
              _pendingStabilizedPacket == null) {
            return;
          }
          final p = _pendingStabilizedPacket!;
          _pendingStabilizedPacket = null;
          _stabilizedFallbackTimer = null;
          _sessionSavedWeightOnly = true;
          unawaited(_finalizeHumanPacket(p));
        });
      }
    } else {
      // Unstable live readings streaming in — show IMMEDIATELY!
      _liveStage = ScaleReadingStage.measuring;
      _sessionSavedFull = false;
      _sessionSavedWeightOnly = false;
      _stabilizedFallbackTimer?.cancel();
      _stabilizedFallbackTimer = null;
      _pendingStabilizedPacket = null;
      _scheduleIdleReset(const Duration(seconds: 6));
    }
  }

  /// Auto-identify which registered member stepped on the scale.
  /// Returns a unique matched [UserProfile], or null when ambiguous/unknown.
  ({UserProfile? matched, List<UserProfile> candidates, String reason})
      identifyMember(double weightKg) {
    if (_users.length == 1) {
      final only = _users.first;
      final ref = latestWeightForUser(only.id);
      if (ref == null || (weightKg - ref).abs() <= 10.0) {
        return (matched: only, candidates: [only], reason: '');
      }
      return (
        matched: null,
        candidates: [only],
        reason: '与「${only.name}」平时体重相差 ${(weightKg - ref).abs().toStringAsFixed(1)} kg，请确认归属',
      );
    }

    final scored = <(UserProfile, double)>[];
    for (final u in _users) {
      final ref = latestWeightForUser(u.id);
      if (ref != null) {
        scored.add((u, (weightKg - ref).abs()));
      }
    }

    if (scored.isEmpty) {
      return (
        matched: null,
        candidates: _users,
        reason: '多位成员尚无基准体重，请轻触选择本次归属成员',
      );
    }

    scored.sort((a, b) => a.$2.compareTo(b.$2));
    final best = scored.first;
    final second = scored.length > 1 ? scored[1] : null;

    const autoMatchToleranceKg = 4.5;
    const minSeparationKg = 2.0;

    if (best.$2 <= autoMatchToleranceKg &&
        (second == null || (second.$2 - best.$2) >= minSeparationKg)) {
      return (matched: best.$1, candidates: [best.$1], reason: '');
    }

    if (second != null &&
        best.$2 <= autoMatchToleranceKg + 2.0 &&
        (second.$2 - best.$2) < minSeparationKg) {
      return (
        matched: null,
        candidates: scored.take(3).map((e) => e.$1).toList(),
        reason: '体重接近「${best.$1.name}」与「${second.$1.name}」，请确认归属',
      );
    }

    return (
      matched: null,
      candidates: _users,
      reason: '未匹配到已有成员的体重区间，可能是访客或新成员',
    );
  }

  Future<void> _finalizeHumanPacket(ScalePacket packet) async {
    if (packet.weightKg < smallObjectThresholdKg) return;

    final now = DateTime.now();
    final sig = '${packet.weightKg.toStringAsFixed(2)}_${packet.impedance}';
    if (_lastSavedSig == sig &&
        _lastSavedAt != null &&
        now.difference(_lastSavedAt!).inSeconds < 12) {
      return;
    }
    _lastSavedAt = now;
    _lastSavedSig = sig;

    unawaited(HapticFeedback.mediumImpact());

    final idResult = identifyMember(packet.weightKg);
    final source = packet.isSimulated ? 'sim' : 'ble';

    if (idResult.matched != null) {
      await _commitMeasurementForUser(
        user: idResult.matched!,
        weightKg: packet.weightKg,
        impedance: packet.impedance,
        source: source,
        rawHex: packet.rawHex,
        recordedAt: now,
      );
    } else {
      _pendingAssignment = PendingUserAssignment(
        weightKg: packet.weightKg,
        impedance: packet.impedance,
        rawHex: packet.rawHex,
        source: source,
        recordedAt: now,
        candidateUsers: idResult.candidates,
        reason: idResult.reason,
      );
      notifyListeners();
    }
  }

  Future<void> resolvePendingAssignment(UserProfile? selectedUser) async {
    final pending = _pendingAssignment;
    _pendingAssignment = null;
    notifyListeners();
    if (pending == null || selectedUser == null) {
      _emitToast('已作为访客忽略本次称重');
      return;
    }
    await _commitMeasurementForUser(
      user: selectedUser,
      weightKg: pending.weightKg,
      impedance: pending.impedance,
      source: pending.source,
      rawHex: pending.rawHex,
      recordedAt: pending.recordedAt,
    );
  }

  /// Core persistence with Smart Frequent Weigh-in Merging.
  Future<void> _commitMeasurementForUser({
    required UserProfile user,
    required double weightKg,
    required int? impedance,
    required String source,
    required String rawHex,
    required DateTime recordedAt,
    String note = '',
  }) async {
    // Switch view to recognized member automatically
    if (_activeUserId != user.id) {
      _activeUserId = user.id;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('active_user_id', user.id);
    }

    final userRecords = _allMeasurements.where((m) => m.userId == user.id);
    final latest = userRecords.isNotEmpty ? userRecords.first : null;

    final shouldMerge = _mergeWindowMinutes > 0 &&
        latest != null &&
        recordedAt.difference(latest.recordedAt).abs() <=
            Duration(minutes: _mergeWindowMinutes);

    if (shouldMerge) {
      final previousSnapshot = latest;
      final mergedImpedance = impedance ?? latest.impedance;
      final merged = latest.copyWith(
        recordedAt: recordedAt,
        weightKg: double.parse(weightKg.toStringAsFixed(2)),
        impedance: mergedImpedance,
        mergedCount: latest.mergedCount + 1,
        source: source,
        rawHex: rawHex.isNotEmpty ? rawHex : latest.rawHex,
      );
      await db.updateMeasurement(merged);
      _allMeasurements = await db.getMeasurements();
      notifyListeners();

      _mergeUndoController.add(
        MergeUndoEvent(
          mergedRecordId: merged.id,
          previousSnapshot: previousSnapshot,
          newWeightKg: weightKg,
          newImpedance: impedance,
          newRecordedAt: recordedAt,
          newSource: source,
          newRawHex: rawHex,
          mergedCount: merged.mergedCount,
        ),
      );
      return;
    }

    await db.insertMeasurement(
      MeasurementRecord(
        id: 0,
        userId: user.id,
        recordedAt: recordedAt,
        weightKg: double.parse(weightKg.toStringAsFixed(2)),
        impedance: impedance,
        source: source,
        mergedCount: 1,
        note: note,
        rawHex: rawHex,
      ),
    );
    _allMeasurements = await db.getMeasurements();
    notifyListeners();

    final disp = '${formatWeight(weightKg)} ${unitLabel()}';
    _emitToast('已自动识别「${user.name}」· 记录 $disp');
  }

  /// Undo a smart merge by restoring the previous record and saving the new reading separately.
  Future<void> splitMergedRecord(MergeUndoEvent undo) async {
    await db.updateMeasurement(undo.previousSnapshot);
    await db.insertMeasurement(
      MeasurementRecord(
        id: 0,
        userId: undo.previousSnapshot.userId,
        recordedAt: undo.newRecordedAt,
        weightKg: double.parse(undo.newWeightKg.toStringAsFixed(2)),
        impedance: undo.newImpedance,
        source: undo.newSource,
        mergedCount: 1,
        rawHex: undo.newRawHex,
      ),
    );
    _allMeasurements = await db.getMeasurements();
    notifyListeners();
    _emitToast('已拆分为 2 条独立记录');
  }

  Future<void> addManualMeasurement({
    required double weightKg,
    int? impedance,
    String note = '',
  }) async {
    await _commitMeasurementForUser(
      user: activeUser,
      weightKg: weightKg,
      impedance: impedance,
      source: 'manual',
      rawHex: '',
      recordedAt: DateTime.now(),
      note: note,
    );
  }

  Future<MeasurementRecord?> deleteMeasurementWithUndo(int id) async {
    MeasurementRecord? removed;
    for (final m in _allMeasurements) {
      if (m.id == id) {
        removed = m;
        break;
      }
    }
    if (removed == null) return null;
    await db.deleteMeasurement(id);
    _allMeasurements = await db.getMeasurements();
    notifyListeners();
    return removed;
  }

  Future<void> restoreDeletedMeasurement(MeasurementRecord record) async {
    await db.insertMeasurement(record.copyWith(id: 0));
    _allMeasurements = await db.getMeasurements();
    notifyListeners();
    _emitToast('已撤销删除');
  }

  Future<void> clearSimulatedMeasurements() async {
    final count = await db.deleteSimulatedMeasurements();
    _allMeasurements = await db.getMeasurements();
    notifyListeners();
    _emitToast('已清空 $count 条模拟数据');
  }

  // --- Small Object Mode Logic ---
  void _handleSmallObjectPacket(ScalePacket packet) {
    if (packet.weightRemoved) {
      _smallObjectRawKg = 0.0;
      _smallObjectStabilized = false;
      return;
    }
    _smallObjectRawKg = packet.weightKg;
    _smallObjectStabilized = packet.isStabilized;
  }

  void tareSmallObject() {
    unawaited(HapticFeedback.selectionClick());
    _tareWeightKg = _smallObjectRawKg;
    notifyListeners();
    _emitToast('已去皮归零（皮重 ${(_tareWeightKg * 1000).round()} g）');
  }

  void resetTare() {
    _tareWeightKg = 0.0;
    notifyListeners();
  }

  Future<void> saveCurrentSmallObject(String label) async {
    if (smallObjectNetKg <= 0.005) {
      _emitToast('请先在秤上放置物件');
      return;
    }
    await db.insertSmallObject(
      SmallObjectRecord(
        id: 0,
        recordedAt: DateTime.now(),
        label: label.trim().isEmpty ? '小物件' : label.trim(),
        netWeightKg: double.parse(smallObjectNetKg.toStringAsFixed(3)),
        tareWeightKg: double.parse(_tareWeightKg.toStringAsFixed(3)),
      ),
    );
    _smallObjects = await db.getSmallObjects();
    notifyListeners();
    _emitToast('已保存「$label」：${(smallObjectNetKg * 1000).round()} g');
  }

  Future<void> deleteSmallObject(int id) async {
    await db.deleteSmallObject(id);
    _smallObjects = await db.getSmallObjects();
    notifyListeners();
  }

  Future<void> clearSmallObjects() async {
    await db.clearSmallObjects();
    _smallObjects = [];
    notifyListeners();
    _emitToast('已清空小物件清单');
  }

  // --- Balance Test Engine ---
  void armBalanceTest() {
    _balanceClockTimer?.cancel();
    _balancePhase = BalancePhase.waitingForFoot;
    _balanceElapsedMs = 0;
    _balanceCurrentWeightKg = 0.0;
    _balanceWaveSamples.clear();
    _balanceForceSamples.clear();
    _lastBalanceResult = null;
    _balanceTargetWeightKg = latestWeightForUser(activeUser.id) ?? 65.0;
    notifyListeners();
  }

  void cancelBalanceTest() {
    _balanceClockTimer?.cancel();
    _balancePhase = BalancePhase.idle;
    _balanceElapsedMs = 0;
    _balanceWaveSamples.clear();
    _balanceForceSamples.clear();
    notifyListeners();
  }

  void _handleBalancePacket(ScalePacket packet) {
    _balanceSource = packet.isSimulated ? 'sim' : 'ble';
    _balanceCurrentWeightKg = packet.weightRemoved ? 0.0 : packet.weightKg;

    if (_balancePhase == BalancePhase.waitingForFoot) {
      if (!packet.weightRemoved &&
          packet.weightKg >= _balanceTargetWeightKg * 0.65) {
        // User stepped onto scale on one foot -> start timer!
        _balancePhase = BalancePhase.balancing;
        _balanceStartedAt = DateTime.now();
        _balanceElapsedMs = 0;
        _balanceTargetWeightKg = packet.weightKg;
        _balanceForceSamples.clear();
        _balanceWaveSamples.clear();
        _balanceForceSamples.add(packet.weightKg);
        _balanceWaveSamples.add(0.0);
        unawaited(HapticFeedback.heavyImpact());

        _balanceClockTimer?.cancel();
        _balanceClockTimer = Timer.periodic(
          const Duration(milliseconds: 50),
          (_) {
            if (_balancePhase != BalancePhase.balancing ||
                _balanceStartedAt == null) {
              return;
            }
            _balanceElapsedMs =
                DateTime.now().difference(_balanceStartedAt!).inMilliseconds;
            notifyListeners();
          },
        );
      }
      return;
    }

    if (_balancePhase == BalancePhase.balancing) {
      final dropThreshold = _balanceTargetWeightKg * 0.78;
      if (packet.weightRemoved || packet.weightKg < dropThreshold) {
        // Other foot touched the floor or user stepped off!
        unawaited(_finishBalanceTest());
        return;
      }

      _balanceForceSamples.add(packet.weightKg);
      final delta = packet.weightKg - _balanceTargetWeightKg;
      _balanceWaveSamples.add(delta);
      if (_balanceWaveSamples.length > 60) {
        _balanceWaveSamples.removeAt(0);
      }
    }
  }

  Future<void> _finishBalanceTest() async {
    _balanceClockTimer?.cancel();
    final elapsed = _balanceStartedAt != null
        ? DateTime.now().difference(_balanceStartedAt!).inMilliseconds
        : _balanceElapsedMs;
    _balanceElapsedMs = elapsed;
    _balancePhase = BalancePhase.finished;
    unawaited(HapticFeedback.mediumImpact());

    // Compute vertical force fluctuation (standard deviation in kg)
    double swayKg = 0.0;
    if (_balanceForceSamples.length >= 2) {
      final mean = _balanceForceSamples.reduce((a, b) => a + b) /
          _balanceForceSamples.length;
      final variance = _balanceForceSamples
              .map((v) => math.pow(v - mean, 2))
              .reduce((a, b) => a + b) /
          _balanceForceSamples.length;
      swayKg = double.parse(math.sqrt(variance).toStringAsFixed(2));
    }

    final sec = elapsed / 1000.0;
    final age = activeUser.age;
    // National Physical Fitness Standard (闭眼单脚站立参考分级)
    final double excellentSec = age < 35 ? 35.0 : (age < 50 ? 25.0 : 15.0);
    final double goodSec = excellentSec * 0.6;
    final double passSec = excellentSec * 0.3;

    String grade;
    if (sec >= excellentSec) {
      grade = '优秀';
    } else if (sec >= goodSec) {
      grade = '良好';
    } else if (sec >= passSec) {
      grade = '合格';
    } else {
      grade = '待提升';
    }

    final durationScore = math.min(70.0, (sec / excellentSec) * 70.0);
    final stabilityBonus = math.max(0.0, 30.0 - swayKg * 22.0);
    final score = (durationScore + stabilityBonus).round().clamp(15, 100);

    final record = await db.insertBalanceRecord(
      BalanceRecord(
        id: 0,
        userId: activeUser.id,
        recordedAt: DateTime.now(),
        durationMs: elapsed,
        stabilityScore: score,
        swayKg: swayKg,
        gradeLabel: grade,
        source: _balanceSource,
      ),
    );
    _lastBalanceResult = record;
    _allBalanceRecords = await db.getBalanceRecords();
    notifyListeners();
  }

  Future<void> deleteBalanceRecord(int id) async {
    await db.deleteBalanceRecord(id);
    _allBalanceRecords = await db.getBalanceRecords();
    notifyListeners();
  }

  // --- Simulators for instant testing without physical scale ---
  Future<void> triggerSimHuman({UserProfile? forUser, bool quickMergeDemo = false}) async {
    final targetUser = forUser ?? activeUser;
    final base = latestWeightForUser(targetUser.id) ?? 68.5;
    final rng = math.Random();
    final jitter = quickMergeDemo
        ? (rng.nextDouble() - 0.5) * 0.16
        : (rng.nextDouble() - 0.5) * 0.7;
    final targetW = double.parse((base + jitter).toStringAsFixed(2));
    final imp = 465 + rng.nextInt(80);
    await ble.simulateHumanWeighing(
      targetWeightKg: targetW,
      targetImpedance: imp,
      withImpedance: true,
    );
  }

  Future<void> triggerSimGuest() async {
    // Pick a weight deliberately far from all registered users to test multi-user prompt
    await ble.simulateHumanWeighing(
      targetWeightKg: 53.4,
      targetImpedance: 540,
      withImpedance: true,
    );
  }

  Future<void> triggerSimSmallObject() async {
    final rng = math.Random();
    final w = double.parse((0.65 + rng.nextDouble() * 2.4).toStringAsFixed(3));
    await ble.simulateSmallObjectWeighing(targetWeightKg: w);
  }

  Future<void> triggerSimBalance() async {
    if (_balancePhase != BalancePhase.waitingForFoot) {
      armBalanceTest();
    }
    final base = latestWeightForUser(activeUser.id) ?? 68.0;
    await ble.simulateBalanceSequence(userWeightKg: base, holdSeconds: 8);
  }

  void clearDiagnosticPackets() {
    _recentPackets.clear();
    _totalPacketCount = 0;
    notifyListeners();
  }

  void _emitToast(String message) {
    if (!_toastController.isClosed) {
      _toastController.add(message);
    }
  }

  @override
  void dispose() {
    _idleResetTimer?.cancel();
    _stabilizedFallbackTimer?.cancel();
    _balanceClockTimer?.cancel();
    _packetSub?.cancel();
    _bleStatusSub?.cancel();
    _toastController.close();
    _mergeUndoController.close();
    ble.dispose();
    super.dispose();
  }
}
