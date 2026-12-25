import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Impeller GLSL silk ambient shader with full power/a11y guardrails:
/// - RepaintBoundary + CustomPainter(repaint: controller) -> zero widget rebuilds
/// - Pauses on app background via AppLifecycleListener
/// - Pauses when off-screen or non-active tab via [isVisible] & TickerMode
/// - Freezes on uTime = 0.0 when MediaQuery.disableAnimationsOf(context) is true
class AmbientSilkBackground extends StatefulWidget {
  const AmbientSilkBackground({
    super.key,
    required this.baseColor,
    required this.accentColor,
    required this.isDark,
    this.energy = 0.0,
    this.isVisible = true,
  });

  final Color baseColor;
  final Color accentColor;
  final bool isDark;

  /// 0.0 = calm idle shimmer, 1.0 = energized real-time weighing state.
  final double energy;
  final bool isVisible;

  @override
  State<AmbientSilkBackground> createState() => _AmbientSilkBackgroundState();
}

class _AmbientSilkBackgroundState extends State<AmbientSilkBackground>
    with SingleTickerProviderStateMixin {
  static Future<ui.FragmentProgram>? _cachedProgram;

  late final AnimationController _controller;
  late final AppLifecycleListener _lifecycleListener;
  ui.FragmentShader? _shader;
  bool _appResumed = true;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 60),
    );
    _lifecycleListener = AppLifecycleListener(
      onPause: () => _setRunning(false),
      onHide: () => _setRunning(false),
      onResume: () => _setRunning(true),
    );
    _loadShader();
  }

  Future<void> _loadShader() async {
    try {
      _cachedProgram ??=
          ui.FragmentProgram.fromAsset('shaders/ambient_silk.frag');
      final program = await _cachedProgram!;
      if (!mounted) return;
      setState(() => _shader = program.fragmentShader());
      _syncTicker();
    } catch (_) {
      // Graceful fallback to clean solid/gradient surface in widget test environments
    }
  }

  void _setRunning(bool resumed) {
    _appResumed = resumed;
    _syncTicker();
  }

  void _syncTicker() {
    if (!mounted) return;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final shouldRun = _shader != null &&
        _appResumed &&
        widget.isVisible &&
        !disableAnimations;
    if (shouldRun) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      if (_controller.isAnimating) _controller.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant AmbientSilkBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isVisible != widget.isVisible) {
      _syncTicker();
    }
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    _controller.dispose();
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shader = _shader;
    if (shader == null) {
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.bottomLeft,
            end: Alignment.topRight,
            colors: [
              widget.baseColor,
              Color.lerp(
                widget.baseColor,
                widget.accentColor,
                widget.isDark ? 0.14 : 0.08,
              )!,
            ],
          ),
        ),
        child: const SizedBox.expand(),
      );
    }

    return RepaintBoundary(
      child: CustomPaint(
        painter: _SilkPainter(
          shader: shader,
          animation: _controller,
          baseColor: widget.baseColor,
          accentColor: widget.accentColor,
          isDark: widget.isDark,
          energy: widget.energy,
          frozen: MediaQuery.disableAnimationsOf(context),
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _SilkPainter extends CustomPainter {
  _SilkPainter({
    required this.shader,
    required this.animation,
    required this.baseColor,
    required this.accentColor,
    required this.isDark,
    required this.energy,
    required this.frozen,
  }) : super(repaint: animation);

  final ui.FragmentShader shader;
  final Animation<double> animation;
  final Color baseColor;
  final Color accentColor;
  final bool isDark;
  final double energy;
  final bool frozen;

  @override
  void paint(Canvas canvas, Size size) {
    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, frozen ? 0.0 : animation.value * 60.0)
      ..setFloat(3, baseColor.r)
      ..setFloat(4, baseColor.g)
      ..setFloat(5, baseColor.b)
      ..setFloat(6, accentColor.r)
      ..setFloat(7, accentColor.g)
      ..setFloat(8, accentColor.b)
      ..setFloat(9, isDark ? 1.0 : 0.0)
      ..setFloat(10, energy.clamp(0.0, 1.0));

    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(covariant _SilkPainter old) =>
      old.baseColor != baseColor ||
      old.accentColor != accentColor ||
      old.isDark != isDark ||
      old.energy != energy ||
      old.frozen != frozen;
}
