import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme/app_theme.dart';
import '../core/widgets/elastic_press.dart';
import '../services/app_controller.dart';
import 'balance_tab.dart';
import 'scale_tab.dart';
import 'tools_tab.dart';
import 'trends_tab.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.controller});

  final AppController controller;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  StreamSubscription<String>? _toastSub;
  StreamSubscription<MergeUndoEvent>? _mergeSub;

  @override
  void initState() {
    super.initState();
    _toastSub = widget.controller.toasts.listen((msg) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(msg)));
    });
    _mergeSub = widget.controller.mergeUndoEvents.listen((event) {
      if (!mounted) return;
      final c = widget.controller;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 5),
            margin: const EdgeInsets.fromLTRB(18, 0, 18, 14),
            content: Text(
              '已合并 ${c.mergeWindowMinutes} 分钟内称重（第 ${event.mergedCount} 次）',
            ),
            action: SnackBarAction(
              label: '拆分',
              onPressed: () => c.splitMergedRecord(event),
            ),
          ),
        );
    });
  }

  @override
  void dispose() {
    _toastSub?.cancel();
    _mergeSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final idx = c.activeTabIndex;

    return Scaffold(
      extendBody: true,
      // Audit Redline #8: Wrap each IndexedStack child with TickerMode so inactive tabs run at 0 FPS!
      body: IndexedStack(
        index: idx,
        children: [
          TickerMode(enabled: idx == 0, child: ScaleTab(controller: c)),
          TickerMode(enabled: idx == 1, child: TrendsTab(controller: c)),
          TickerMode(enabled: idx == 2, child: BalanceTab(controller: c)),
          TickerMode(enabled: idx == 3, child: ToolsTab(controller: c)),
        ],
      ),
      bottomNavigationBar: _FloatingCapsuleNavBar(
        currentIndex: idx,
        onSelect: c.setActiveTab,
      ),
    );
  }
}

class _NavItem {
  const _NavItem({required this.icon, required this.label});
  final IconData icon;
  final String label;
}

class _FloatingCapsuleNavBar extends StatelessWidget {
  const _FloatingCapsuleNavBar({
    required this.currentIndex,
    required this.onSelect,
  });

  final int currentIndex;
  final ValueChanged<int> onSelect;

  static const _items = [
    _NavItem(icon: LucideIcons.scale, label: '称重'),
    _NavItem(icon: LucideIcons.trendingUp, label: '趋势'),
    _NavItem(icon: LucideIcons.footprints, label: '平衡'),
    _NavItem(icon: LucideIcons.package2, label: '小物件'),
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(18, 0, 18, 12),
      child: Center(
        heightFactor: 1.0,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: p.surface.withValues(alpha: p.isDark ? 0.94 : 0.96),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: p.isDark
                    ? Colors.white.withValues(alpha: 0.11)
                    : Colors.black.withValues(alpha: 0.06),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: p.isDark ? 0.42 : 0.10),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: p.isDark ? 0.2 : 0.04),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: List.generate(_items.length, (i) {
                final item = _items[i];
                final active = i == currentIndex;
                return Expanded(
                  child: ElasticPress(
                    onTap: () => onSelect(i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: const Cubic(0.32, 0.72, 0, 1),
                      height: 50,
                      decoration: BoxDecoration(
                        color: active ? p.accentSoft : Colors.transparent,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            item.icon,
                            size: 20,
                            color: active ? p.adaptiveAccent : p.textMuted,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight:
                                  active ? FontWeight.w700 : FontWeight.w500,
                              color: active ? p.adaptiveAccent : p.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}
