import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/edge_fade.dart';
import '../../core/widgets/elastic_press.dart';
import '../../models/body_metrics.dart';
import '../../services/ai_advisor_service.dart';
import '../../services/app_controller.dart';
import 'settings_sheet.dart';

Future<void> showAiAdvisorSheet(
  BuildContext context, {
  required AppController controller,
  required BodyMetrics latestMetrics,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _AiAdvisorSheet(
      controller: controller,
      latestMetrics: latestMetrics,
    ),
  );
}

class _AiAdvisorSheet extends StatefulWidget {
  const _AiAdvisorSheet({
    required this.controller,
    required this.latestMetrics,
  });

  final AppController controller;
  final BodyMetrics latestMetrics;

  @override
  State<_AiAdvisorSheet> createState() => _AiAdvisorSheetState();
}

class _AiAdvisorSheetState extends State<_AiAdvisorSheet> {
  final TextEditingController _promptCtrl = TextEditingController();
  bool _loading = false;
  int _loadingStep = 0;
  String? _error;
  Timer? _stepTimer;

  static const _suggestedPrompts = [
    '解读当前不达标指标并给调整方案',
    '帮我制定 4 周饮食与运动计划',
    '结合近期记录分析体重变化趋势',
    '如何科学安全地降低内脏脂肪？',
  ];

  @override
  void dispose() {
    _stepTimer?.cancel();
    _promptCtrl.dispose();
    super.dispose();
  }

  Future<void> _askAi(String question) async {
    final q = question.trim();
    if (q.isEmpty || _loading) return;

    final c = widget.controller;
    if (!c.aiConfig.isConfigured) {
      setState(
        () => _error = '尚未配置 AI 接口密钥，请先在设置中填写 DeepSeek / OpenAI API Key',
      );
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _loadingStep = 0;
      _error = null;
    });

    _stepTimer?.cancel();
    _stepTimer = Timer(const Duration(milliseconds: 550), () {
      if (mounted && _loading) setState(() => _loadingStep = 1);
    });

    try {
      final report = await c.aiService.analyzeHealth(
        config: c.aiConfig,
        user: c.activeUser,
        latestMetrics: widget.latestMetrics,
        recentHistory: c.activeUserMeasurements,
        unit: c.unit,
        userQuestion: q,
      );
      if (!mounted) return;
      _stepTimer?.cancel();
      setState(() => _loadingStep = 2);
      await Future<void>.delayed(const Duration(milliseconds: 160));
      if (!mounted) return;
      c.setLastAiReport(report);
      setState(() {
        _loading = false;
        _promptCtrl.clear();
      });
    } catch (e) {
      if (!mounted) return;
      _stepTimer?.cancel();
      setState(() {
        _loading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final p = context.palette;
    final abnormal = widget.latestMetrics.abnormalItems;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final configured = c.aiConfig.isConfigured;
        final report = c.lastAiReport;

        return DraggableScrollableSheet(
          initialChildSize: 0.86,
          minChildSize: 0.55,
          maxChildSize: 0.96,
          expand: false,
          builder: (context, scrollCtrl) {
            return Container(
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(24)),
                border: Border(top: BorderSide(color: p.border)),
              ),
              child: Column(
                children: [
                  // Drag handle + Header
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
                    child: Column(
                      children: [
                        Container(
                          width: 38,
                          height: 4,
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: p.border,
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                        Row(
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: p.accentSoft,
                                borderRadius: BorderRadius.circular(11),
                              ),
                              alignment: Alignment.center,
                              child: Icon(
                                LucideIcons.sparkles,
                                size: 17,
                                color: p.adaptiveAccent,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'AI 健康顾问',
                                    style: TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                      color: p.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    configured
                                        ? '${c.aiConfig.preset.label} · ${c.aiConfig.model}'
                                        : '支持 DeepSeek / OpenAI 兼容接口',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: p.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (report != null && !_loading)
                              CompactIconAction(
                                icon: LucideIcons.copy,
                                tooltip: '复制完整建议',
                                color: p.textSecondary,
                                onTap: () async {
                                  await Clipboard.setData(
                                    ClipboardData(text: report.toPlainText()),
                                  );
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('已复制 AI 健康建议'),
                                      ),
                                    );
                                  }
                                },
                              ),
                            CompactIconAction(
                              icon: LucideIcons.settings2,
                              tooltip: '配置 AI 接口',
                              color: p.textSecondary,
                              onTap: () async {
                                Navigator.of(context).pop();
                                await showSettingsSheet(
                                  context,
                                  controller: c,
                                );
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  Divider(color: p.border, height: 1),

                  // Scrollable body
                  Expanded(
                    child: ListView(
                      controller: scrollCtrl,
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                      children: [
                        if (abnormal.isNotEmpty) ...[
                          Text(
                            '本次待关注指标',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: p.textMuted,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: abnormal.map((a) {
                              final (fg, bg) = p.toneColors(a.tone);
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: bg,
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text(
                                  '${a.name} ${a.valueText} · ${a.bandLabel}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: fg,
                                    fontFeatures: AppTheme.tabularFeatures,
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 16),
                        ],

                        if (!configured) ...[
                          _UnconfiguredAiCard(
                            onOpenSettings: () async {
                              Navigator.of(context).pop();
                              await showSettingsSheet(context, controller: c);
                            },
                          ),
                        ] else ...[
                          Text(
                            '快捷分析建议',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: p.textMuted,
                            ),
                          ),
                          const SizedBox(height: 8),
                          HorizontalEdgeFade(
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.only(right: 24),
                              child: Row(
                                children: _suggestedPrompts.map((prompt) {
                                  return Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: ElasticPress(
                                      onTap: _loading
                                          ? null
                                          : () => _askAi(prompt),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 9,
                                        ),
                                        decoration: BoxDecoration(
                                          color: p.surfaceSubtle,
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(color: p.border),
                                        ),
                                        child: Text(
                                          prompt,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: p.textPrimary,
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),

                          if (_loading)
                            _ThinkingStepsCard(
                              step: _loadingStep,
                              providerLabel: c.aiConfig.preset.label,
                            )
                          else if (_error != null)
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: p.dangerSoft,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    LucideIcons.circleAlert,
                                    size: 18,
                                    color: p.danger,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      _error!,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: p.danger,
                                        height: 1.45,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else if (report != null)
                            _IntelligentReportView(report: report)
                          else
                            Container(
                              padding: const EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                color: p.surfaceSubtle,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Column(
                                children: [
                                  Icon(
                                    LucideIcons.sparkles,
                                    size: 26,
                                    color: p.adaptiveAccent,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    '点击上方快捷胶囊或输入问题，AI 将结合你的体成分数据生成可视化健康调整方案。',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: p.textSecondary,
                                      height: 1.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),

                  // Bottom custom prompt input bar
                  if (configured)
                    Container(
                      padding: EdgeInsets.fromLTRB(
                        16,
                        10,
                        12,
                        12 + bottomInset,
                      ),
                      decoration: BoxDecoration(
                        color: p.surface,
                        border: Border(top: BorderSide(color: p.border)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _promptCtrl,
                              enabled: !_loading,
                              textInputAction: TextInputAction.send,
                              onSubmitted: _askAi,
                              decoration: InputDecoration(
                                hintText: '输入你的问题，如：晚饭怎么吃更利于降内脏脂肪？',
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 11,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(99),
                                  borderSide: BorderSide(color: p.border),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(99),
                                  borderSide: BorderSide(color: p.border),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(99),
                                  borderSide: BorderSide(
                                    color: p.adaptiveAccent,
                                    width: 1.4,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 46,
                            height: 46,
                            child: FilledButton(
                              onPressed: _loading
                                  ? null
                                  : () => _askAi(_promptCtrl.text),
                              style: FilledButton.styleFrom(
                                padding: EdgeInsets.zero,
                                backgroundColor: p.accent,
                                foregroundColor: p.onAccent,
                                shape: const CircleBorder(),
                              ),
                              child: const Icon(LucideIcons.arrowUp, size: 18),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _UnconfiguredAiCard extends StatelessWidget {
  const _UnconfiguredAiCard({required this.onOpenSettings});
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: p.surfaceSubtle,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.border),
      ),
      child: Column(
        children: [
          Icon(LucideIcons.keyRound, size: 28, color: p.adaptiveAccent),
          const SizedBox(height: 10),
          Text(
            '先配置 DeepSeek 或 OpenAI 密钥',
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: p.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '密钥仅保存在你的手机本地，直连你指定的接口地址，用于分析不达标指标并生成饮食与运动调整方案。',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: p.textMuted, height: 1.5),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onOpenSettings,
            style: FilledButton.styleFrom(
              backgroundColor: p.accent,
              foregroundColor: p.onAccent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(LucideIcons.settings2, size: 16),
            label: const Text('前往设置配置接口'),
          ),
        ],
      ),
    );
  }
}

class _ThinkingStepsCard extends StatelessWidget {
  const _ThinkingStepsCard({
    required this.step,
    required this.providerLabel,
  });

  final int step;
  final String providerLabel;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final steps = [
      '汇总最新体成分与不达标指标',
      '请求 $providerLabel 深度分析与归因',
      '生成结构化健康调整卡片',
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.surfaceSubtle,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: List.generate(steps.length, (i) {
          final done = i < step;
          final active = i == step;
          return Padding(
            padding: EdgeInsets.only(bottom: i == steps.length - 1 ? 0 : 12),
            child: Row(
              children: [
                if (done)
                  Icon(LucideIcons.circleCheck, size: 17, color: p.good)
                else if (active)
                  SizedBox(
                    width: 17,
                    height: 17,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: p.adaptiveAccent,
                    ),
                  )
                else
                  Icon(LucideIcons.circle, size: 17, color: p.textMuted),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    steps[i],
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                      color: active
                          ? p.textPrimary
                          : (done ? p.textSecondary : p.textMuted),
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }
}

/// Intelligent structured UI renderer for AI health reports (zero raw JSON).
class _IntelligentReportView extends StatelessWidget {
  const _IntelligentReportView({required this.report});
  final AiHealthReport report;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    if (!report.isStructured) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: p.surfaceSubtle,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: p.border),
        ),
        child: SelectableText(
          report.rawFallbackText,
          style: TextStyle(
            fontSize: 13.5,
            height: 1.6,
            color: p.textPrimary,
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Executive Summary Card (clean calibrated accentSoft surface)
        if (report.summary.isNotEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: p.accentSoft,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: p.adaptiveAccent.withValues(alpha: 0.22),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      LucideIcons.sparkles,
                      size: 15,
                      color: p.adaptiveAccent,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '核心评估',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: p.adaptiveAccent,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      DateFormat('HH:mm').format(report.generatedAt),
                      style: AppTheme.monoNumeric(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: p.adaptiveAccent,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  report.summary,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.55,
                    color: p.textPrimary,
                  ),
                ),
              ],
            ),
          ),

        // 2. Quantitative Daily Action KPI Strip (Uniform height & locked typography)
        if (report.dailyKcal.isNotEmpty || report.dailyWater.isNotEmpty) ...[
          const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (report.dailyKcal.isNotEmpty)
                  Expanded(
                    child: _MiniKpiCard(
                      icon: LucideIcons.flame,
                      label: '每日建议热量',
                      rawValue: report.dailyKcal,
                      tint: p.warning,
                      softTint: p.warningSoft,
                    ),
                  ),
                if (report.dailyKcal.isNotEmpty && report.dailyWater.isNotEmpty)
                  const SizedBox(width: 10),
                if (report.dailyWater.isNotEmpty)
                  Expanded(
                    child: _MiniKpiCard(
                      icon: LucideIcons.droplets,
                      label: '每日建议饮水',
                      rawValue: report.dailyWater,
                      tint: p.info,
                      softTint: p.infoSoft,
                    ),
                  ),
              ],
            ),
          ),
        ],

        // 3. Individual Indicator Diagnosis Cards
        if (report.indicators.isNotEmpty) ...[
          const SizedBox(height: 14),
          _SectionHeading(icon: LucideIcons.activity, title: '重点指标逐项解读'),
          const SizedBox(height: 8),
          ...report.indicators.map((item) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: p.surfaceSubtle,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: p.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 4,
                          height: 15,
                          decoration: BoxDecoration(
                            color: p.adaptiveAccent,
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            item.metric,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: p.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (item.analysis.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        item.analysis,
                        style: TextStyle(
                          fontSize: 13,
                          color: p.textSecondary,
                          height: 1.5,
                        ),
                      ),
                    ],
                    if (item.action.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: p.surface,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: p.border),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Icon(
                                LucideIcons.arrowRight,
                                size: 13.5,
                                color: p.adaptiveAccent,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                item.action,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: p.textPrimary,
                                  height: 1.45,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }),
        ],

        // 4. Numbered Diet Action Plan
        if (report.dietTips.isNotEmpty) ...[
          const SizedBox(height: 8),
          _ReportBlock(
            icon: LucideIcons.utensils,
            title: '饮食调整方案',
            child: _NumberedList(items: report.dietTips),
          ),
        ],

        // 5. Numbered Exercise & Lifestyle Prescription
        if (report.exerciseTips.isNotEmpty) ...[
          const SizedBox(height: 12),
          _ReportBlock(
            icon: LucideIcons.dumbbell,
            title: '运动与作息处方',
            child: _NumberedList(items: report.exerciseTips),
          ),
        ],

        // 6. Stage Goal Banner
        if (report.stageGoal.isNotEmpty) ...[
          const SizedBox(height: 12),
          _ReportBlock(
            icon: LucideIcons.target,
            title: '2–4 周阶段小目标',
            child: Text(
              report.stageGoal,
              style: TextStyle(
                fontSize: 13,
                height: 1.55,
                color: p.textPrimary,
              ),
            ),
          ),
        ],

        const SizedBox(height: 12),
        Text(
          '以上建议由 ${report.modelName} 基于体脂秤数据生成，仅供日常健康管理参考，不替代专业医疗诊断。',
          style: TextStyle(fontSize: 11, color: p.textMuted),
        ),
      ],
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.icon, required this.title});
  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: [
        Icon(icon, size: 15, color: p.adaptiveAccent),
        const SizedBox(width: 7),
        Text(
          title,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: p.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _MiniKpiCard extends StatelessWidget {
  const _MiniKpiCard({
    required this.icon,
    required this.label,
    required this.rawValue,
    required this.tint,
    required this.softTint,
  });

  final IconData icon;
  final String label;
  final String rawValue;
  final Color tint;
  final Color softTint;

  /// Extracts primary numeric range, trailing unit (e.g. kcal / L / ml),
  /// and optional parenthetical note so both KPI cards stay single-line and aligned.
  ({String number, String unit, String? note}) _parseValue(String text) {
    var main = text.trim();
    String? note;
    final parenMatch = RegExp(r'^([^（(]+?)\s*[（(](.+)[）)]$').firstMatch(main);
    if (parenMatch != null) {
      main = parenMatch.group(1)!.trim();
      note = parenMatch.group(2)!.trim();
    }

    final unitMatch = RegExp(
      r'^(.+?)\s*(kcal|千卡|大卡|ml|mL|L|升|g|kg|斤|%)$',
      caseSensitive: false,
    ).firstMatch(main);
    if (unitMatch != null) {
      return (
        number: unitMatch.group(1)!.trim(),
        unit: unitMatch.group(2)!.trim(),
        note: note,
      );
    }
    return (number: main, unit: '', note: note);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final parsed = _parseValue(rawValue);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.surfaceSubtle,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: softTint,
                  borderRadius: BorderRadius.circular(7),
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 13, color: tint),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: p.textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  parsed.number,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.monoNumeric(
                    fontSize: 17,
                    height: 1.15,
                    letterSpacing: -0.6,
                    fontWeight: FontWeight.w800,
                    color: p.textPrimary,
                  ),
                ),
              ),
              if (parsed.unit.isNotEmpty) ...[
                const SizedBox(width: 4),
                Text(
                  parsed.unit,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: p.textMuted,
                  ),
                ),
              ],
            ],
          ),
          if (parsed.note != null && parsed.note!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              parsed.note!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                height: 1.35,
                color: p.textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReportBlock extends StatelessWidget {
  const _ReportBlock({
    required this.icon,
    required this.title,
    required this.child,
  });

  final IconData icon;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: p.surfaceSubtle,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionHeading(icon: icon, title: title),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _NumberedList extends StatelessWidget {
  const _NumberedList({required this.items});
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: List.generate(items.length, (i) {
        return Padding(
          padding: EdgeInsets.only(bottom: i == items.length - 1 ? 0 : 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 22,
                height: 22,
                margin: const EdgeInsets.only(top: 1),
                decoration: BoxDecoration(
                  color: p.accentSoft,
                  borderRadius: BorderRadius.circular(7),
                ),
                alignment: Alignment.center,
                child: Text(
                  '0${i + 1}',
                  style: AppTheme.monoNumeric(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: p.adaptiveAccent,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  items[i],
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.55,
                    color: p.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}
