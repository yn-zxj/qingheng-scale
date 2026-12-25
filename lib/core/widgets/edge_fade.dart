import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

/// Adds a subtle 24–32dp transparent edge fade mask (`ShaderMask` + `BlendMode.dstIn`)
/// to horizontal scrollable rows so overflowing chips fade gracefully instead of
/// being hard-clipped at the container edge.
class HorizontalEdgeFade extends StatefulWidget {
  const HorizontalEdgeFade({
    super.key,
    required this.child,
    this.fadeWidth = 28.0,
    this.alwaysFadeRight = true,
  });

  final Widget child;
  final double fadeWidth;

  /// When true, applies a subtle trailing fade on initial layout before any scroll event.
  final bool alwaysFadeRight;

  @override
  State<HorizontalEdgeFade> createState() => _HorizontalEdgeFadeState();
}

class _HorizontalEdgeFadeState extends State<HorizontalEdgeFade> {
  bool _fadeLeft = false;
  late bool _fadeRight;

  @override
  void initState() {
    super.initState();
    _fadeRight = widget.alwaysFadeRight;
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.horizontal) return false;
    final m = notification.metrics;
    final nextLeft = m.pixels > 4.0;
    final nextRight =
        m.maxScrollExtent > 4.0 && (m.maxScrollExtent - m.pixels) > 4.0;

    if (nextLeft != _fadeLeft || nextRight != _fadeRight) {
      setState(() {
        _fadeLeft = nextLeft;
        _fadeRight = nextRight;
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (Rect bounds) {
          final w = bounds.width;
          if (w <= 0 || (!_fadeLeft && !_fadeRight)) {
            return const LinearGradient(
              colors: [Colors.white, Colors.white],
            ).createShader(bounds);
          }

          final frac = (widget.fadeWidth / w).clamp(0.02, 0.22);
          final leftStop = _fadeLeft ? frac : 0.0;
          final rightStop = _fadeRight ? (1.0 - frac) : 1.0;

          return LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              _fadeLeft ? Colors.transparent : Colors.white,
              Colors.white,
              Colors.white,
              _fadeRight ? Colors.transparent : Colors.white,
            ],
            stops: [0.0, leftStop, rightStop, 1.0],
          ).createShader(bounds);
        },
        child: widget.child,
      ),
    );
  }
}

/// Pinned page scaffold shell with a soft 100% -> 0% vertical scroll edge fade
/// right below the title bar (and softly above the floating bottom dock).
class PinnedFadeScaffoldBody extends StatefulWidget {
  const PinnedFadeScaffoldBody({
    super.key,
    required this.title,
    this.actions = const [],
    required this.scrollView,
    this.topFadeHeight = 32.0,
    this.bottomFadeHeight = 56.0,
    this.onScrollPixels,
  });

  final Widget title;
  final List<Widget> actions;
  final Widget scrollView;
  final double topFadeHeight;
  final double bottomFadeHeight;
  final ValueChanged<double>? onScrollPixels;

  @override
  State<PinnedFadeScaffoldBody> createState() => _PinnedFadeScaffoldBodyState();
}

class _PinnedFadeScaffoldBodyState extends State<PinnedFadeScaffoldBody> {
  double _topFadeStrength = 0.0;

  bool _handleScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    final pixels = n.metrics.pixels;
    widget.onScrollPixels?.call(pixels);

    // Smoothly ramp vertical top edge fade from 0.0 at rest to 1.0 after 22dp scroll
    final next = (pixels / 22.0).clamp(0.0, 1.0);
    if ((next - _topFadeStrength).abs() >= 0.03 ||
        (next == 0.0 && _topFadeStrength != 0.0) ||
        (next == 1.0 && _topFadeStrength != 1.0)) {
      setState(() => _topFadeStrength = next);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final overlay = p.isDark
        ? SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent)
        : SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay,
      child: Column(
        children: [
          // Pinned top header with safe area
          ColoredBox(
            color: p.canvas,
            child: SafeArea(
              bottom: false,
              child: SizedBox(
                height: 54,
                child: Padding(
                  padding: const EdgeInsets.only(left: 16, right: 8),
                  child: Row(
                    children: [
                      Expanded(child: widget.title),
                      ...widget.actions,
                    ],
                  ),
                ),
              ),
            ),
          ),

          // Scrollable content with silky top (100% -> 0%) & bottom vertical edge fades
          Expanded(
            child: Stack(
              children: [
                NotificationListener<ScrollNotification>(
                  onNotification: _handleScroll,
                  child: widget.scrollView,
                ),

                // Top silky vertical edge fade below the pinned title bar
                if (_topFadeStrength > 0.01)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: widget.topFadeHeight,
                    child: IgnorePointer(
                      child: Opacity(
                        opacity: _topFadeStrength,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                p.canvas,
                                p.canvas.withValues(alpha: 0.78),
                                p.canvas.withValues(alpha: 0.36),
                                p.canvas.withValues(alpha: 0.10),
                                p.canvas.withValues(alpha: 0.0),
                              ],
                              stops: const [0.0, 0.24, 0.56, 0.82, 1.0],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                // Subtle bottom fade behind the floating capsule dock
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  height: widget.bottomFadeHeight,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [
                            p.canvas.withValues(alpha: 0.92),
                            p.canvas.withValues(alpha: 0.55),
                            p.canvas.withValues(alpha: 0.18),
                            p.canvas.withValues(alpha: 0.0),
                          ],
                          stops: const [0.0, 0.38, 0.72, 1.0],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
