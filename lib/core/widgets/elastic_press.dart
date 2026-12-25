import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

/// Physical spring press feedback widget (scale 0.97 -> spring rebound 1.0).
class ElasticPress extends StatefulWidget {
  const ElasticPress({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.minTouchTarget = false,
    this.haptic = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool minTouchTarget;
  final bool haptic;

  @override
  State<ElasticPress> createState() => _ElasticPressState();
}

class _ElasticPressState extends State<ElasticPress>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  static const _spring = SpringDescription(
    mass: 1.0,
    stiffness: 420.0,
    damping: 28.0,
  );

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      value: 1.0,
      lowerBound: 0.92,
      upperBound: 1.04,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _down(TapDownDetails _) {
    if (widget.onTap == null && widget.onLongPress == null) return;
    _controller.animateTo(
      0.97,
      duration: const Duration(milliseconds: 100),
      curve: Curves.easeOutCubic,
    );
  }

  void _up() {
    final sim = SpringSimulation(_spring, _controller.value, 1.0, 0.0);
    _controller.animateWith(sim);
  }

  @override
  Widget build(BuildContext context) {
    Widget content = ScaleTransition(
      scale: _controller,
      child: widget.child,
    );

    if (widget.minTouchTarget) {
      content = ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        child: Center(child: content),
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: _down,
      onTapUp: (_) {
        _up();
        if (widget.haptic && widget.onTap != null) {
          HapticFeedback.selectionClick();
        }
        widget.onTap?.call();
      },
      onTapCancel: _up,
      onLongPress: widget.onLongPress == null
          ? null
          : () {
              _up();
              HapticFeedback.mediumImpact();
              widget.onLongPress?.call();
            },
      child: content,
    );
  }
}

/// Ensures any compact icon button satisfies the 48x48dp mobile hit-target redline.
class CompactIconAction extends StatelessWidget {
  const CompactIconAction({
    super.key,
    required this.icon,
    required this.onTap,
    required this.tooltip,
    this.color,
    this.backgroundColor,
    this.borderColor,
    this.size = 19,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;
  final Color? color;
  final Color? backgroundColor;
  final Color? borderColor;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: ElasticPress(
        onTap: onTap,
        minTouchTarget: true,
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: BorderRadius.circular(12),
            border: borderColor != null
                ? Border.all(color: borderColor!, width: 1)
                : null,
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: size, color: color),
        ),
      ),
    );
  }
}
