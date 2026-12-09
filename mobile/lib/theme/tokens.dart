// Hallmark · checked: 2026-12-03 · shape: app screen · scope: app · genre: atmospheric (inferred)
// theme: light, matching the web · palette: grey ground, white panels, charcoal ink, deep green signal
// signature: the cited answer, every sentence carries a numbered source chip that opens a sheet
// floor: tokens only, no tracked caps, no emoji icons, no invented figures, reduced-motion respected
//
// Every colour, font and duration in the app comes from this file. Widgets never hard-code them.
import 'dart:ui' show Color;

abstract final class Palette {
  // Ground: the web's light grey. Names are kept from the old night theme so widgets need no
  // changes: "night" is now the page ground and "nightRaised" a white raised surface.
  static const night = Color(0xFFEDEDED);
  static const nightRaised = Color(0xFFFFFFFF);
  static const nightClear = Color(0x00EDEDED); // the ground at zero alpha, for fades

  // Text: charcoal ink, every step at least 4.5:1 on the ground.
  static const fg = Color(0xFF1C1C1C);
  static const muted = Color(0xFF444444);
  static const faint = Color(0xFF5C5C5C);

  // The one accent, the web's deep green: primary action, current selection, citation chips.
  static const signal = Color(0xFF1D6B50);
  static const signalPressed = Color(0xFF16563F);
  static const onSignal = Color(0xFFFFFFFF);

  static const danger = Color(0xFFB3261E);
  static const onDanger = Color(0xFFFFFFFF);

  // Panels are flat: white on the grey ground with a hairline edge. No blur, no gradients.
  static const glassFill = Color(0xFFFFFFFF);
  static const glassFillStrong = Color(0x0F1C1C1C); // ink at 6%: tints, skeletons, idle buttons
  static const glassEdge = Color(0x241C1C1C); // ink at 14%
  static const shadow = Color(0x141C1C1C); // ink at 8%, one soft drop under floating chrome
  static const line = Color(0x1F1C1C1C);
  static const scrim = Color(0x661C1C1C);
  static const focus = Color(0x401D6B50);
}

abstract final class Faces {
  static const display = 'FunnelDisplay';
  static const body = 'FunnelSans';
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
}
