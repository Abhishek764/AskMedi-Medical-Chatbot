import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// The AskMedi mark (docs/brand/askmedi-mark.svg): a rounded tile, square at the bottom-left,
/// with a plus cut through it.
class Mark extends StatelessWidget {
  const Mark({super.key, this.size = 32, this.color = Palette.signal});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(painter: _MarkPainter(color)),
  );
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 256);
    const r = Radius.circular(64);
    // Tile: M28 228 V92 a64 64 0 0 1 64-64 h72 a64 64 0 0 1 64 64 v72 a64 64 0 0 1 -64 64 Z
    final tile = Path()
      ..moveTo(28, 228)
      ..lineTo(28, 92)
      ..arcToPoint(const Offset(92, 28), radius: r)
      ..lineTo(164, 28)
      ..arcToPoint(const Offset(228, 92), radius: r)
      ..lineTo(228, 164)
      ..arcToPoint(const Offset(164, 228), radius: r)
      ..close();
    // Plus: M106 68 v38 H68 v44 h38 v38 h44 v-38 h38 v-44 h-38 V68 Z
    final plus = Path()
      ..moveTo(106, 68)
      ..lineTo(106, 106)
      ..lineTo(68, 106)
      ..lineTo(68, 150)
      ..lineTo(106, 150)
      ..lineTo(106, 188)
      ..lineTo(150, 188)
      ..lineTo(150, 150)
      ..lineTo(188, 150)
      ..lineTo(188, 106)
      ..lineTo(150, 106)
      ..lineTo(150, 68)
      ..close();
    canvas.drawPath(
      Path.combine(PathOperation.difference, tile, plus),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.color != color;
}
