import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import '../ui/glass.dart';

/// A page that slides in from the left over the chat (history), fading the chat behind it.
/// With reduced motion it simply appears.
Route<T> slideFromLeft<T>(Widget page) => _slide<T>(page, const Offset(-1, 0));

/// A page that slides in from the right (settings, detail screens). It covers the screen, so
/// once it has arrived the pages beneath stop painting and drifting.
Route<T> slideFromRight<T>(Widget page) => _slide<T>(page, const Offset(1, 0), opaque: true);

Route<T> _slide<T>(Widget page, Offset from, {bool opaque = false}) {
  return PageRouteBuilder<T>(
    opaque: opaque,
    barrierColor: Palette.scrim,
    transitionDuration: const Duration(milliseconds: 320),
    reverseTransitionDuration: const Duration(milliseconds: 240),
    pageBuilder: (context, _, _) => page,
    transitionsBuilder: (context, animation, _, child) {
      if (calm(context)) return child;
      final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
      return SlideTransition(
        position: Tween(begin: from * 0.25, end: Offset.zero).animate(curved),
        child: FadeTransition(opacity: curved, child: child),
      );
    },
  );
}
