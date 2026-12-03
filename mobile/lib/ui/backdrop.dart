import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'glass.dart';

/// The cobalt night behind every screen: three pools of light drifting slowly, so the glass
/// above always has colour to bend. Holds still when the OS asks for reduced motion.
class LiquidBackdrop extends StatefulWidget {
  const LiquidBackdrop({super.key, required this.child});
  final Widget child;

  @override
  State<LiquidBackdrop> createState() => _LiquidBackdropState();
}

class _LiquidBackdropState extends State<LiquidBackdrop> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Motion.drift);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (calm(context)) {
      _c.stop();
      _c.value = 0.18;
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(child: CustomPaint(painter: _PoolsPainter(_c))),
        widget.child,
      ],
    );
  }
}

class _PoolsPainter extends CustomPainter {
  _PoolsPainter(this.t) : super(repaint: t);
  final Animation<double> t;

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
