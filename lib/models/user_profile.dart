import 'body_metrics.dart';

enum UserSex { male, female }

enum WeightUnit { kg, jin }

class UserProfile {
  const UserProfile({
    required this.id,
    required this.name,
    required this.sex,
    required this.heightCm,
    required this.birthYear,
    this.targetWeightKg,
    this.baselineWeightKg,
    this.avatarColorIndex = 0,
    required this.createdAt,
  });

  final int id;
  final String name;
  final UserSex sex;
  final double heightCm;
  final int birthYear;
  final double? targetWeightKg;

  /// Optional reference weight used for automatic user identification
  /// before the user has any weighing history.
  final double? baselineWeightKg;
  final int avatarColorIndex;
  final DateTime createdAt;

  int get age {
    final nowYear = DateTime.now().year;
    final raw = nowYear - birthYear;
    if (raw < 10) return 10;
    if (raw > 100) return 100;
    return raw;
  }

  String get sexLabel => sex == UserSex.female ? '女' : '男';

  /// Scientifically recommended target weight based on height, sex & age.
  TargetWeightRecommendation get recommendedTarget =>
      OpenScaleBodyMetricsCalculator.recommendTargetWeight(
        heightCm: heightCm,
        sex: sex,
        age: age,
      );

  /// Effective target weight: user's custom target if set, otherwise the scientific recommendation.
  double get effectiveTargetWeightKg =>
      targetWeightKg ?? recommendedTarget.recommendedKg;

  bool get isUsingRecommendedTarget => targetWeightKg == null;

  UserProfile copyWith({
    int? id,
    String? name,
    UserSex? sex,
    double? heightCm,
    int? birthYear,
    double? targetWeightKg,
    bool clearTargetWeight = false,
    double? baselineWeightKg,
    bool clearBaselineWeight = false,
    int? avatarColorIndex,
    DateTime? createdAt,
  }) {
    return UserProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      sex: sex ?? this.sex,
      heightCm: heightCm ?? this.heightCm,
      birthYear: birthYear ?? this.birthYear,
      targetWeightKg: clearTargetWeight
          ? null
          : (targetWeightKg ?? this.targetWeightKg),
      baselineWeightKg: clearBaselineWeight
          ? null
          : (baselineWeightKg ?? this.baselineWeightKg),
      avatarColorIndex: avatarColorIndex ?? this.avatarColorIndex,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, Object?> toMap() => {
        if (id > 0) 'id': id,
        'name': name,
        'sex': sex == UserSex.female ? 'female' : 'male',
        'height_cm': heightCm,
        'birth_year': birthYear,
        'target_weight_kg': targetWeightKg,
        'baseline_weight_kg': baselineWeightKg,
        'avatar_color_index': avatarColorIndex,
        'created_at': createdAt.toIso8601String(),
      };

  factory UserProfile.fromMap(Map<String, Object?> map) {
    return UserProfile(
      id: (map['id'] as num).toInt(),
      name: (map['name'] as String?) ?? '成员',
      sex: map['sex'] == 'female' ? UserSex.female : UserSex.male,
      heightCm: (map['height_cm'] as num).toDouble(),
      birthYear: (map['birth_year'] as num).toInt(),
      targetWeightKg: (map['target_weight_kg'] as num?)?.toDouble(),
      baselineWeightKg: (map['baseline_weight_kg'] as num?)?.toDouble(),
      avatarColorIndex: (map['avatar_color_index'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.tryParse((map['created_at'] as String?) ?? '') ??
          DateTime.now(),
    );
  }
}
