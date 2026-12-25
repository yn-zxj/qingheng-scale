import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

class PillSegmentOption<T> {
  const PillSegmentOption({
    required this.value,
    required this.label,
    this.icon,
  });

  final T value;
  final String label;
  final IconData? icon;
}

/// Smooth sliding capsule segmented control with concentric rounded corners
/// and zero sharp boxy dividers.
class SlidingPillSegment<T> extends StatelessWidget {
  const SlidingPillSegment({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.height = 46,
  });

  final List<PillSegmentOption<T>> options;
  final T selected;
  final ValueChanged<T> onChanged;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final selectedIndex =
        options.indexWhere((o) => o.value == selected).clamp(0, options.length - 1);

    return Container(
      height: height,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: p.surfaceSubtle,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: p.border, width: 1),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final segmentWidth = constraints.maxWidth / options.length;
          return Stack(
            children: [
              // Animated sliding pill thumb
              AnimatedPositioned(
                duration: const Duration(milliseconds: 240),
                curve: const Cubic(0.32, 0.72, 0, 1),
                left: segmentWidth * selectedIndex,
                top: 0,
                bottom: 0,
                width: segmentWidth,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: p.isDark
                        ? Border.all(
                            color: Colors.white.withValues(alpha: 0.10),
                            width: 0.8,
                          )
                        : null,
                    boxShadow: p.isDark
                        ? null
                        : [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.07),
                              blurRadius: 10,
                              offset: const Offset(0, 2),
                            ),
                          ],
                  ),
                ),
              ),

              // Interactive option labels
              Row(
                children: options.map((opt) {
                  final active = opt.value == selected;
                  return Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        if (!active) {
                          HapticFeedback.selectionClick();
                          onChanged(opt.value);
                        }
                      },
                      child: Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (opt.icon != null) ...[
                              Icon(
                                opt.icon,
                                size: 15,
                                color: active ? p.adaptiveAccent : p.textMuted,
                              ),
                              const SizedBox(width: 5),
                            ],
                            Flexible(
                              child: Text(
                                opt.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: active
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: active
                                      ? p.textPrimary
                                      : p.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          );
        },
      ),
    );
  }
}
