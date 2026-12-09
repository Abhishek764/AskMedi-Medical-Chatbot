import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// The flat grey ground behind every screen. It paints once and never again: no timer, no
/// ticker and no gradient, so an idle screen costs no CPU or GPU on any phone.
class LiquidBackdrop extends StatelessWidget {
  const LiquidBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ColoredBox(color: Palette.night, child: child);
}
