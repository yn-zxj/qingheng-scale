import 'dart:math' as math;

import 'user_profile.dart';

enum MetricTone { info, good, warning, danger, neutral }

class MetricBand {
  const MetricBand({
    required this.label,
    required this.tone,
    required this.progress,
  });

  final String label;
  final MetricTone tone;

  /// Normalized 0.0..1.0 indicator position for segmented visual bar.
  final double progress;
}

class AbnormalMetricItem {
  const AbnormalMetricItem({
    required this.name,
    required this.valueText,
    required this.bandLabel,
    required this.tone,
  });

  final String name;
  final String valueText;
  final String bandLabel;
  final MetricTone tone;
}

class BodyMetrics {
  const BodyMetrics({
    required this.weightKg,
    required this.impedance,
    required this.bmi,
    required this.bmiBand,
    required this.idealWeightKg,
    required this.bmr,
    required this.bmrBand,
    required this.visceralFat,
    required this.visceralFatBand,
    required this.fatPercentage,
    required this.fatBand,
    required this.waterPercentage,
    required this.waterBand,
    required this.boneMassKg,
    required this.boneBand,
    required this.muscleMassKg,
    required this.muscleBand,
    required this.proteinPercentage,
    required this.proteinBand,
    required this.metabolicAge,
    required this.bodyType,
    required this.bodyScore,
  });

  final double weightKg;
  final int? impedance;
  final double bmi;
  final MetricBand bmiBand;
  final double idealWeightKg;
  final int bmr;
  final MetricBand bmrBand;
  final double visceralFat;
  final MetricBand visceralFatBand;
  final double? fatPercentage;
  final MetricBand? fatBand;
  final double? waterPercentage;
  final MetricBand? waterBand;
  final double? boneMassKg;
  final MetricBand? boneBand;
  final double? muscleMassKg;
  final MetricBand? muscleBand;
  final double? proteinPercentage;
  final MetricBand? proteinBand;
  final int? metabolicAge;
  final String? bodyType;
  final int? bodyScore;

  double get weightJin => weightKg * 2.0;

  /// Lists metrics currently outside standard/optimal healthy range.
  List<AbnormalMetricItem> get abnormalItems {
    final list = <AbnormalMetricItem>[];
    bool isFlagged(MetricBand? b) =>
        b != null &&
        (b.tone == MetricTone.warning ||
            b.tone == MetricTone.danger ||
            b.label == '偏瘦' ||
            b.label == '偏低');

    if (isFlagged(bmiBand)) {
      list.add(AbnormalMetricItem(
        name: 'BMI',
        valueText: bmi.toStringAsFixed(1),
        bandLabel: bmiBand.label,
        tone: bmiBand.tone,
      ));
    }
    if (fatPercentage != null && isFlagged(fatBand)) {
      list.add(AbnormalMetricItem(
        name: '体脂率',
        valueText: '${fatPercentage!.toStringAsFixed(1)}%',
        bandLabel: fatBand!.label,
        tone: fatBand!.tone,
      ));
    }
    if (isFlagged(visceralFatBand)) {
      list.add(AbnormalMetricItem(
        name: '内脏脂肪',
        valueText: '${visceralFat.toStringAsFixed(1)} 级',
        bandLabel: visceralFatBand.label,
        tone: visceralFatBand.tone,
      ));
    }
    if (muscleMassKg != null && isFlagged(muscleBand)) {
      list.add(AbnormalMetricItem(
        name: '肌肉量',
        valueText: '${muscleMassKg!.toStringAsFixed(1)} kg',
        bandLabel: muscleBand!.label,
        tone: muscleBand!.tone,
      ));
    }
    if (waterPercentage != null && isFlagged(waterBand)) {
      list.add(AbnormalMetricItem(
        name: '水分率',
        valueText: '${waterPercentage!.toStringAsFixed(1)}%',
        bandLabel: waterBand!.label,
        tone: waterBand!.tone,
      ));
    }
    if (boneMassKg != null && isFlagged(boneBand)) {
      list.add(AbnormalMetricItem(
        name: '骨量',
        valueText: '${boneMassKg!.toStringAsFixed(2)} kg',
        bandLabel: boneBand!.label,
        tone: boneBand!.tone,
      ));
    }
    if (proteinPercentage != null && isFlagged(proteinBand)) {
      list.add(AbnormalMetricItem(
        name: '蛋白质',
        valueText: '${proteinPercentage!.toStringAsFixed(1)}%',
        bandLabel: proteinBand!.label,
        tone: proteinBand!.tone,
      ));
    }
    if (isFlagged(bmrBand)) {
      list.add(AbnormalMetricItem(
        name: '基础代谢',
        valueText: '$bmr kcal',
        bandLabel: bmrBand.label,
        tone: bmrBand.tone,
      ));
    }
    return list;
  }
}

class TargetWeightRecommendation {
  const TargetWeightRecommendation({
    required this.recommendedKg,
    required this.targetBmi,
    required this.minHealthyKg,
    required this.maxHealthyKg,
  });

  final double recommendedKg;
  final double targetBmi;
  final double minHealthyKg;
  final double maxHealthyKg;
}

/// Body composition calculator aligned with openScale / Huami Mi Scale 2 (XMTZC05HM) formulas.
class OpenScaleBodyMetricsCalculator {
  const OpenScaleBodyMetricsCalculator._();

  static double _clamp(double v, double minV, double maxV) =>
      math.max(minV, math.min(maxV, v));

  static double _round1(double v) => (v * 10).round() / 10.0;
  static double _round2(double v) => (v * 100).round() / 100.0;

  /// Computes a scientifically balanced recommended target weight based on
  /// Chinese adult healthy BMI standards (18.5–23.9), adjusted for sex and age.
  static TargetWeightRecommendation recommendTargetWeight({
    required double heightCm,
    required UserSex sex,
    required int age,
  }) {
    final hM = _clamp(heightCm, 100.0, 240.0) / 100.0;
    final h2 = hM * hM;

    // Healthy ideal BMI midpoint: male ~21.5, female ~20.5, gently lifted for 45+/60+
    double baseBmi = sex == UserSex.female ? 20.5 : 21.5;
    if (age >= 60) {
      baseBmi += 1.2;
    } else if (age >= 45) {
      baseBmi += 0.6;
    }

    final recommended = _round1(_clamp(baseBmi * h2, 32.0, 140.0));
    final minHealthy = _round1(_clamp(18.5 * h2, 28.0, 130.0));
    final maxHealthy = _round1(_clamp(23.9 * h2, 36.0, 155.0));

    return TargetWeightRecommendation(
      recommendedKg: recommended,
      targetBmi: _round1(baseBmi),
      minHealthyKg: minHealthy,
      maxHealthyKg: maxHealthy,
    );
  }

  static BodyMetrics compute({
    required double weightKg,
    required UserProfile profile,
    int? impedance,
  }) {
    final h = profile.heightCm;
    final age = profile.age;
    final isFemale = profile.sex == UserSex.female;
    final int? validImp =
        (impedance != null && impedance >= 100 && impedance <= 3000)
            ? impedance
            : null;

    // 1. BMI
    final hM = h / 100.0;
    final bmi = _round1(_clamp(weightKg / (hM * hM), 10.0, 90.0));

    // 2. Ideal weight (Broca / Mi Scale convention)
    final idealWeight = _round1(
      _clamp(isFemale ? (h - 70.0) * 0.6 : (h - 80.0) * 0.7, 30.0, 150.0),
    );

    // 3. BMR (openScale MiScaleLib)
    final rawBmr = isFemale
        ? 864.6 + weightKg * 10.2036 - h * 0.39336 - age * 6.204
        : 877.8 + weightKg * 14.916 - h * 0.726 - age * 8.976;
    final bmr = _clamp(rawBmr, 500, 5000).round();

    // 4. Visceral Fat (openScale MiScaleLib)
    double vfal;
    if (isFemale) {
      if (weightKg > (13.0 - (h * 0.5)) * -1.0) {
        final subsub = ((h * 1.45) + (h * 0.1158) * h) - 120.0;
        final sub = weightKg * 500.0 / subsub;
        vfal = (sub - 6.0) + (age * 0.07);
      } else {
        final sub = 0.691 + (h * -0.0024) + (h * -0.0024);
        vfal = (((h * 0.027) - (sub * weightKg)) * -1.0) + (age * 0.07) - age;
      }
    } else {
      if (h < weightKg * 1.6) {
        final sub = ((h * 0.4) - (h * (h * 0.0826))) * -1.0;
        vfal = ((weightKg * 305.0) / (sub + 48.0)) - 2.9 + (age * 0.15);
      } else {
        final sub = 0.765 + h * -0.0015;
        vfal = (((h * 0.143) - (weightKg * sub)) * -1.0) + (age * 0.15) - 5.0;
      }
    }
    final visceralFat = _round1(_clamp(vfal, 1.0, 50.0));

    // 5. Impedance-derived BIA metrics
    double? fatPct;
    double? waterPct;
    double? boneMass;
    double? muscleMass;
    double? proteinPct;
    int? metabolicAge;

    if (validImp != null) {
      final lbm = (h * 9.058 / 100.0) * (h / 100.0) +
          weightKg * 0.32 +
          12.226 -
          validImp * 0.0068 -
          age * 0.0542;

      // Body Fat %
      final double constant = isFemale ? (age <= 49 ? 9.25 : 7.25) : 0.8;
      double coeff = 1.0;
      if (!isFemale && weightKg < 61) {
        coeff = 0.98;
      } else if (isFemale && weightKg > 60) {
        coeff = 0.96;
        if (h > 160) coeff *= 1.03;
      } else if (isFemale && weightKg < 50) {
        coeff = 1.02;
        if (h > 160) coeff *= 1.03;
      }

      var rawFat = (1.0 - (((lbm - constant) * coeff) / weightKg)) * 100.0;
      if (rawFat > 63.0) rawFat = 75.0;
      fatPct = _round1(_clamp(rawFat, 5.0, 75.0));

      // Water %
      var rawWater = (100.0 - fatPct) * 0.7;
      final waterCoeff = rawWater <= 50.0 ? 1.02 : 0.98;
      if (rawWater * waterCoeff >= 65.0) {
        rawWater = 75.0;
      } else {
        rawWater = rawWater * waterCoeff;
      }
      waterPct = _round1(_clamp(rawWater, 35.0, 75.0));

      // Bone Mass (kg)
      final base = isFemale ? 0.245691014 : 0.18016894;
      var rawBone = (base - (lbm * 0.05158)) * -1.0;
      rawBone += rawBone > 2.2 ? 0.1 : -0.1;
      if (isFemale && rawBone > 5.1) rawBone = 8.0;
      if (!isFemale && rawBone > 5.2) rawBone = 8.0;
      boneMass = _round2(_clamp(rawBone, 0.5, 8.0));

      // Muscle Mass (kg)
      var rawMuscle = weightKg - ((fatPct * 0.01) * weightKg) - boneMass;
      if (isFemale && rawMuscle >= 84.0) rawMuscle = 120.0;
      if (!isFemale && rawMuscle >= 93.5) rawMuscle = 120.0;
      muscleMass = _round1(_clamp(rawMuscle, 10.0, 120.0));

      // Protein %
      final rawProtein =
          100.0 - fatPct - waterPct - (boneMass / weightKg * 100.0);
      proteinPct = _round1(_clamp(rawProtein, 5.0, 32.0));

      // Metabolic Age
      final rawMetaAge = isFemale
          ? (h * -1.1165) +
              (weightKg * 1.5784) +
              (age * 0.4615) +
              (validImp * 0.0415) +
              83.2548
          : (h * -0.7471) +
              (weightKg * 0.9161) +
              (age * 0.4184) +
              (validImp * 0.0517) +
              54.2267;
      metabolicAge = _clamp(rawMetaAge, 15, 80).round();
    }

    // Thresholds & Bands (Chinese BMI standards: <18.5 / 18.5-23.9 / 24.0-27.9 / >=28.0)
    final bmiBand = bmi < 18.5
        ? MetricBand(
            label: '偏瘦',
            tone: MetricTone.info,
            progress: _clamp((bmi - 12) / 22, 0.08, 1.0),
          )
        : bmi < 24.0
            ? MetricBand(
                label: '标准',
                tone: MetricTone.good,
                progress: _clamp((bmi - 12) / 22, 0.08, 1.0),
              )
            : bmi < 28.0
                ? MetricBand(
                    label: '偏胖',
                    tone: MetricTone.warning,
                    progress: _clamp((bmi - 12) / 22, 0.08, 1.0),
                  )
                : MetricBand(
                    label: '肥胖',
                    tone: MetricTone.danger,
                    progress: _clamp((bmi - 12) / 22, 0.08, 1.0),
                  );

    final bmrBaseline = weightKg * (isFemale ? 21.0 : 24.0);
    final bmrBand = bmr >= bmrBaseline * 0.9
        ? MetricBand(
            label: '达标',
            tone: MetricTone.good,
            progress: _clamp(bmr / 2400.0, 0.12, 1.0),
          )
        : MetricBand(
            label: '偏低',
            tone: MetricTone.warning,
            progress: _clamp(bmr / 2400.0, 0.12, 1.0),
          );

    final vfBand = visceralFat < 10.0
        ? MetricBand(
            label: '标准',
            tone: MetricTone.good,
            progress: _clamp(visceralFat / 20.0, 0.1, 1.0),
          )
        : visceralFat < 15.0
            ? MetricBand(
                label: '偏高',
                tone: MetricTone.warning,
                progress: _clamp(visceralFat / 20.0, 0.1, 1.0),
              )
            : MetricBand(
                label: '过高',
                tone: MetricTone.danger,
                progress: _clamp(visceralFat / 20.0, 0.1, 1.0),
              );

    final (fLow, fNorm, fHigh) = _fatThresholds(isFemale, age);
    final (mLow, mHigh) = _muscleThresholds(isFemale, h);
    final (bLow, bHigh) = _boneThresholds(isFemale, weightKg);

    MetricBand? fatBand;
    if (fatPct != null) {
      final p = _clamp(fatPct / 45.0, 0.08, 1.0);
      if (fatPct < fLow) {
        fatBand = MetricBand(label: '偏低', tone: MetricTone.info, progress: p);
      } else if (fatPct <= fNorm) {
        fatBand = MetricBand(label: '标准', tone: MetricTone.good, progress: p);
      } else if (fatPct <= fHigh) {
        fatBand =
            MetricBand(label: '偏高', tone: MetricTone.warning, progress: p);
      } else {
        fatBand = MetricBand(label: '过高', tone: MetricTone.danger, progress: p);
      }
    }

    MetricBand? waterBand;
    if (waterPct != null) {
      final wLow = isFemale ? 45.0 : 55.0;
      final wHigh = isFemale ? 60.0 : 65.0;
      final p = _clamp(waterPct / 75.0, 0.1, 1.0);
      if (waterPct < wLow) {
        waterBand =
            MetricBand(label: '不足', tone: MetricTone.warning, progress: p);
      } else if (waterPct <= wHigh) {
        waterBand = MetricBand(label: '标准', tone: MetricTone.good, progress: p);
      } else {
        waterBand = MetricBand(label: '充足', tone: MetricTone.info, progress: p);
      }
    }

    MetricBand? boneBand;
    if (boneMass != null) {
      final p = _clamp(boneMass / 4.5, 0.12, 1.0);
      if (boneMass < bLow) {
        boneBand =
            MetricBand(label: '偏低', tone: MetricTone.warning, progress: p);
      } else if (boneMass <= bHigh) {
        boneBand = MetricBand(label: '标准', tone: MetricTone.good, progress: p);
      } else {
        boneBand = MetricBand(label: '优秀', tone: MetricTone.info, progress: p);
      }
    }

    MetricBand? muscleBand;
    if (muscleMass != null) {
      final p = _clamp(muscleMass / weightKg, 0.15, 1.0);
      if (muscleMass < mLow) {
        muscleBand =
            MetricBand(label: '不足', tone: MetricTone.warning, progress: p);
      } else if (muscleMass <= mHigh) {
        muscleBand =
            MetricBand(label: '标准', tone: MetricTone.good, progress: p);
      } else {
        muscleBand =
            MetricBand(label: '优秀', tone: MetricTone.info, progress: p);
      }
    }

    MetricBand? proteinBand;
    if (proteinPct != null) {
      final p = _clamp(proteinPct / 28.0, 0.12, 1.0);
      if (proteinPct < 16.0) {
        proteinBand =
            MetricBand(label: '不足', tone: MetricTone.warning, progress: p);
      } else if (proteinPct <= 20.0) {
        proteinBand =
            MetricBand(label: '标准', tone: MetricTone.good, progress: p);
      } else {
        proteinBand =
            MetricBand(label: '充足', tone: MetricTone.info, progress: p);
      }
    }

    String? bodyType;
    int? bodyScore;
    if (fatPct != null && muscleMass != null && waterPct != null) {
      if (fatPct > fHigh) {
        bodyType = muscleMass < mLow ? '偏胖型' : '重度肥胖';
      } else if (fatPct > fNorm) {
        bodyType = muscleMass < mLow
            ? '隐性肥胖'
            : (muscleMass > mHigh ? '健壮偏胖' : '偏胖');
      } else if (fatPct < fLow) {
        bodyType = muscleMass < mLow
            ? '偏瘦'
            : (muscleMass > mHigh ? '运动健美' : '偏瘦运动');
      } else {
        bodyType = muscleMass < mLow
            ? '缺乏锻炼'
            : (muscleMass > mHigh ? '标准肌肉' : '标准');
      }

      double score = 100.0;
      if (bmi < 18.5) score -= math.min(15.0, (18.5 - bmi) * 3.5);
      if (bmi > 24.0) score -= math.min(22.0, (bmi - 24.0) * 3.0);
      if (fatPct < fLow) score -= math.min(10.0, (fLow - fatPct) * 1.5);
      if (fatPct > fNorm) score -= math.min(25.0, (fatPct - fNorm) * 2.0);
      if (muscleMass < mLow) score -= math.min(12.0, (mLow - muscleMass) * 1.5);
      if (muscleMass > mHigh) score += 3.0;
      if (visceralFat >= 10) score -= math.min(18.0, (visceralFat - 9.0) * 2.5);
      final wMin = isFemale ? 45.0 : 55.0;
      if (waterPct < wMin) score -= math.min(8.0, (wMin - waterPct) * 1.0);
      bodyScore = _clamp(score, 35.0, 100.0).round();
    }

    return BodyMetrics(
      weightKg: _round2(weightKg),
      impedance: validImp,
      bmi: bmi,
      bmiBand: bmiBand,
      idealWeightKg: idealWeight,
      bmr: bmr,
      bmrBand: bmrBand,
      visceralFat: visceralFat,
      visceralFatBand: vfBand,
      fatPercentage: fatPct,
      fatBand: fatBand,
      waterPercentage: waterPct,
      waterBand: waterBand,
      boneMassKg: boneMass,
      boneBand: boneBand,
      muscleMassKg: muscleMass,
      muscleBand: muscleBand,
      proteinPercentage: proteinPct,
      proteinBand: proteinBand,
      metabolicAge: metabolicAge,
      bodyType: bodyType,
      bodyScore: bodyScore,
    );
  }

  static (double, double, double) _fatThresholds(bool isFemale, int age) {
    if (isFemale) {
      if (age <= 39) return (21.0, 33.0, 39.0);
      if (age <= 59) return (23.0, 34.0, 40.0);
      return (24.0, 36.0, 42.0);
    } else {
      if (age <= 39) return (11.0, 21.0, 26.0);
      if (age <= 59) return (12.0, 22.0, 27.0);
      return (14.0, 24.0, 29.0);
    }
  }

  static (double, double) _muscleThresholds(bool isFemale, double heightCm) {
    if (isFemale) {
      if (heightCm < 150) return (29.1, 34.7);
      if (heightCm <= 160) return (32.9, 37.5);
      return (36.5, 42.5);
    } else {
      if (heightCm < 160) return (38.5, 46.5);
      if (heightCm <= 170) return (44.0, 52.4);
      return (49.4, 59.4);
    }
  }

  static (double, double) _boneThresholds(bool isFemale, double weightKg) {
    if (isFemale) {
      if (weightKg < 45) return (1.8, 2.2);
      if (weightKg <= 60) return (2.2, 2.6);
      return (2.5, 3.0);
    } else {
      if (weightKg < 60) return (2.5, 3.0);
      if (weightKg <= 75) return (2.9, 3.4);
      return (3.2, 3.8);
    }
  }
}
