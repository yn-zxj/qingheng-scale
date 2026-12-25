import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme/app_theme.dart';
import '../core/widgets/edge_fade.dart';
import '../core/widgets/elastic_press.dart';
import '../models/body_metrics.dart';
import '../models/measurement_record.dart';
import '../models/user_profile.dart';
import '../services/app_controller.dart';

enum _TrendMetric {
  weight('体重', Color(0xFF0D9488)),
  fat('体脂率', Color(0xFFEA580C)),
  muscle('肌肉量', Color(0xFF2563EB)),
  bmi('BMI', Color(0xFF7C3AED)),
  water('水分率', Color(0xFF0284C7));

  const _TrendMetric(this.label, this.seedColor);
  final String label;
  final Color seedColor;

  Color adaptiveColor(bool isDark) =>
      resolveAdaptivePrimary(seedColor, isDark: isDark);
}

class TrendsTab extends StatefulWidget {
  const TrendsTab({super.key, required this.controller});

  final AppController controller;

  @override
  State<TrendsTab> createState() => _TrendsTabState();
}

class _TrendsTabState extends State<TrendsTab> {
  final Set<_TrendMetric> _selectedMetrics = {_TrendMetric.weight};
  int _rangeDays = 30; // 7, 30, 90, 0 (all)

  void _toggleMetric(_TrendMetric m) {
    setState(() {
      if (_selectedMetrics.contains(m)) {
        _selectedMetrics.remove(m);
      } else {
        _selectedMetrics.add(m);
      }
    });
  }

  double? _extractValue(_TrendMetric metric, BodyMetrics m) {
    final isJin = widget.controller.unit == WeightUnit.jin;
    return switch (metric) {
      _TrendMetric.weight => isJin ? m.weightJin : m.weightKg,
      _TrendMetric.fat => m.fatPercentage,
      _TrendMetric.muscle => m.muscleMassKg == null
          ? null
          : (isJin ? m.muscleMassKg! * 2.0 : m.muscleMassKg!),
      _TrendMetric.bmi => m.bmi,
      _TrendMetric.water => m.waterPercentage,
    };
  }

  String _metricUnit(_TrendMetric metric) {
    return switch (metric) {
      _TrendMetric.weight || _TrendMetric.muscle => widget.controller.unitLabel(),
      _TrendMetric.bmi => '',
      _TrendMetric.fat || _TrendMetric.water => '%',
    };
  }

  Future<void> _showManualDialog() async {
    final c = widget.controller;
    final p = context.palette;
    final unitStr = c.unitLabel();
    final weightCtrl = TextEditingController();
    final impCtrl = TextEditingController();
    final noteCtrl = TextEditingController();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final bottom = MediaQuery.viewInsetsOf(ctx).bottom;
        return Container(
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border(top: BorderSide(color: p.border)),
          ),
          padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '手动补录（${c.activeUser.name}）',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: p.textPrimary,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: weightCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: '体重 ($unitStr)',
                        hintText: c.unit == WeightUnit.jin ? '例如 136.5' : '例如 68.5',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: impCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: '阻抗 Ω（选填）',
                        hintText: '例如 500',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(
                  labelText: '备注（选填）',
                  hintText: '例如：晨起空腹',
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: () async {
                    final raw = double.tryParse(weightCtrl.text.trim());
                    if (raw == null || raw <= 0) return;
                    final kg = c.unit == WeightUnit.jin ? raw / 2.0 : raw;
                    final imp = int.tryParse(impCtrl.text.trim());
                    Navigator.of(ctx).pop();
                    await c.addManualMeasurement(
                      weightKg: kg,
                      impedance: imp,
                      note: noteCtrl.text.trim(),
                    );
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: p.accent,
                    foregroundColor: p.onAccent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text('保存记录'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final p = context.palette;
    final all = c.activeUserMeasurements;

    final cutoff = _rangeDays > 0
        ? DateTime.now().subtract(Duration(days: _rangeDays))
        : DateTime.fromMillisecondsSinceEpoch(0);

    final filtered = <(MeasurementRecord, BodyMetrics)>[];
    for (final r in all.reversed) {
      if (r.recordedAt.isBefore(cutoff)) continue;
      filtered.add((r, c.metricsForRecord(r)!));
    }

    // Preserve deterministic visual ordering of active metrics
    final activeMetrics = _TrendMetric.values
        .where(_selectedMetrics.contains)
        .toList(growable: false);

    return PinnedFadeScaffoldBody(
      title: Text(
        '趋势与记录 · ${c.activeUser.name}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          color: p.textPrimary,
        ),
      ),
      actions: [
        CompactIconAction(
          icon: LucideIcons.plus,
          tooltip: '手动补录',
          color: p.textPrimary,
          onTap: _showManualDialog,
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
              // Multi-Curve Chart Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: p.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Multi-select metric toggle pills with right/left Edge Fade
                    HorizontalEdgeFade(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.only(right: 24),
                        child: Row(
                        children: _TrendMetric.values.map((item) {
                          final active = _selectedMetrics.contains(item);
                          final lineColor = item.adaptiveColor(p.isDark);
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ElasticPress(
                              onTap: () => _toggleMetric(item),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: active
                                      ? lineColor.withValues(alpha: 0.15)
                                      : p.surfaceSubtle,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: active ? lineColor : p.border,
                                    width: active ? 1.2 : 1.0,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        color: active
                                            ? lineColor
                                            : lineColor.withValues(alpha: 0.35),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      item.label,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: active
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: active
                                            ? lineColor
                                            : p.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    ),
                    const SizedBox(height: 10),

                    // Timeframe pills + Multi-curve mode badge
                    Row(
                      children: [
                        for (final days in [7, 30, 90, 0]) ...[
                          ElasticPress(
                            onTap: () => setState(() => _rangeDays = days),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: _rangeDays == days
                                    ? p.surfaceSubtle
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                days == 0 ? '全部' : '$days天',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: _rangeDays == days
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: _rangeDays == days
                                      ? p.textPrimary
                                      : p.textMuted,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        if (activeMetrics.length > 1)
                          Expanded(
                            child: Text(
                              '多线对比',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.end,
                              style: TextStyle(fontSize: 11.5, color: p.textMuted),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    if (activeMetrics.isEmpty)
                      Container(
                        height: 180,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: p.surfaceSubtle,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          '请点击上方任意指标胶囊以显示对应趋势曲线',
                          style: TextStyle(fontSize: 13, color: p.textMuted),
                        ),
                      )
                    else if (filtered.isEmpty)
                      _EmptyChartBox(onManual: _showManualDialog)
                    else
                      SizedBox(
                        height: 220,
                        child: _MultiMetricTrendChart(
                          records: filtered,
                          activeMetrics: activeMetrics,
                          extractValue: _extractValue,
                          unitOf: _metricUnit,
                          targetWeightDisplay:
                              activeMetrics.length == 1 &&
                                      activeMetrics.first ==
                                          _TrendMetric.weight
                                  ? (c.unit == WeightUnit.jin
                                      ? c.activeUser.effectiveTargetWeightKg *
                                          2.0
                                      : c.activeUser.effectiveTargetWeightKg)
                                  : null,
                        ),
                      ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // History list header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '历史记录',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: p.textPrimary,
                    ),
                  ),
                  Text(
                    '共 ${all.length} 条',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: p.textMuted,
                      fontFeatures: AppTheme.tabularFeatures,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              if (all.isEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 34,
                    horizontal: 20,
                  ),
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: p.border),
                  ),
                  child: Column(
                    children: [
                      Icon(LucideIcons.scale, size: 32, color: p.textMuted),
                      const SizedBox(height: 10),
                      Text(
                        '还没有体重记录',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: p.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '直接站上小米体脂秤 2 即可自动同步，也可以手动补录历史体重。',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: p.textMuted),
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _showManualDialog,
                        style: FilledButton.styleFrom(
                          backgroundColor: p.accent,
                          foregroundColor: p.onAccent,
                        ),
                        icon: const Icon(LucideIcons.plus, size: 16),
                        label: const Text('手动补录一条'),
                      ),
                    ],
                  ),
                )
              else
                ...all.map((r) {
                  final m = c.metricsForRecord(r)!;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _HistoryRowCard(
                      controller: c,
                      record: r,
                      metrics: m,
                      onDelete: () async {
                        final deleted = await c.deleteMeasurementWithUndo(r.id);
                        if (deleted != null && context.mounted) {
                          ScaffoldMessenger.of(context)
                            ..clearSnackBars()
                            ..showSnackBar(
                              SnackBar(
                                content: const Text('已删除该条称重记录'),
                                action: SnackBarAction(
                                  label: '撤销',
                                  onPressed: () =>
                                      c.restoreDeletedMeasurement(deleted),
                                ),
                              ),
                            );
                        }
                      },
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

class _EmptyChartBox extends StatelessWidget {
  const _EmptyChartBox({required this.onManual});
  final VoidCallback onManual;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      height: 180,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: p.surfaceSubtle,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.trendingUp, size: 26, color: p.textMuted),
          const SizedBox(height: 8),
          Text(
            '当前时间范围暂无趋势数据',
            style: TextStyle(fontSize: 13, color: p.textMuted),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: onManual,
            child: const Text('手动补录记录'),
          ),
        ],
      ),
    );
  }
}

class _MultiMetricTrendChart extends StatelessWidget {
  const _MultiMetricTrendChart({
    required this.records,
    required this.activeMetrics,
    required this.extractValue,
    required this.unitOf,
    this.targetWeightDisplay,
  });

  final List<(MeasurementRecord, BodyMetrics)> records;
  final List<_TrendMetric> activeMetrics;
  final double? Function(_TrendMetric metric, BodyMetrics m) extractValue;
  final String Function(_TrendMetric metric) unitOf;
  final double? targetWeightDisplay;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final singleMode = activeMetrics.length == 1;

    // Build series data for each active metric
    final bars = <LineChartBarData>[];
    final barMeta = <_TrendMetric>[];

    double minY = 0;
    double maxY = 100;

    if (singleMode) {
      final metric = activeMetrics.first;
      final spots = <FlSpot>[];
      final rawVals = <double>[];
      for (var i = 0; i < records.length; i++) {
        final v = extractValue(metric, records[i].$2);
        if (v != null) {
          spots.add(FlSpot(i.toDouble(), v));
          rawVals.add(v);
        }
      }

      if (spots.isEmpty) {
        return Center(
          child: Text(
            '当前记录缺少「${metric.label}」数据（需赤脚测体脂）',
            style: TextStyle(fontSize: 13, color: p.textMuted),
          ),
        );
      }

      final allVals = [...rawVals, ?targetWeightDisplay];
      final rMin = allVals.reduce(math.min);
      final rMax = allVals.reduce(math.max);
      final span = math.max(1.0, rMax - rMin);
      minY = rMin - span * 0.22;
      maxY = rMax + span * 0.22;

      final color = metric.adaptiveColor(p.isDark);
      barMeta.add(metric);
      bars.add(
        LineChartBarData(
          spots: spots,
          isCurved: spots.length > 2,
          preventCurveOverShooting: true,
          color: color,
          barWidth: 2.6,
          dotData: FlDotData(
            show: true,
            getDotPainter: (_, _, _, _) => FlDotCirclePainter(
              radius: 4,
              color: p.surface,
              strokeColor: color,
              strokeWidth: 2.2,
            ),
          ),
          belowBarData: BarAreaData(
            show: true,
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                color.withValues(alpha: 0.20),
                color.withValues(alpha: 0.0),
              ],
            ),
          ),
        ),
      );
    } else {
      // Multi-curve mode: normalize each series cleanly into 12..88 so different
      // scales (e.g. Weight 70kg vs Fat 19% vs BMI 22) overlay gracefully without squashing!
      minY = 0;
      maxY = 100;

      for (final metric in activeMetrics) {
        final rawEntries = <(int, double)>[];
        for (var i = 0; i < records.length; i++) {
          final v = extractValue(metric, records[i].$2);
          if (v != null) rawEntries.add((i, v));
        }
        if (rawEntries.isEmpty) continue;

        final vals = rawEntries.map((e) => e.$2).toList();
        final rMin = vals.reduce(math.min);
        final rMax = vals.reduce(math.max);
        final span = rMax - rMin;

        final spots = rawEntries.map((e) {
          final norm = span < 0.001
              ? 50.0
              : 14.0 + ((e.$2 - rMin) / span) * 72.0;
          return FlSpot(e.$1.toDouble(), norm);
        }).toList();

        final color = metric.adaptiveColor(p.isDark);
        barMeta.add(metric);
        bars.add(
          LineChartBarData(
            spots: spots,
            isCurved: spots.length > 2,
            preventCurveOverShooting: true,
            color: color,
            barWidth: 2.4,
            dotData: FlDotData(
              show: spots.length <= 24,
              getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                radius: 3.4,
                color: p.surface,
                strokeColor: color,
                strokeWidth: 2.0,
              ),
            ),
            belowBarData: BarAreaData(show: false),
          ),
        );
      }

      if (bars.isEmpty) {
        return Center(
          child: Text(
            '所选指标当前均无可用数据',
            style: TextStyle(fontSize: 13, color: p.textMuted),
          ),
        );
      }
    }

    return Padding(
      padding: const EdgeInsets.only(right: 12, top: 8),
      child: LineChart(
        LineChartData(
          minX: 0,
          maxX: math.max(1, records.length - 1).toDouble(),
          minY: minY,
          maxY: maxY,
          // Audit Redline #5: never clip boundary dots with FlClipData.all()!
          clipData: const FlClipData.none(),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            getDrawingHorizontalLine: (_) => FlLine(
              color: p.border,
              strokeWidth: 1,
            ),
          ),
          borderData: FlBorderData(show: false),
          extraLinesData: targetWeightDisplay == null
              ? const ExtraLinesData()
              : ExtraLinesData(
                  horizontalLines: [
                    HorizontalLine(
                      y: targetWeightDisplay!,
                      color: p.good.withValues(alpha: 0.7),
                      strokeWidth: 1.3,
                      dashArray: [5, 5],
                      label: HorizontalLineLabel(
                        show: true,
                        alignment: Alignment.topRight,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: p.good,
                        ),
                        labelResolver: (_) =>
                            '目标 ${targetWeightDisplay!.toStringAsFixed(1)} ${unitOf(_TrendMetric.weight)}',
                      ),
                    ),
                  ],
                ),
          titlesData: FlTitlesData(
            topTitles:
                const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles:
                const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: singleMode,
                reservedSize: 42,
                getTitlesWidget: (v, meta) {
                  if (v == meta.min || v == meta.max) {
                    return const SizedBox.shrink();
                  }
                  return Text(
                    v.toStringAsFixed(1),
                    style: AppTheme.monoNumeric(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: p.textMuted,
                    ),
                  );
                },
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                interval: math.max(1, (records.length / 4).ceil()).toDouble(),
                getTitlesWidget: (v, _) {
                  final idx = v.round();
                  if (idx < 0 || idx >= records.length) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      DateFormat('M/d').format(records[idx].$1.recordedAt),
                      style: AppTheme.monoNumeric(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: p.textMuted,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) =>
                  p.isDark ? const Color(0xFF272B35) : const Color(0xFF18181B),
              getTooltipItems: (touchedSpots) {
                return touchedSpots.asMap().entries.map((entry) {
                  final i = entry.key;
                  final barSpot = entry.value;
                  final metric = barMeta[barSpot.barIndex];
                  final recIdx = barSpot.x.round().clamp(0, records.length - 1);
                  final rec = records[recIdx];
                  final realVal = extractValue(metric, rec.$2);
                  final u = unitOf(metric);
                  final color = metric.adaptiveColor(true);
                  final dateHeader = i == 0
                      ? '${DateFormat('M月d日 HH:mm').format(rec.$1.recordedAt)}\n'
                      : '';
                  return LineTooltipItem(
                    dateHeader,
                    const TextStyle(
                      color: Colors.white70,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                    children: [
                      TextSpan(
                        text:
                            '${metric.label} ${realVal != null ? realVal.toStringAsFixed(1) : '--'}${u.isNotEmpty ? ' $u' : ''}',
                        style: AppTheme.monoNumeric(
                          color: color,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  );
                }).toList();
              },
            ),
          ),
          lineBarsData: bars,
        ),
      ),
    );
  }
}

class _HistoryRowCard extends StatelessWidget {
  const _HistoryRowCard({
    required this.controller,
    required this.record,
    required this.metrics,
    required this.onDelete,
  });

  final AppController controller;
  final MeasurementRecord record;
  final BodyMetrics metrics;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (String srcLabel, Color srcFg, Color srcBg) = switch (record.source) {
      'ble' => ('蓝牙', p.adaptiveAccent, p.accentSoft),
      'manual' => ('手动', p.info, p.infoSoft),
      _ => ('记录', p.textSecondary, p.surfaceSubtle),
    };

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 13, 8, 13),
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
                      '${controller.formatWeight(record.weightKg)} ${controller.unitLabel()}',
                      style: AppTheme.monoNumeric(
                        fontSize: 17.5,
                        fontWeight: FontWeight.w800,
                        color: p.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: srcBg,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        srcLabel,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: srcFg,
                        ),
                      ),
                    ),
                    if (record.mergedCount > 1) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: p.surfaceSubtle,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '合并 ${record.mergedCount} 次',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: p.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 12,
                  runSpacing: 2,
                  children: [
                    Text(
                      DateFormat('yyyy-MM-dd HH:mm').format(record.recordedAt),
                      style: AppTheme.monoNumeric(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: p.textMuted,
                      ),
                    ),
                    Text(
                      'BMI ${metrics.bmi.toStringAsFixed(1)}',
                      style: AppTheme.monoNumeric(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: p.textSecondary,
                      ),
                    ),
                    if (metrics.fatPercentage != null)
                      Text(
                        '体脂 ${metrics.fatPercentage!.toStringAsFixed(1)}%',
                        style: AppTheme.monoNumeric(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: p.textSecondary,
                        ),
                      ),
                    if (metrics.muscleMassKg != null)
                      Text(
                        '肌肉 ${controller.formatWeight(metrics.muscleMassKg!)}${controller.unitLabel()}',
                        style: AppTheme.monoNumeric(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: p.textSecondary,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          CompactIconAction(
            icon: LucideIcons.trash2,
            tooltip: '删除记录',
            color: p.textMuted,
            size: 17,
            onTap: onDelete,
          ),
        ],
      ),
    );
  }
}
