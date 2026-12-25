import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme/app_theme.dart';
import '../core/widgets/ambient_silk_bg.dart';
import '../core/widgets/edge_fade.dart';
import '../core/widgets/elastic_press.dart';
import '../core/widgets/live_waveform_painter.dart';
import '../models/measurement_record.dart';
import '../services/app_controller.dart';

class BalanceTab extends StatelessWidget {
  const BalanceTab({super.key, required this.controller});

  final AppController controller;

  String _formatDuration(int ms) {
    final sec = ms / 1000.0;
    return sec.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final p = context.palette;
    final phase = c.balancePhase;
    final history = c.activeUserBalanceRecords;
    final latest = c.lastBalanceResult ?? (history.isNotEmpty ? history.first : null);

    final (Color stageColor, Color stageBg, String badgeLabel, String guideText) =
        switch (phase) {
      BalancePhase.idle => (
          p.textSecondary,
          p.surfaceSubtle,
          '闭眼单脚站立测试',
          '点击「开始准备」后，单脚站上体脂秤并闭上双眼，系统会自动开表计时；另一只脚触地或离秤自动停表。',
        ),
      BalancePhase.waitingForFoot => (
          p.warning,
          p.warningSoft,
          '等待单脚站上体脂秤...',
          '请单脚踩稳秤面（当前读数 ${c.balanceCurrentWeightKg.toStringAsFixed(1)} kg），达标后震动提示并立即开始计时。',
        ),
      BalancePhase.balancing => (
          p.info,
          p.infoSoft,
          '闭眼坚持中 · 实时监测重心',
          '保持呼吸平稳！一旦另一只脚落地或重量骤降，系统会自动停表并结算稳定度。',
        ),
      BalancePhase.finished => (
          p.good,
          p.goodSoft,
          '测试完成 · ${c.lastBalanceResult?.gradeLabel ?? ''}',
          '本次测试已自动记录到「${c.activeUser.name}」的平衡力档案中。',
        ),
    };

    return PinnedFadeScaffoldBody(
      title: Text(
        '平衡力测试 · ${c.activeUser.name}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          color: p.textPrimary,
        ),
      ),
      scrollView: CustomScrollView(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 108),
            sliver: SliverList(
            delegate: SliverChildListDelegate([
              // Borderless Hero Balance Timer Stage
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: (phase == BalancePhase.balancing
                              ? stageColor
                              : Colors.black)
                          .withValues(
                        alpha: p.isDark
                            ? (phase == BalancePhase.balancing ? 0.22 : 0.28)
                            : (phase == BalancePhase.balancing ? 0.14 : 0.05),
                      ),
                      blurRadius: phase == BalancePhase.balancing ? 24 : 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: AmbientSilkBackground(
                          baseColor: p.surface,
                          accentColor: stageColor,
                          isDark: p.isDark,
                          energy: phase == BalancePhase.balancing ? 0.95 : 0.12,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: stageBg,
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    phase == BalancePhase.balancing
                                        ? LucideIcons.timer
                                        : LucideIcons.footprints,
                                    size: 14,
                                    color: stageColor,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    badgeLabel,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: stageColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 18),

                            // Big Tabular Millisecond Stopwatch
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Expanded(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.baseline,
                                      textBaseline: TextBaseline.alphabetic,
                                      children: [
                                        Text(
                                          _formatDuration(c.balanceElapsedMs),
                                          style: AppTheme.monoNumeric(
                                            fontSize: 52,
                                            height: 1.0,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: -1.5,
                                            color: p.textPrimary,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          '秒',
                                          style: TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w600,
                                            color: p.textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (phase == BalancePhase.balancing) ...[
                                  const SizedBox(width: 10),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        '${c.balanceCurrentWeightKg.toStringAsFixed(1)} kg',
                                        style: AppTheme.monoNumeric(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                          color: stageColor,
                                        ),
                                      ),
                                      Text(
                                        '实时受力',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: p.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),

                            const SizedBox(height: 14),

                            // Real-time vertical stability oscillograph
                            LiveWaveformCanvas(
                              samples: c.balanceWaveSamples,
                              lineColor: stageColor,
                              gridColor: p.border,
                              height: 64,
                              centered: true,
                              maxDeviation: 1.5,
                            ),
                            const SizedBox(height: 12),

                            Text(
                              guideText,
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.45,
                                color: p.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 18),

                            // Primary action button
                            Row(
                              children: [
                                Expanded(
                                  child: SizedBox(
                                    height: 48,
                                    child: FilledButton.icon(
                                      onPressed: () {
                                        if (phase == BalancePhase.idle ||
                                            phase == BalancePhase.finished) {
                                          c.armBalanceTest();
                                        } else {
                                          c.cancelBalanceTest();
                                        }
                                      },
                                      style: FilledButton.styleFrom(
                                        backgroundColor:
                                            (phase == BalancePhase.idle ||
                                                    phase ==
                                                        BalancePhase.finished)
                                                ? p.accent
                                                : p.surfaceSubtle,
                                        foregroundColor:
                                            (phase == BalancePhase.idle ||
                                                    phase ==
                                                        BalancePhase.finished)
                                                ? p.onAccent
                                                : p.textPrimary,
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                        ),
                                      ),
                                      icon: Icon(
                                        (phase == BalancePhase.idle ||
                                                phase == BalancePhase.finished)
                                            ? LucideIcons.play
                                            : LucideIcons.square,
                                        size: 16,
                                      ),
                                      label: Text(
                                        switch (phase) {
                                          BalancePhase.idle => '开始准备（等待单脚上秤）',
                                          BalancePhase.waitingForFoot => '取消等待',
                                          BalancePhase.balancing => '提前中止',
                                          BalancePhase.finished => '再测一次',
                                        },
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              if (latest != null) ...[
                const SizedBox(height: 16),
                _BalanceResultSummary(record: latest),
              ],

              const SizedBox(height: 20),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '平衡力历史',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: p.textPrimary,
                    ),
                  ),
                  Text(
                    '共 ${history.length} 次',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: p.textMuted,
                      fontFeatures: AppTheme.tabularFeatures,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              if (history.isEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 30,
                    horizontal: 20,
                  ),
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: p.border),
                  ),
                  child: Column(
                    children: [
                      Icon(LucideIcons.activity, size: 28, color: p.textMuted),
                      const SizedBox(height: 8),
                      Text(
                        '还没有平衡测试记录',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: p.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '每天练习 1 分钟闭眼单脚站立，可显著提升核心控制力与前庭平衡感。',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12.5, color: p.textMuted),
                      ),
                    ],
                  ),
                )
              else
                ...history.map((r) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                      decoration: BoxDecoration(
                        color: p.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: p.border),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      '${r.durationSeconds.toStringAsFixed(2)} 秒',
                                      style: AppTheme.monoNumeric(
                                        fontSize: 16.5,
                                        fontWeight: FontWeight.w800,
                                        color: p.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: p.accentSoft,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        '${r.gradeLabel} · ${r.stabilityScore}分',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: p.adaptiveAccent,
                                          fontFeatures:
                                              AppTheme.tabularFeatures,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${DateFormat('yyyy-MM-dd HH:mm').format(r.recordedAt)}  ·  重心抖动 ±${r.swayKg.toStringAsFixed(2)} kg',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: p.textMuted,
                                    fontFeatures: AppTheme.tabularFeatures,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          CompactIconAction(
                            icon: LucideIcons.trash2,
                            tooltip: '删除',
                            color: p.textMuted,
                            size: 17,
                            onTap: () => c.deleteBalanceRecord(r.id),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
            ]),
          ),
        ),
      ],
      ),
    );
  }
}

class _BalanceResultSummary extends StatelessWidget {
  const _BalanceResultSummary({required this.record});
  final BalanceRecord record;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: _StatCol(
              label: '最近坚持',
              val: '${record.durationSeconds.toStringAsFixed(1)} 秒',
            ),
          ),
          Expanded(
            child: _StatCol(
              label: '稳定度评分',
              val: '${record.stabilityScore} / 100',
            ),
          ),
          Expanded(
            child: _StatCol(
              label: '垂直晃动',
              val: '±${record.swayKg.toStringAsFixed(2)} kg',
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCol extends StatelessWidget {
  const _StatCol({required this.label, required this.val});
  final String label;
  final String val;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 11.5, color: p.textMuted)),
        const SizedBox(height: 3),
        Text(
          val,
          style: AppTheme.monoNumeric(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: p.textPrimary,
          ),
        ),
      ],
    );
  }
}
