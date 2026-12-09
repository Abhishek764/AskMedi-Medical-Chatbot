import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Material theme built only from tokens, so stock widgets (dialogs, snack bars, text fields)
/// already look like AskMedi.
ThemeData buildTheme() {
  const scheme = ColorScheme.light(
    primary: Palette.signal,
    onPrimary: Palette.onSignal,
    secondary: Palette.signal,
    onSecondary: Palette.onSignal,
    surface: Palette.nightRaised,
    onSurface: Palette.fg,
    error: Palette.danger,
    onError: Palette.onDanger,
  );

  const body = TextStyle(fontFamily: Faces.body, color: Palette.fg, height: 1.5);

  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: Palette.night,
    fontFamily: Faces.body,
    focusColor: Palette.focus,
    splashFactory: InkRipple.splashFactory, // the sparkle splash runs a shader; the ripple is cheap
    textTheme: TextTheme(
      headlineMedium: body.copyWith(
        fontFamily: Faces.display,
        fontSize: TypeScale.display,
        fontWeight: FontWeight.w500,
        height: 1.15,
      ),
      titleLarge: body.copyWith(
        fontFamily: Faces.display,
        fontSize: TypeScale.title,
        fontWeight: FontWeight.w600,
        height: 1.25,
      ),
      titleMedium: body.copyWith(fontSize: TypeScale.lead, fontWeight: FontWeight.w600),
      bodyLarge: body.copyWith(fontSize: TypeScale.body),
      bodyMedium: body.copyWith(fontSize: TypeScale.body),
      bodySmall: body.copyWith(fontSize: TypeScale.small, color: Palette.muted),
      labelLarge: body.copyWith(fontSize: TypeScale.body, fontWeight: FontWeight.w600),
      labelMedium: body.copyWith(fontSize: TypeScale.small, fontWeight: FontWeight.w500),
      labelSmall: body.copyWith(fontSize: TypeScale.caption, color: Palette.faint),
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: Palette.signal,
      selectionColor: Palette.focus,
      selectionHandleColor: Palette.signal,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Palette.glassFill,
      hintStyle: body.copyWith(color: Palette.faint),
      labelStyle: body.copyWith(color: Palette.muted),
      floatingLabelStyle: body.copyWith(color: Palette.signal),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.control),
        borderSide: const BorderSide(color: Palette.glassEdge),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.control),
        borderSide: const BorderSide(color: Palette.glassEdge),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.control),
        borderSide: const BorderSide(color: Palette.signal, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.control),
        borderSide: const BorderSide(color: Palette.danger),
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      side: const BorderSide(color: Palette.muted, width: 1.5),
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Palette.signal : Colors.transparent,
      ),
      checkColor: const WidgetStatePropertyAll(Palette.onSignal),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: Palette.nightRaised,
      contentTextStyle: body,
      actionTextColor: Palette.signal,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.control),
        side: const BorderSide(color: Palette.glassEdge),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Palette.nightRaised,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.panel),
        side: const BorderSide(color: Palette.glassEdge),
      ),
      titleTextStyle: body.copyWith(
        fontFamily: Faces.display,
        fontSize: TypeScale.title,
        fontWeight: FontWeight.w700,
      ),
      contentTextStyle: body.copyWith(color: Palette.muted),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: Palette.signal,
        minimumSize: const Size(44, 44),
        textStyle: body.copyWith(fontWeight: FontWeight.w600),
      ),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: Palette.signal),
    dividerTheme: const DividerThemeData(color: Palette.line, thickness: 1),
  );
}
