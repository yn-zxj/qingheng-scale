import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme/app_theme.dart';
import '../core/widgets/ambient_silk_bg.dart';
import '../core/widgets/edge_fade.dart';
import '../core/widgets/elastic_press.dart';
import '../core/widgets/live_waveform_painter.dart';
import '../models/body_metrics.dart';
import '../models/measurement_record.dart';
import '../models/scale_packet.dart';
import '../models/user_profile.dart';
import '../services/app_controller.dart';
import '../services/ble_scale_service.dart';
import 'widgets/ai_advisor_sheet.dart';
import 'widgets/member_sheet.dart';
import 'widgets/settings_sheet.dart';

class ScaleTab extends StatefulWidget {
  const ScaleTab({super.key, required this.controller});

  final AppController controller;

  @override
  State<ScaleTab> createState() => _ScaleTabState();
}

class _ScaleTabState extends State<ScaleTab> {
  bool _heroVisible = true;

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final p = context.palette;
    final records = c.activeUserMeasurements;
    final latest = records.isNotEmpty ? records.first : null;
    final prev = records.length > 1 ? records[1] : null;
    final metrics = latest != null ? c.metricsForRecord(latest) : null;

    final isLive = c.liveStage != ScaleReadingStage.idle && c.liveWeightKg != null;

    return PinnedFadeScaffoldBody(
      onScrollPixels: (pixels) {
        final nextVisible = pixels < 260;
        if (nextVisible != _heroVisible) {
          setState(() => _heroVisible = nextVisible);
        }
      },
      title: Row(
        children: [
          Text(
            '轻衡',
            style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
              color: p.textPrimary,
            ),
          ),
          const SizedBox(width: 10),
          _BleStatusChip(controller: c),
        ],
      ),
      actions: [
        _UnitSwitchPill(controller: c),
        const SizedBox(width: 4),
        CompactIconAction(
          icon: LucideIcons.slidersHorizontal,
          tooltip: '偏好与蓝牙诊断',
          color: p.textPrimary,
          onTap: () => showSettingsSheet(context, controller: c),
        ),
      ],
      scrollView: CustomScrollView(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 108),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                // 1. Multi-member switcher bar
                _MemberStrip(controller: c),
                const SizedBox(height: 14),

                // 2. BLE permission/off banner if needed
                if (c.bleStatus == BleScannerStatus.bluetoothOff ||
                    c.bleStatus == BleScannerStatus.permissionDenied) ...[
                  _BleWarningCard(controller: c),
                  const SizedBox(height: 14),
                ],

                // 3. Borderless Hero Live Weighing Stage
                _HeroWeighingStage(
                  controller: c,
                  latest: latest,
                  previous: prev,
                  metrics: metrics,
                  isLive: isLive,
                  shaderVisible: _heroVisible,
                ),

                // 4. Ambiguous / Guest multi-user confirmation card
                if (c.pendingAssignment != null) ...[
                  const SizedBox(height: 14),
                  _PendingAssignmentCard(
                    controller: c,
                    pending: c.pendingAssignment!,
                  ),
                ],

                const SizedBox(height: 18),

                // 5. Section header + AI Quick Pill
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '体成分详情',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: p.textPrimary,
                            ),
                          ),
                          Text(
                            latest?.impedance != null
                                ? '阻抗 ${latest!.impedance} Ω'
                                : '赤脚站立测完整 8 项',
                            style: AppTheme.monoNumeric(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                              color: p.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (metrics != null)
                      ElasticPress(
                        onTap: () => showAiAdvisorSheet(
                          context,
                          controller: c,
                          latestMetrics: metrics,
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: p.accentSoft,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.sparkles,
                                size: 14,
                                color: p.adaptiveAccent,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                metrics.abnormalItems.isNotEmpty
                                    ? '${metrics.abnormalItems.length} 项待调 · AI 建议'
                                    : 'AI 健康建议',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: p.adaptiveAccent,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),

                // 6. 8-Metric Bento Grid (explicit EdgeInsets.zero prevents default top MediaQuery gap)
                _MetricsBentoGrid(controller: c, metrics: metrics),

                const SizedBox(height: 12),

                // 7. Secondary Insight Strip
                if (metrics != null && latest != null)
                  _SecondaryInsightStrip(
                    controller: c,
                    metrics: metrics,
                    latest: latest,
                  ),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

class _BleStatusChip extends StatelessWidget {
  const _BleStatusChip({required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final st = controller.bleStatus;
    final isLive = controller.liveStage != ScaleReadingStage.idle;

    final (Color fg, Color bg, String text) = switch ((isLive, st)) {
      (true, _) => (p.info, p.infoSoft, '实时接收中'),
      (false, BleScannerStatus.scanning) => (p.good, p.goodSoft, '蓝牙待机'),
      (false, BleScannerStatus.bluetoothOff) => (p.warning, p.warningSoft, '蓝牙关闭'),
      (false, BleScannerStatus.permissionDenied) => (p.danger, p.dangerSoft, '需蓝牙权限'),
      (false, BleScannerStatus.error) => (p.danger, p.dangerSoft, '蓝牙异常'),
      _ => (p.textMuted, p.surfaceSubtle, '准备中'),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

class _UnitSwitchPill extends StatelessWidget {
  const _UnitSwitchPill({required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isJin = controller.unit == WeightUnit.jin;
    return ElasticPress(
      minTouchTarget: true,
      onTap: () => controller.setUnit(isJin ? WeightUnit.kg : WeightUnit.jin),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: p.border),
        ),
        child: Text(
          isJin ? '斤' : 'kg',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: p.adaptiveAccent,
          ),
        ),
      ),
    );
  }
}

class _MemberStrip extends StatelessWidget {
  const _MemberStrip({required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final users = controller.users;
    final activeId = controller.activeUser.id;

    return SizedBox(
      height: 44,
      child: HorizontalEdgeFade(
        alwaysFadeRight: users.length >= 2,
        child: ListView.separated(
          padding: const EdgeInsets.only(right: 20),
          scrollDirection: Axis.horizontal,
        itemCount: users.length + 1,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          if (index == users.length) {
            return ElasticPress(
              onTap: () =>
                  showMemberEditorSheet(context, controller: controller),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 13),
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: p.border),
                ),
                child: Row(
                  children: [
                    Icon(LucideIcons.userPlus, size: 15, color: p.textSecondary),
                    const SizedBox(width: 6),
                    Text(
                      '添加成员',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          final user = users[index];
          final selected = user.id == activeId;
          final avatarColor = kMemberAvatarColors[
              user.avatarColorIndex % kMemberAvatarColors.length];
          final chipAccent =
              resolveAdaptivePrimary(avatarColor, isDark: p.isDark);

          return ElasticPress(
            onTap: () => controller.selectUser(user.id),
            onLongPress: () => showMemberEditorSheet(
              context,
              controller: controller,
              editing: user,
            ),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.fromLTRB(7, 0, 14, 0),
              decoration: BoxDecoration(
                color: selected ? chipAccent.withValues(alpha: 0.15) : p.surface,
                borderRadius: BorderRadius.circular(99),
                border: Border.all(
                  color: selected ? chipAccent : p.border,
                  width: selected ? 1.4 : 1.0,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: avatarColor,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      user.name.isNotEmpty ? user.name.characters.first : '我',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    user.name,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? chipAccent : p.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
      ),
    );
  }
}

class _BleWarningCard extends StatelessWidget {
  const _BleWarningCard({required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isOff = controller.bleStatus == BleScannerStatus.bluetoothOff;
    final fg = isOff ? p.warning : p.danger;
    final bg = isOff ? p.warningSoft : p.dangerSoft;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(
            isOff ? LucideIcons.bluetoothOff : LucideIcons.shieldAlert,
            color: fg,
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              controller.bleError ?? '请打开蓝牙并授予权限以自动捕捉小米体脂秤 2',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: fg,
              ),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: () => controller.ble.startScanning(),
            child: Text(
              '重试',
              style: TextStyle(color: fg, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroWeighingStage extends StatelessWidget {
  const _HeroWeighingStage({
    required this.controller,
    required this.latest,
    required this.previous,
    required this.metrics,
    required this.isLive,
    required this.shaderVisible,
  });

  final AppController controller;
  final MeasurementRecord? latest;
  final MeasurementRecord? previous;
  final BodyMetrics? metrics;
  final bool isLive;
  final bool shaderVisible;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    const outerRadius = 24.0;
    const inset = 20.0;

    final displayWeightKg = isLive ? controller.liveWeightKg! : latest?.weightKg;
    final stage = controller.liveStage;

    final (Color stageColor, Color stageBg, String stageText, IconData stageIcon) =
        switch (stage) {
      ScaleReadingStage.measuring => (
          p.info,
          p.infoSoft,
          '实时称重中 · 数字动态捕捉',
          LucideIcons.activity,
        ),
      ScaleReadingStage.stabilizedMeasuringFat => (
          p.adaptiveAccent,
          p.accentSoft,
          '体重已锁定 · 请赤脚测体脂',
          LucideIcons.sparkles,
        ),
      ScaleReadingStage.complete => (
          p.good,
          p.goodSoft,
          '测量完成 · 已自动保存',
          LucideIcons.circleCheck,
        ),
      _ => (
          p.textSecondary,
          p.surfaceSubtle,
          latest != null
              ? '最近称重 · ${DateFormat('M月d日 HH:mm').format(latest!.recordedAt)}'
              : '光脚上秤即自动捕捉实时体重',
          LucideIcons.radio,
        ),
    };

    final shaderEnergy = switch (stage) {
      ScaleReadingStage.measuring => 1.0,
      ScaleReadingStage.stabilizedMeasuringFat => 0.78,
      ScaleReadingStage.complete => 0.55,
      _ => 0.14,
    };

    final double? deltaKg = (latest != null && previous != null)
        ? latest!.weightKg - previous!.weightKg
        : null;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(outerRadius),
        boxShadow: [
          BoxShadow(
            color: (isLive ? stageColor : Colors.black)
                .withValues(alpha: p.isDark ? (isLive ? 0.22 : 0.28) : (isLive ? 0.14 : 0.05)),
            blurRadius: isLive ? 24 : 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(outerRadius),
        child: Stack(
          children: [
            Positioned.fill(
              child: AmbientSilkBackground(
                baseColor: p.surface,
                accentColor: isLive ? stageColor : p.adaptiveAccent,
                isDark: p.isDark,
                energy: shaderEnergy,
                isVisible: shaderVisible,
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(inset),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Stage Badge (clean, no simulate clutter)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: stageBg,
                      borderRadius: BorderRadius.circular(
                        concentricRadius(outerRadius, inset),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(stageIcon, size: 13.5, color: stageColor),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            stageText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: stageColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 18),

                  // Giant fluid tabular weight readout
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (displayWeightKg != null)
                                TweenAnimationBuilder<double>(
                                  tween: Tween<double>(end: displayWeightKg),
                                  duration: Duration(
                                    milliseconds:
                                        stage == ScaleReadingStage.measuring
                                            ? 140
                                            : 280,
                                  ),
                                  curve: Curves.easeOutCubic,
                                  builder: (context, animatedKg, _) {
                                    return Text(
                                      controller.formatWeight(animatedKg),
                                      style: AppTheme.monoNumeric(
                                        fontSize: 52,
                                        height: 1.0,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -1.5,
                                        color: p.textPrimary,
                                      ),
                                    );
                                  },
                                )
                              else
                                Text(
                                  '--.--',
                                  style: AppTheme.monoNumeric(
                                    fontSize: 52,
                                    height: 1.0,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -1.5,
                                    color: p.textMuted,
                                  ),
                                ),
                              const SizedBox(width: 8),
                              Padding(
                                padding: const EdgeInsets.only(bottom: 7),
                                child: Text(
                                  controller.unitLabel(),
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w600,
                                    color: p.textMuted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (metrics?.bodyScore != null && !isLive) ...[
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: p.accentSoft,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '${metrics!.bodyScore} 分',
                                style: AppTheme.monoNumeric(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: p.adaptiveAccent,
                                ),
                              ),
                              if (metrics!.bodyType != null)
                                Text(
                                  metrics!.bodyType!,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: p.adaptiveAccent,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),

                  // Live animated waveform while data is streaming in before stabilization
                  AnimatedSize(
                    duration: const Duration(milliseconds: 240),
                    curve: Curves.easeOutCubic,
                    child: isLive && controller.liveWaveSamples.isNotEmpty
                        ? Padding(
                            padding: const EdgeInsets.only(top: 14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                LiveWaveformCanvas(
                                  samples: controller.liveWaveSamples,
                                  lineColor: stageColor,
                                  gridColor: p.border,
                                  height: 52,
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      stage == ScaleReadingStage.measuring
                                          ? '正在实时追踪秤面广播读数...'
                                          : stage ==
                                                  ScaleReadingStage
                                                      .stabilizedMeasuringFat
                                              ? '正在通过金属电极测量生物电阻抗...'
                                              : '已完成稳定锁定与体成分计算',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: p.textMuted,
                                      ),
                                    ),
                                    Text(
                                      '${controller.liveWaveSamples.length} 帧',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: p.textMuted,
                                        fontFeatures: AppTheme.tabularFeatures,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),

                  const SizedBox(height: 18),
                  Divider(color: p.border, height: 1),
                  const SizedBox(height: 14),

                  // Bottom 3-column KPI footer
                  Row(
                    children: [
                      Expanded(
                        child: _HeroFooterStat(
                          label: '较上次变化',
                          value: deltaKg == null
                              ? (latest != null ? '首次记录' : '--')
                              : '${deltaKg > 0.005 ? '+' : ''}${controller.formatWeight(deltaKg)} ${controller.unitLabel()}',
                          valueColor: deltaKg == null
                              ? p.textSecondary
                              : (deltaKg < -0.05
                                  ? p.good
                                  : (deltaKg > 0.05
                                      ? p.warning
                                      : p.textSecondary)),
                        ),
                      ),
                      Expanded(
                        child: _HeroFooterStat(
                          label: '目标差距',
                          value: _formatTargetGap(controller, latest),
                          valueColor: p.textPrimary,
                        ),
                      ),
                      Expanded(
                        child: _HeroFooterStat(
                          label: '自动识别',
                          value: '${controller.users.length} 位成员',
                          valueColor: p.adaptiveAccent,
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
    );
  }

  String _formatTargetGap(AppController c, MeasurementRecord? latest) {
    final target = c.activeUser.effectiveTargetWeightKg;
    if (latest == null) {
      return '${c.formatWeight(target)} ${c.unitLabel()}';
    }
    final gap = latest.weightKg - target;
    if (gap.abs() < 0.1) return '已达成';
    final sign = gap > 0 ? '余 ' : '低 ';
    return '$sign${c.formatWeight(gap.abs())} ${c.unitLabel()}';
  }
}

class _HeroFooterStat extends StatelessWidget {
  const _HeroFooterStat({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 11.5, color: p.textMuted)),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTheme.monoNumeric(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: valueColor,
          ),
        ),
      ],
    );
  }
}

class _PendingAssignmentCard extends StatelessWidget {
  const _PendingAssignmentCard({
    required this.controller,
    required this.pending,
  });

  final AppController controller;
  final PendingUserAssignment pending;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.warning.withValues(alpha: 0.6), width: 1.3),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.userCheck, size: 18, color: p.warning),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '新称重 ${controller.formatWeight(pending.weightKg)} ${controller.unitLabel()} · 请确认归属',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: p.textPrimary,
                    fontFeatures: AppTheme.tabularFeatures,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            pending.reason,
            style: TextStyle(fontSize: 12.5, color: p.textMuted),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ...pending.candidateUsers.map((u) {
                return FilledButton.tonal(
                  onPressed: () => controller.resolvePendingAssignment(u),
                  child: Text('记给 ${u.name}'),
                );
              }),
              OutlinedButton(
                onPressed: () => controller.resolvePendingAssignment(null),
                child: const Text('访客忽略'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetricsBentoGrid extends StatelessWidget {
  const _MetricsBentoGrid({
    required this.controller,
    required this.metrics,
  });

  final AppController controller;
  final BodyMetrics? metrics;

  @override
  Widget build(BuildContext context) {
    final m = metrics;
    final items = <_MetricCardData>[
      _MetricCardData(
        title: 'BMI',
        value: m != null ? m.bmi.toStringAsFixed(1) : '--',
        unit: '',
        band: m?.bmiBand,
        hint: '标准 18.5 – 23.9',
      ),
      _MetricCardData(
        title: '体脂率',
        value: m?.fatPercentage != null
            ? m!.fatPercentage!.toStringAsFixed(1)
            : '--',
        unit: '%',
        band: m?.fatBand,
        hint: m?.fatPercentage != null ? 'openScale BIA 算法' : '需赤脚测量',
      ),
      _MetricCardData(
        title: '肌肉量',
        value: m?.muscleMassKg != null
            ? controller.formatWeight(m!.muscleMassKg!)
            : '--',
        unit: controller.unitLabel(),
        band: m?.muscleBand,
        hint: m?.muscleMassKg != null
            ? '占比 ${(m!.muscleMassKg! / m.weightKg * 100).toStringAsFixed(1)}%'
            : '需赤脚测量',
      ),
      _MetricCardData(
        title: '水分率',
        value: m?.waterPercentage != null
            ? m!.waterPercentage!.toStringAsFixed(1)
            : '--',
        unit: '%',
        band: m?.waterBand,
        hint: controller.activeUser.sex == UserSex.female
            ? '建议 45% – 60%'
            : '建议 55% – 65%',
      ),
      _MetricCardData(
        title: '内脏脂肪',
        value: m != null ? m.visceralFat.toStringAsFixed(1) : '--',
        unit: '级',
        band: m?.visceralFatBand,
        hint: '健康范围 < 10',
      ),
      _MetricCardData(
        title: '骨量',
        value:
            m?.boneMassKg != null ? m!.boneMassKg!.toStringAsFixed(2) : '--',
        unit: 'kg',
        band: m?.boneBand,
        hint: m?.boneMassKg != null ? '骨骼矿物质估算' : '需赤脚测量',
      ),
      _MetricCardData(
        title: '蛋白质',
        value: m?.proteinPercentage != null
            ? m!.proteinPercentage!.toStringAsFixed(1)
            : '--',
        unit: '%',
        band: m?.proteinBand,
        hint: '建议 16% – 20%',
      ),
      _MetricCardData(
        title: '基础代谢',
        value: m != null ? '${m.bmr}' : '--',
        unit: 'kcal',
        band: m?.bmrBand,
        hint: '静息日均消耗',
      ),
    ];

    return GridView.builder(
      padding: EdgeInsets.zero,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        mainAxisExtent: 120,
      ),
      itemBuilder: (context, idx) => _MetricCard(data: items[idx]),
    );
  }
}

class _MetricCardData {
  const _MetricCardData({
    required this.title,
    required this.value,
    required this.unit,
    required this.band,
    required this.hint,
  });

  final String title;
  final String value;
  final String unit;
  final MetricBand? band;
  final String hint;
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.data});
  final _MetricCardData data;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tone = data.band?.tone ?? MetricTone.neutral;
    final (fg, bg) = p.toneColors(tone);
    final progress = data.band?.progress ?? 0.0;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  data.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: p.textSecondary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  data.band?.label ?? '待测',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  data.value,
                  style: AppTheme.monoNumeric(
                    fontSize: 23,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                    color: p.textPrimary,
                  ),
                ),
                if (data.unit.isNotEmpty) ...[
                  const SizedBox(width: 4),
                  Text(
                    data.unit,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: p.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: Container(
                  height: 4,
                  color: p.surfaceSubtle,
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: progress.clamp(0.0, 1.0),
                    child: Container(color: fg),
                  ),
                ),
              ),
              const SizedBox(height: 5),
              Text(
                data.hint,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: p.textMuted),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SecondaryInsightStrip extends StatelessWidget {
  const _SecondaryInsightStrip({
    required this.controller,
    required this.metrics,
    required this.latest,
  });

  final AppController controller;
  final BodyMetrics metrics;
  final MeasurementRecord latest;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: _HeroFooterStat(
              label: '理想体重',
              value:
                  '${controller.formatWeight(metrics.idealWeightKg)} ${controller.unitLabel()}',
              valueColor: p.textPrimary,
            ),
          ),
          Expanded(
            child: _HeroFooterStat(
              label: '身体年龄',
              value: metrics.metabolicAge != null
                  ? '${metrics.metabolicAge} 岁'
                  : '--',
              valueColor: p.textPrimary,
            ),
          ),
          Expanded(
            child: _HeroFooterStat(
              label: '最近合并',
              value: latest.mergedCount > 1 ? '已合并 ${latest.mergedCount} 次' : '单次记录',
              valueColor:
                  latest.mergedCount > 1 ? p.adaptiveAccent : p.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
