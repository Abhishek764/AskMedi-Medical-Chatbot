import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'glass.dart';

/// How often the drift moves: about 12 times a second. The pools are huge soft gradients
/// moving a few pixels a second, so each step is invisible, and the glass above re-blurs
/// 12 times a second instead of on every vsync (60 to 120 times).
const driftFrame = Duration(milliseconds: 80);

/// Where the drift rests when the OS asks for reduced motion.
const _calmPhase = 0.18;

/// The cobalt night behind every screen: three pools of light drifting slowly, so the glass
/// above always has colour to bend. Holds still when the OS asks for reduced motion, while
/// the page is covered by another, and while the app is in the background.
class LiquidBackdrop extends StatefulWidget {
  const LiquidBackdrop({super.key, required this.child});
  final Widget child;

  @override
  State<LiquidBackdrop> createState() => _LiquidBackdropState();
}

class _LiquidBackdropState extends State<LiquidBackdrop> with WidgetsBindingObserver {
  final _phase = ValueNotifier<double>(0);
  Timer? _timer;
  bool _calm = false;
  bool _tickers = true;

  /// Where the drift is in its loop, 0 to 1.
  @visibleForTesting
  double get phase => _phase.value;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _calm = calm(context);
    _tickers = TickerMode.valuesOf(context).enabled;
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _sync();

  void _sync() {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    final foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    if (_calm) {
      _stop();
      _phase.value = _calmPhase;
    } else if (_tickers && foreground) {
      _timer ??= Timer.periodic(driftFrame, (_) => _tick());
    } else {
      _stop();
    }
  }

  // Counting steps rather than reading a clock: a missed tick while the device is busy
  // only slows the drift a little, and a pause resumes exactly where it stopped.
  void _tick() {
    _phase.value = (_phase.value + driftFrame.inMicroseconds / Motion.drift.inMicroseconds) % 1;
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(child: CustomPaint(painter: _PoolsPainter(_phase))),
        widget.child,
      ],
    );
  }
}

class _PoolsPainter extends CustomPainter {
  _PoolsPainter(this.t) : super(repaint: t);
  final ValueListenable<double> t;

  void _pool(Canvas canvas, Offset c, double r, Color color, double alpha) {
    final rect = Rect.fromCircle(center: c, radius: r);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(
          colors: [color.withValues(alpha: alpha), color.withValues(alpha: 0)],
        ).createShader(rect),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Palette.night);
    final a = t.value * 2 * math.pi;
    final w = size.width;
    final h = size.height;
    final r = math.max(w, h);

    _pool(canvas, Offset(w * (0.15 + 0.12 * math.sin(a)), h * (0.12 + 0.06 * math.cos(a))),
        r * 0.62, Palette.glowCobalt, 0.55);
    _pool(canvas, Offset(w * (0.95 - 0.10 * math.cos(a)), h * (0.48 + 0.10 * math.sin(a))),
        r * 0.55, Palette.glowDeep, 0.9);
    _pool(canvas, Offset(w * (0.78 + 0.12 * math.cos(a + 1.3)), h * (0.70 - 0.06 * math.sin(a))),
        r * 0.30, Palette.glowSignal, 0.05);
  }

  @override
  bool shouldRepaint(_PoolsPainter old) => false;
}
