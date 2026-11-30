import 'package:material_ui/material_ui.dart';

/// Palette cartografica: inchiostro e carta come una mappa stampata, il sentiero come evidenziatore.
abstract final class AppColors {
  static const ink = Color(0xFF12343B);
  static const inkSoft = Color(0xFF2A5059);
  static const paper = Color(0xFFEEF2EF);
  static const surface = Color(0xFFF8FAF8);
  static const contour = Color(0xFFB9CBC4);
  static const trail = Color(0xFFF2B134);
  static const water = Color(0xFF2F7F8A);
  static const error = Color(0xFFB3261E);
  // Testo da guardare con attenzione ma non sbagliato (es. un importo letto dallo scontrino da controllare).
  static const attention = Color(0xFF8C5E14);
  static const muted = Color(0xFF55696D);
}

abstract final class Breakpoints {
  static const medium = 600.0;
  static const expanded = 1024.0;
}

ThemeData buildAppTheme() {
  const fontFamily = 'Overpass';
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.ink,
    primary: AppColors.ink,
    onPrimary: Colors.white,
    secondary: AppColors.water,
    tertiary: AppColors.trail,
    error: AppColors.error,
    surface: AppColors.surface,
    onSurface: AppColors.ink,
  );

  // Scala tipografica modulare (rapporto ~1,25) su base 16.
  const textTheme = TextTheme(
    displaySmall: TextStyle(fontSize: 39, height: 1.1, fontWeight: FontWeight.w800, letterSpacing: -0.5),
    headlineMedium: TextStyle(fontSize: 31, height: 1.15, fontWeight: FontWeight.w800, letterSpacing: -0.3),
    headlineSmall: TextStyle(fontSize: 25, height: 1.2, fontWeight: FontWeight.w800),
    titleLarge: TextStyle(fontSize: 20, height: 1.3, fontWeight: FontWeight.w600),
    titleMedium: TextStyle(fontSize: 16, height: 1.4, fontWeight: FontWeight.w600),
    bodyLarge: TextStyle(fontSize: 16, height: 1.5),
    bodyMedium: TextStyle(fontSize: 14, height: 1.5),
    labelLarge: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: 0.2),
    labelMedium: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
  );

  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: fontFamily);
  return base.copyWith(
    scaffoldBackgroundColor: AppColors.paper,
    textTheme: base.textTheme.merge(textTheme).apply(bodyColor: AppColors.ink, displayColor: AppColors.ink),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: AppColors.contour)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: AppColors.contour)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: AppColors.ink, width: 2)),
      errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: AppColors.error)),
      focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: AppColors.error, width: 2)),
      labelStyle: const TextStyle(color: AppColors.muted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.ink,
        foregroundColor: Colors.white,
        minimumSize: const Size(64, 52),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        textStyle: const TextStyle(fontFamily: fontFamily, fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.ink,
        minimumSize: const Size(64, 48),
        side: const BorderSide(color: AppColors.contour),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        textStyle: const TextStyle(fontFamily: fontFamily, fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.water,
        textStyle: const TextStyle(fontFamily: fontFamily, fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: AppColors.ink,
      foregroundColor: Colors.white,
      elevation: 2,
      focusElevation: 2,
      hoverElevation: 4,
      highlightElevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: const Color(0xFFFBE3B0),
        selectedForegroundColor: AppColors.ink,
        foregroundColor: AppColors.ink,
        side: const BorderSide(color: AppColors.contour),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        textStyle: const TextStyle(fontFamily: fontFamily, fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    dividerTheme: const DividerThemeData(color: AppColors.contour, space: 1, thickness: 1),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      titleTextStyle: const TextStyle(fontFamily: fontFamily, fontSize: 25, fontWeight: FontWeight.w800, color: AppColors.ink),
    ),
    navigationRailTheme: const NavigationRailThemeData(
      backgroundColor: AppColors.surface,
      indicatorColor: Color(0xFFFBE3B0),
      selectedIconTheme: IconThemeData(color: AppColors.ink),
      unselectedIconTheme: IconThemeData(color: AppColors.muted),
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: AppColors.surface,
      indicatorColor: Color(0xFFFBE3B0),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.paper,
      foregroundColor: AppColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(fontFamily: fontFamily, fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.ink),
    ),
  );
}
