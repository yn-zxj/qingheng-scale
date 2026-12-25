import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme/app_theme.dart';
import '../core/widgets/edge_fade.dart';
import '../core/widgets/elastic_press.dart';
import '../services/app_controller.dart';
import 'widgets/member_sheet.dart';
import 'widgets/settings_sheet.dart';

class ToolsTab extends StatelessWidget {
  const ToolsTab({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final p = context.palette;
    final netKg = c.smallObjectNetKg;
    final netGrams = (netKg * 1000).round();
    final tareGrams = (c.tareWeightKg * 1000).round();

    return PinnedFadeScaffoldBody(
      title: Text(
        '小物件与成员',
        style: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          color: p.textPrimary,
        ),
      ),
      actions: [
        CompactIconAction(
          icon: LucideIcons.slidersHorizontal,
          tooltip: '偏好设置',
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
                // 1. Ultra-minimal Small Object Precision Scale Stage (Real-time + Tare only)
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: p.isDark ? 0.25 : 0.05,
                        ),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: p.accentSoft,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.package2,
                              size: 14,
                              color: p.adaptiveAccent,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                '小物件称重 · 100g 起测（不计入体重）',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: p.adaptiveAccent,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Animated live gram readout (strict monospace digits)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  TweenAnimationBuilder<double>(
                                    tween:
                                        Tween<double>(end: netGrams.toDouble()),
                                    duration: const Duration(milliseconds: 160),
                                    curve: Curves.easeOutCubic,
                                    builder: (_, val, _) {
                                      return Text(
                                        val.round().toString(),
                                        style: AppTheme.monoNumeric(
                                          fontSize: 50,
                                          height: 1.0,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -1.4,
                                          color: p.textPrimary,
                                        ),
                                      );
                                    },
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'g',
                                    style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w600,
                                      color: p.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '${netKg.toStringAsFixed(2)} kg · ${(netKg * 2).toStringAsFixed(2)} 斤',
                                style: AppTheme.monoNumeric(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: p.textSecondary,
                                ),
                              ),
                              if (tareGrams > 0)
                                Text(
                                  '已去皮 $tareGrams g',
                                  style: AppTheme.monoNumeric(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: p.warning,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),

                      // Single clean Tare action button
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: tareGrams > 0
                            ? OutlinedButton.icon(
                                onPressed: c.resetTare,
                                style: OutlinedButton.styleFrom(
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                icon: const Icon(LucideIcons.rotateCcw, size: 16),
                                label: const Text(
                                  '取消去皮（恢复毛重）',
                                  style: TextStyle(fontWeight: FontWeight.w600),
                                ),
                              )
                            : FilledButton.tonalIcon(
                                onPressed: c.tareSmallObject,
                                style: FilledButton.styleFrom(
                                  backgroundColor: p.accentSoft,
                                  foregroundColor: p.adaptiveAccent,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                icon: const Icon(LucideIcons.scale, size: 16),
                                label: const Text(
                                  '去皮归零（先放容器再点此清零）',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 22),

                // 2. Family Members & Auto-Recognition Profiles
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '家庭成员与自动认人',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: p.textPrimary,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () =>
                          showMemberEditorSheet(context, controller: c),
                      icon: const Icon(LucideIcons.userPlus, size: 15),
                      label: const Text('新增成员'),
                    ),
                  ],
                ),
                Text(
                  '上秤时系统会根据每位成员的近期体重（±4.5 kg）自动归属，无需每次手动切换。',
                  style: TextStyle(fontSize: 12.5, color: p.textMuted),
                ),
                const SizedBox(height: 10),

                ...c.users.map((u) {
                  final avatarColor = kMemberAvatarColors[
                      u.avatarColorIndex % kMemberAvatarColors.length];
                  final refW = c.latestWeightForUser(u.id);
                  final isCurrent = u.id == c.activeUser.id;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: ElasticPress(
                      onTap: () => showMemberEditorSheet(
                        context,
                        controller: c,
                        editing: u,
                      ),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: p.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isCurrent
                                ? p.adaptiveAccent.withValues(alpha: 0.6)
                                : p.border,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: avatarColor,
                                borderRadius: BorderRadius.circular(13),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                u.name.isNotEmpty
                                    ? u.name.characters.first
                                    : '我',
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        u.name,
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                          color: p.textPrimary,
                                        ),
                                      ),
                                      if (isCurrent) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: p.accentSoft,
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            '当前',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: p.adaptiveAccent,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      '${u.sexLabel} · ${u.heightCm.toStringAsFixed(0)}cm · ${u.age}岁'
                                      '${refW != null ? ' · 参考 ${c.formatWeight(refW)}${c.unitLabel()}' : ''}',
                                      maxLines: 1,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: p.textMuted,
                                        fontFeatures: AppTheme.tabularFeatures,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              LucideIcons.chevronRight,
                              size: 18,
                              color: p.textMuted,
                            ),
                          ],
                        ),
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
