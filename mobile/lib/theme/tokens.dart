// Hallmark · checked: 2026-12-03 · shape: app screen · scope: app · genre: atmospheric (inferred)
// theme: custom (by request: liquid glass) · palette: AskMedi's night inks, cobalt ground, neon-yellow signal
// signature: the cited answer, every sentence carries a numbered source chip that opens a glass sheet
// floor: tokens only, no tracked caps, no emoji icons, no invented figures, reduced-motion respected
//
// Every colour, font and duration in the app comes from this file. Widgets never hard-code them.
import 'dart:ui' show Color;

abstract final class Palette {
  // Ground: the web app's dark theme, a cobalt night.
  static const night = Color(0xFF070D2E);
  static const nightRaised = Color(0xFF0F1A4D);
  static const nightClear = Color(0x00070D2E); // night at zero alpha, for fades
  // Light pooled behind the glass so it has something to bend.
  static const glowCobalt = Color(0xFF1B3BD6);
  static const glowDeep = Color(0xFF0B1A6B);
  static const glowSignal = Color(0xFFF3F032);

  // Text, a warm cream that reads as paper under the yellow signal.
  static const fg = Color(0xFFF5F3C4);
  static const muted = Color(0xFFD9D58C);
  static const faint = Color(0xFFABA86E);

  // The one accent: primary action, current selection, citation chips.
  static const signal = Color(0xFFF3F032);
  static const signalPressed = Color(0xFFFDFB7A);
  static const onSignal = Color(0xFF070D2E);

  static const danger = Color(0xFFFF6B81);
  static const onDanger = Color(0xFF1A0508);

  // Glass recipe. Fills are cream at low alpha so panels tint toward the text colour, not grey.
  static const glassFill = Color(0x14F5F3C4); // 8%
  static const glassFillStrong = Color(0x24F5F3C4); // 14%
  static const glassEdge = Color(0x2EF5F3C4); // 18%
  static const glassSpecular = Color(0x59FFFFFF); // 35%
  static const glassShade = Color(0x40030514); // the darker lower lip of a glass drop
  static const line = Color(0x24F5F3C4);
  static const scrim = Color(0x99030514);
  static const focus = Color(0x66F3F032);
}

abstract final class Faces {
  static const display = 'PlusJakartaSans';
  static const body = 'Figtree';
}

/// Fixed app type scale, ratio about 1.15. Body never drops below 16.
abstract final class TypeScale {
  static const caption = 13.0;
  static const small = 14.0;
  static const body = 16.0;
  static const lead = 18.0;
  static const title = 21.0;
  static const display = 28.0;
}

abstract final class Radii {
  static const chip = 10.0;
  static const control = 16.0;
  static const panel = 24.0;
  static const pill = 999.0;
}

abstract final class Motion {
  static const micro = Duration(milliseconds: 120);
  static const short = Duration(milliseconds: 220);
  static const drift = Duration(seconds: 36);
}
