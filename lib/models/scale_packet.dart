import 'dart:typed_data';

/// Real-time stage of an XMTZC05HM weighing packet.
enum ScaleReadingStage {
  idle,
  measuring,
  stabilizedMeasuringFat,
  complete,
  weightRemoved,
}

/// Parsed BLE advertisement packet from Xiaomi Mi Body Composition Scale 2 (XMTZC05HM / MIBFS).
class ScalePacket {
  const ScalePacket({
    required this.deviceName,
    required this.deviceId,
    required this.rssi,
    required this.weightKg,
    required this.unitOnScale,
    required this.impedance,
    required this.isStabilized,
    required this.hasImpedance,
    required this.weightRemoved,
    required this.rawHex,
    required this.receivedAt,
    this.isSimulated = false,
  });

  final String deviceName;
  final String deviceId;
  final int rssi;
  final double weightKg;
  final String unitOnScale; // kg | jin | lbs
  final int? impedance; // Ohms (valid 100..3000)
  final bool isStabilized;
  final bool hasImpedance;
  final bool weightRemoved;
  final String rawHex;
  final DateTime receivedAt;
  final bool isSimulated;

  double get weightJin => double.parse((weightKg * 2.0).toStringAsFixed(2));
  int get weightGrams => (weightKg * 1000).round();

  ScaleReadingStage get stage {
    if (weightRemoved) return ScaleReadingStage.weightRemoved;
    if (isStabilized && hasImpedance) return ScaleReadingStage.complete;
    if (isStabilized) return ScaleReadingStage.stabilizedMeasuringFat;
    return ScaleReadingStage.measuring;
  }

  static const double _lbsToKg = 0.45359237;

  /// Parse 13-byte service data from UUID 0x181B (Body Composition Service).
  static ScalePacket? parse181B(
    List<int> raw, {
    String deviceName = 'MIBFS',
    String deviceId = '',
    int rssi = -60,
    bool isSimulated = false,
  }) {
    if (raw.length < 13) return null;
    final bytes = Uint8List.fromList(raw);
    final ctrl0 = bytes[0];
    final ctrl1 = bytes[1];

    final isLbs = (ctrl0 & 0x01) != 0;
    final isJin = (ctrl0 & 0x10) != 0 || (ctrl1 & 0x40) != 0;
    final isStabilized = (ctrl1 & (1 << 5)) != 0;
    final hasImpFlag = (ctrl1 & (1 << 1)) != 0;
    final weightRemoved = (ctrl1 & (1 << 7)) != 0;

    final impRaw = bytes[9] | (bytes[10] << 8);
    final weightRaw = bytes[11] | (bytes[12] << 8);

    double weightKg;
    String unit;
    if (isLbs) {
      weightKg = (weightRaw / 100.0) * _lbsToKg;
      unit = 'lbs';
    } else if (isJin) {
      // Jin encoding uses 0.01 jin = 0.005 kg, identical divisor 200 for kg
      weightKg = weightRaw / 200.0;
      unit = 'jin';
    } else {
      weightKg = weightRaw / 200.0;
      unit = 'kg';
    }

    final int? impedance =
        (hasImpFlag && impRaw >= 100 && impRaw <= 3000) ? impRaw : null;

    final hex = bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join(' ')
        .toUpperCase();

    return ScalePacket(
      deviceName: deviceName.isEmpty ? 'MIBFS' : deviceName,
      deviceId: deviceId,
      rssi: rssi,
      weightKg: double.parse(weightKg.toStringAsFixed(3)),
      unitOnScale: unit,
      impedance: impedance,
      isStabilized: isStabilized,
      hasImpedance: impedance != null,
      weightRemoved: weightRemoved,
      rawHex: hex,
      receivedAt: DateTime.now(),
      isSimulated: isSimulated,
    );
  }

  /// Fallback parser for 10-byte service data from UUID 0x181D (Weight Scale Service).
  static ScalePacket? parse181D(
    List<int> raw, {
    String deviceName = 'MI_SCALE',
    String deviceId = '',
    int rssi = -60,
    bool isSimulated = false,
  }) {
    if (raw.length < 10) return null;
    final bytes = Uint8List.fromList(raw);
    final ctrl = bytes[0];
    final isLbs = (ctrl & 0x01) != 0;
    final isJin = (ctrl & 0x10) != 0;
    final isStabilized = (ctrl & (1 << 5)) != 0;
    final weightRemoved = (ctrl & (1 << 7)) != 0;
    final weightRaw = bytes[1] | (bytes[2] << 8);

    final double weightKg = isLbs
        ? (weightRaw / 100.0) * _lbsToKg
        : weightRaw / 200.0;

    final hex = bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join(' ')
        .toUpperCase();

    return ScalePacket(
      deviceName: deviceName.isEmpty ? 'MI_SCALE' : deviceName,
      deviceId: deviceId,
      rssi: rssi,
      weightKg: double.parse(weightKg.toStringAsFixed(3)),
      unitOnScale: isLbs ? 'lbs' : (isJin ? 'jin' : 'kg'),
      impedance: null,
      isStabilized: isStabilized,
      hasImpedance: false,
      weightRemoved: weightRemoved,
      rawHex: hex,
      receivedAt: DateTime.now(),
      isSimulated: isSimulated,
    );
  }
}
