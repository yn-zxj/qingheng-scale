class MeasurementRecord {
  const MeasurementRecord({
    required this.id,
    required this.userId,
    required this.recordedAt,
    required this.weightKg,
    this.impedance,
    this.source = 'ble',
    this.mergedCount = 1,
    this.note = '',
    this.rawHex = '',
  });

  final int id;
  final int userId;
  final DateTime recordedAt;
  final double weightKg;
  final int? impedance;
  final String source; // ble | manual | sim
  final int mergedCount;
  final String note;
  final String rawHex;

  MeasurementRecord copyWith({
    int? id,
    int? userId,
    DateTime? recordedAt,
    double? weightKg,
    int? impedance,
    bool clearImpedance = false,
    String? source,
    int? mergedCount,
    String? note,
    String? rawHex,
  }) {
    return MeasurementRecord(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      recordedAt: recordedAt ?? this.recordedAt,
      weightKg: weightKg ?? this.weightKg,
      impedance: clearImpedance ? null : (impedance ?? this.impedance),
      source: source ?? this.source,
      mergedCount: mergedCount ?? this.mergedCount,
      note: note ?? this.note,
      rawHex: rawHex ?? this.rawHex,
    );
  }

  Map<String, Object?> toMap() => {
        if (id > 0) 'id': id,
        'user_id': userId,
        'recorded_at': recordedAt.toIso8601String(),
        'weight_kg': weightKg,
        'impedance': impedance,
        'source': source,
        'merged_count': mergedCount,
        'note': note,
        'raw_hex': rawHex,
      };

  factory MeasurementRecord.fromMap(Map<String, Object?> map) {
    return MeasurementRecord(
      id: (map['id'] as num).toInt(),
      userId: (map['user_id'] as num).toInt(),
      recordedAt:
          DateTime.tryParse((map['recorded_at'] as String?) ?? '') ??
              DateTime.now(),
      weightKg: (map['weight_kg'] as num).toDouble(),
      impedance: (map['impedance'] as num?)?.toInt(),
      source: (map['source'] as String?) ?? 'ble',
      mergedCount: (map['merged_count'] as num?)?.toInt() ?? 1,
      note: (map['note'] as String?) ?? '',
      rawHex: (map['raw_hex'] as String?) ?? '',
    );
  }
}

class BalanceRecord {
  const BalanceRecord({
    required this.id,
    required this.userId,
    required this.recordedAt,
    required this.durationMs,
    required this.stabilityScore,
    required this.swayKg,
    required this.gradeLabel,
    this.source = 'ble',
  });

  final int id;
  final int userId;
  final DateTime recordedAt;
  final int durationMs;
  final int stabilityScore; // 0..100
  final double swayKg; // Std-dev / average vertical force fluctuation in kg
  final String gradeLabel; // 优秀 | 良好 | 合格 | 待提升
  final String source;

  double get durationSeconds => durationMs / 1000.0;

  Map<String, Object?> toMap() => {
        if (id > 0) 'id': id,
        'user_id': userId,
        'recorded_at': recordedAt.toIso8601String(),
        'duration_ms': durationMs,
        'stability_score': stabilityScore,
        'sway_kg': swayKg,
        'grade_label': gradeLabel,
        'source': source,
      };

  factory BalanceRecord.fromMap(Map<String, Object?> map) {
    return BalanceRecord(
      id: (map['id'] as num).toInt(),
      userId: (map['user_id'] as num).toInt(),
      recordedAt:
          DateTime.tryParse((map['recorded_at'] as String?) ?? '') ??
              DateTime.now(),
      durationMs: (map['duration_ms'] as num).toInt(),
      stabilityScore: (map['stability_score'] as num).toInt(),
      swayKg: (map['sway_kg'] as num).toDouble(),
      gradeLabel: (map['grade_label'] as String?) ?? '合格',
      source: (map['source'] as String?) ?? 'ble',
    );
  }
}

class SmallObjectRecord {
  const SmallObjectRecord({
    required this.id,
    required this.recordedAt,
    required this.label,
    required this.netWeightKg,
    required this.tareWeightKg,
  });

  final int id;
  final DateTime recordedAt;
  final String label;
  final double netWeightKg;
  final double tareWeightKg;

  int get netGrams => (netWeightKg * 1000).round();

  Map<String, Object?> toMap() => {
        if (id > 0) 'id': id,
        'recorded_at': recordedAt.toIso8601String(),
        'label': label,
        'net_weight_kg': netWeightKg,
        'tare_weight_kg': tareWeightKg,
      };

  factory SmallObjectRecord.fromMap(Map<String, Object?> map) {
    return SmallObjectRecord(
      id: (map['id'] as num).toInt(),
      recordedAt:
          DateTime.tryParse((map['recorded_at'] as String?) ?? '') ??
              DateTime.now(),
      label: (map['label'] as String?) ?? '小物件',
      netWeightKg: (map['net_weight_kg'] as num).toDouble(),
      tareWeightKg: (map['tare_weight_kg'] as num).toDouble(),
    );
  }
}
