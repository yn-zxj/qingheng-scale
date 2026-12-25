import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/elastic_press.dart';
import '../../core/widgets/sliding_pill_segment.dart';
import '../../models/body_metrics.dart';
import '../../models/user_profile.dart';
import '../../services/app_controller.dart';

Future<void> showMemberEditorSheet(
  BuildContext context, {
  required AppController controller,
  UserProfile? editing,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _MemberEditorSheet(
      controller: controller,
      editing: editing,
    ),
  );
}

class _MemberEditorSheet extends StatefulWidget {
  const _MemberEditorSheet({
    required this.controller,
    this.editing,
  });

  final AppController controller;
  final UserProfile? editing;

  @override
  State<_MemberEditorSheet> createState() => _MemberEditorSheetState();
}

class _MemberEditorSheetState extends State<_MemberEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _heightCtrl;
  late final TextEditingController _birthYearCtrl;
  late final TextEditingController _baselineCtrl;
  late final TextEditingController _targetCtrl;
  late UserSex _sex;
  late int _colorIdx;
  bool _userEditedTarget = false;

  @override
  void initState() {
    super.initState();
    final u = widget.editing;
    final isJin = widget.controller.unit == WeightUnit.jin;
    _nameCtrl = TextEditingController(text: u?.name ?? '');
    _heightCtrl = TextEditingController(
      text: u != null ? u.heightCm.toStringAsFixed(0) : '170',
    );
    _birthYearCtrl = TextEditingController(
      text: (u?.birthYear ?? 1995).toString(),
    );
    _baselineCtrl = TextEditingController(
      text: u?.baselineWeightKg != null
          ? _fmtNum(u!.baselineWeightKg!, isJin)
          : '',
    );
    _sex = u?.sex ?? UserSex.male;
    _colorIdx = u?.avatarColorIndex ??
        (widget.controller.users.length % kMemberAvatarColors.length);

    final initialRec = _currentRecommendation();
    final initialTargetKg = u?.targetWeightKg ?? initialRec.recommendedKg;
    _userEditedTarget = u?.targetWeightKg != null;
    _targetCtrl = TextEditingController(
      text: _fmtNum(initialTargetKg, isJin),
    );

    _heightCtrl.addListener(_onBiometricsChanged);
    _birthYearCtrl.addListener(_onBiometricsChanged);
  }

  String _fmtNum(double kg, bool isJin) =>
      isJin ? (kg * 2.0).toStringAsFixed(1) : kg.toStringAsFixed(1);

  TargetWeightRecommendation _currentRecommendation() {
    final h = double.tryParse(_heightCtrl.text.trim()) ?? 170.0;
    final by = int.tryParse(_birthYearCtrl.text.trim()) ?? 1995;
    final age = (DateTime.now().year - by).clamp(10, 100);
    return OpenScaleBodyMetricsCalculator.recommendTargetWeight(
      heightCm: h,
      sex: _sex,
      age: age,
    );
  }

  void _onBiometricsChanged() {
    if (!_userEditedTarget) {
      final rec = _currentRecommendation();
      final isJin = widget.controller.unit == WeightUnit.jin;
      final nextText = _fmtNum(rec.recommendedKg, isJin);
      if (_targetCtrl.text != nextText) {
        _targetCtrl.text = nextText;
      }
    }
    if (mounted) setState(() {});
  }

  void _applyRecommendedTarget() {
    final rec = _currentRecommendation();
    final isJin = widget.controller.unit == WeightUnit.jin;
    setState(() {
      _userEditedTarget = false;
      _targetCtrl.text = _fmtNum(rec.recommendedKg, isJin);
    });
  }

  @override
  void dispose() {
    _heightCtrl.removeListener(_onBiometricsChanged);
    _birthYearCtrl.removeListener(_onBiometricsChanged);
    _nameCtrl.dispose();
    _heightCtrl.dispose();
    _birthYearCtrl.dispose();
    _baselineCtrl.dispose();
    _targetCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final isJin = widget.controller.unit == WeightUnit.jin;
    final height = double.parse(_heightCtrl.text.trim());
    final birthYear = int.parse(_birthYearCtrl.text.trim());

    double? parseW(String raw) {
      final t = raw.trim();
      if (t.isEmpty) return null;
      final v = double.tryParse(t);
      if (v == null) return null;
      return isJin ? v / 2.0 : v;
    }

    final baselineKg = parseW(_baselineCtrl.text);
    final customTargetKg = _userEditedTarget ? parseW(_targetCtrl.text) : null;
    final name = _nameCtrl.text.trim();

    if (widget.editing != null) {
      await widget.controller.updateUser(
        widget.editing!.copyWith(
          name: name,
          sex: _sex,
          heightCm: height,
          birthYear: birthYear,
          baselineWeightKg: baselineKg,
          clearBaselineWeight: baselineKg == null,
          targetWeightKg: customTargetKg,
          clearTargetWeight: customTargetKg == null,
          avatarColorIndex: _colorIdx,
        ),
      );
    } else {
      await widget.controller.addUser(
        UserProfile(
          id: 0,
          name: name,
          sex: _sex,
          heightCm: height,
          birthYear: birthYear,
          baselineWeightKg: baselineKg,
          targetWeightKg: customTargetKg,
          avatarColorIndex: _colorIdx,
          createdAt: DateTime.now(),
        ),
      );
    }

    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isJin = widget.controller.unit == WeightUnit.jin;
    final unitStr = widget.controller.unitLabel();
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final rec = _currentRecommendation();

    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: p.border)),
      ),
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: p.border,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.editing == null ? '添加家庭成员' : '编辑身体档案',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: p.textPrimary,
                      ),
                    ),
                  ),
                  if (widget.editing != null &&
                      widget.controller.users.length > 1)
                    CompactIconAction(
                      icon: LucideIcons.trash2,
                      tooltip: '删除成员',
                      color: p.danger,
                      backgroundColor: p.dangerSoft,
                      onTap: () async {
                        final id = widget.editing!.id;
                        Navigator.of(context).pop();
                        await widget.controller.deleteUser(id);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '身高、性别与出生年份用于本地计算体脂率，并自动按健康 BMI 推算最理想的目标体重。',
                style: TextStyle(fontSize: 13, color: p.textMuted, height: 1.45),
              ),
              const SizedBox(height: 16),

              // Avatar color picker (balanced 6 items)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: List.generate(kMemberAvatarColors.length, (i) {
                  final c = kMemberAvatarColors[i];
                  final selected = i == _colorIdx;
                  return ElasticPress(
                    onTap: () => setState(() => _colorIdx = i),
                    minTouchTarget: true,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: selected
                            ? Border.all(color: p.textPrimary, width: 2.5)
                            : null,
                      ),
                      child: selected
                          ? const Icon(
                              LucideIcons.check,
                              size: 16,
                              color: Colors.white,
                            )
                          : null,
                    ),
                  );
                }),
              ),
              const SizedBox(height: 16),

              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      controller: _nameCtrl,
                      decoration: const InputDecoration(
                        labelText: '称呼',
                        hintText: '例如：我 / 家人',
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? '请输入称呼' : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: SlidingPillSegment<UserSex>(
                      height: 48,
                      selected: _sex,
                      onChanged: (next) {
                        setState(() => _sex = next);
                        _onBiometricsChanged();
                      },
                      options: const [
                        PillSegmentOption(value: UserSex.male, label: '男'),
                        PillSegmentOption(value: UserSex.female, label: '女'),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _heightCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: '身高 (cm)',
                      ),
                      validator: (v) {
                        final n = double.tryParse((v ?? '').trim());
                        if (n == null || n < 100 || n > 240) {
                          return '100-240';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _birthYearCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: '出生年份',
                      ),
                      validator: (v) {
                        final n = int.tryParse((v ?? '').trim());
                        if (n == null || n < 1930 || n > 2022) {
                          return '1930-2022';
                        }
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _baselineCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: '当前/大概体重 ($unitStr)',
                        hintText: '用于自动认人',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _targetCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) {
                        if (!_userEditedTarget) {
                          setState(() => _userEditedTarget = true);
                        }
                      },
                      decoration: InputDecoration(
                        labelText: '目标体重 ($unitStr)',
                        hintText: _userEditedTarget ? '自定义目标' : '已自动推荐',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Live BMI-based Scientific Recommendation Card (clean light tint + generous breathing room)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: p.surfaceSubtle,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: p.border),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: p.accentSoft,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        LucideIcons.sparkles,
                        size: 14,
                        color: p.adaptiveAccent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '推荐理想目标 ${_fmtNum(rec.recommendedKg, isJin)} $unitStr（BMI ${rec.targetBmi.toStringAsFixed(1)}）',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: p.textPrimary,
                              fontFeatures: AppTheme.tabularFeatures,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '健康体重区间 ${_fmtNum(rec.minHealthyKg, isJin)} – ${_fmtNum(rec.maxHealthyKg, isJin)} $unitStr，可自由改写',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: p.textMuted,
                              fontFeatures: AppTheme.tabularFeatures,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_userEditedTarget) ...[
                      const SizedBox(width: 8),
                      ElasticPress(
                        onTap: _applyRecommendedTarget,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: p.surface,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: p.border),
                          ),
                          child: Text(
                            '恢复推荐',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: p.adaptiveAccent,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 26),

              SizedBox(
                width: double.infinity,
                height: 50,
                child: FilledButton(
                  onPressed: _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: p.accent,
                    foregroundColor: p.onAccent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    widget.editing == null ? '保存并切换为当前成员' : '保存修改',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
