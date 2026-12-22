import 'package:material_ui/material_ui.dart';

/// Colores de la decoración del monoplaza, para que coche e interfaz combinen.
abstract final class Palette {
  static const ink = Color(0xFF15121F);
  static const panel = Color(0xFF211D30);
  static const line = Color(0xFF39334F);
  static const ivory = Color(0xFFF0EADD);
  static const muted = Color(0xFFB3ABC4);
  static const violet = Color(0xFF7657E8);
  static const lime = Color(0xFFC9E84B);
  static const danger = Color(0xFFFF9B8A);
}

const tabular = [FontFeature.tabularFigures()];

ThemeData buildTheme() {
  const scheme = ColorScheme.dark(
    primary: Palette.lime,
    onPrimary: Palette.ink,
    secondary: Palette.violet,
    onSecondary: Palette.ivory,
    surface: Palette.ink,
    onSurface: Palette.ivory,
    onSurfaceVariant: Palette.muted,
    outline: Palette.line,
    error: Palette.danger,
    onError: Palette.ink,
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: Palette.ink,
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: Palette.panel,
      labelStyle: const TextStyle(color: Palette.muted),
      border: UnderlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide.none,
      ),
    ),
    chipTheme: const ChipThemeData(side: BorderSide(color: Palette.line)),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: Palette.panel,
      indicatorColor: Palette.violet,
    ),
  );
}
