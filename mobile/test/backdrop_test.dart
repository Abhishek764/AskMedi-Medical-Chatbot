import 'package:askmedi/theme/tokens.dart';
import 'package:askmedi/ui/backdrop.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _backdrop() => const Directionality(
  textDirection: TextDirection.ltr,
  child: LiquidBackdrop(child: SizedBox()),
);

void main() {
  testWidgets('the ground is one flat colour', (tester) async {
    await tester.pumpWidget(_backdrop());
    final ground = tester.widget<ColoredBox>(find.byType(ColoredBox).first);
    expect(ground.color, Palette.night);
  });

  testWidgets('an idle ground never asks for another frame', (tester) async {
    await tester.pumpWidget(_backdrop());
    await tester.pump(const Duration(seconds: 5));
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
