import 'package:material_ui/material_ui.dart';

/// Colori di un tema. Il chiaro è la palette cartografica: inchiostro e carta come una mappa stampata, il sentiero
/// come evidenziatore; lo scuro è la stessa mappa di notte (fondi verde-petrolio, mai nero puro, testi chiari con
/// contrasto almeno AA). I colori dei testi superano 4,5:1 su tutti i fondi della palette (theme_test.dart).
class AppPalette {
  const AppPalette({
    required this.ink,
    required this.inkSoft,
    required this.inkFill,
    required this.paper,
    required this.surface,
    required this.tint,
    required this.contour,
    required this.highlight,
    required this.water,
    required this.error,
    required this.attention,
    required this.success,
    required this.muted,
  });

  /// Testi e icone principali.
  final Color ink;
  final Color inkSoft;

  /// Fondo pieno con testo bianco sopra (pulsanti, numeri delle tappe, segnaposto): nel chiaro coincide con [ink].
  final Color inkFill;

  /// Sfondo delle pagine.
  final Color paper;

  /// Schede, dialoghi, campi.
  final Color surface;

  /// Fondo tenue di icone e riquadri secondari.
  final Color tint;
  final Color contour;

  /// Selezione e evidenziazione (segmenti, giornata scelta, indicatore della navigazione).
  final Color highlight;
  final Color water;
  final Color error;
  // Testo da guardare con attenzione ma non sbagliato (es. un importo letto dallo scontrino da controllare).
  final Color attention;

  /// Tutto a posto (es. un servizio che risponde nella pagina Stato del sistema): verde bosco della mappa.
  final Color success;
  final Color muted;

  static const light = AppPalette(
    ink: Color(0xFF12343B),
    inkSoft: Color(0xFF2A5059),
    inkFill: Color(0xFF12343B),
    paper: Color(0xFFEEF2EF),
    surface: Color(0xFFF8FAF8),
    tint: Color(0xFFDDE8E4),
    contour: Color(0xFFB9CBC4),
    highlight: Color(0xFFFBE3B0),
    water: Color(0xFF256D77),
    error: Color(0xFFB3261E),
    attention: Color(0xFF8A5C13),
    success: Color(0xFF2A7346),
    muted: Color(0xFF55696D),
  );

  static const dark = AppPalette(
    ink: Color(0xFFE4EDE9),
    inkSoft: Color(0xFFB9CCC7),
    inkFill: Color(0xFF2A5E67),
    paper: Color(0xFF0F1E21),
    surface: Color(0xFF172A2E),
    tint: Color(0xFF22383C),
    contour: Color(0xFF3A5257),
    highlight: Color(0xFF4A3A18),
    water: Color(0xFF6CC0CA),
    error: Color(0xFFF2948C),
    attention: Color(0xFFE2B45E),
    success: Color(0xFF7CCB9A),
    muted: Color(0xFF9DB1AF),
  );
}

/// Colori del tema attuale. Globali come i testi (`l10n`): servono anche fuori dai widget, e cambiando tema l'app
/// ricostruisce tutto l'albero (vedi TravelPlannerApp), quindi nessun colore resta indietro.
abstract final class AppColors {
  static AppPalette _palette = AppPalette.light;

  static void applyBrightness(Brightness brightness) =>
      _palette = brightness == Brightness.dark ? AppPalette.dark : AppPalette.light;

  static bool get isDark => identical(_palette, AppPalette.dark);

  static Color get ink => _palette.ink;
  static Color get inkSoft => _palette.inkSoft;
  static Color get inkFill => _palette.inkFill;
  static Color get paper => _palette.paper;
  static Color get surface => _palette.surface;
  static Color get tint => _palette.tint;
  static Color get contour => _palette.contour;
  static Color get highlight => _palette.highlight;
  static Color get water => _palette.water;
  static Color get error => _palette.error;
  static Color get attention => _palette.attention;
  static Color get success => _palette.success;
  static Color get muted => _palette.muted;

  /// Il sentiero è lo stesso nei due temi: sopra ci va sempre [onTrail].
  static const trail = Color(0xFFF2B134);
  static const onTrail = Color(0xFF12343B);

  /// Acqua come fondo pieno (avatar, segnaposto degli alloggi) con testo o icone bianche, uguale nei due temi.
  static const waterFill = Color(0xFF2F7F8A);

  /// Fondo pieno degli avvisi distruttivi (es. "Esci comunque"), con testo bianco in entrambi i temi.
  static const errorFill = Color(0xFFB3261E);

  /// Un colore pensato per il fondo chiaro (categorie, mezzi, colori scelti dall'utente), schiarito nel tema scuro
  /// perché resti leggibile sulle superfici scure.
  static Color adapt(Color color) => isDark ? Color.lerp(color, Colors.white, 0.35)! : color;
}

abstract final class Breakpoints {
  static const medium = 600.0;
  static const expanded = 1024.0;
}

ThemeData buildAppTheme([Brightness brightness = Brightness.light]) {
  const fontFamily = 'Overpass';
  final dark = brightness == Brightness.dark;
  final p = dark ? AppPalette.dark : AppPalette.light;
  final scheme = ColorScheme.fromSeed(
    seedColor: AppPalette.light.ink,
    brightness: brightness,
    // Nel tema scuro il colore principale dei controlli (interruttori, caselle) è l'acqua, chiara sul fondo scuro.
    primary: dark ? p.water : p.ink,
    onPrimary: dark ? p.paper : Colors.white,
    secondary: p.water,
    tertiary: AppColors.trail,
    error: p.error,
    surface: p.surface,
    onSurface: p.ink,
    // Anche i ruoli che Material ricaverebbe da solo dal colore di partenza (azzurri e grigi fuori palette): scelte
    // selezionate, schede, menu, fogli, icone e bordi.
    secondaryContainer: p.highlight,
    onSecondaryContainer: p.ink,
    onSurfaceVariant: p.muted,
    outline: p.muted,
    outlineVariant: p.contour,
    surfaceTint: Colors.transparent,
    surfaceContainerLowest: p.surface,
    surfaceContainerLow: p.surface,
    surfaceContainer: p.surface,
    surfaceContainerHigh: p.surface,
    surfaceContainerHighest: p.tint,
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
    scaffoldBackgroundColor: p.paper,
    popupMenuTheme: PopupMenuThemeData(iconColor: p.ink),
    textTheme: base.textTheme.merge(textTheme).apply(bodyColor: p.ink, displayColor: p.ink),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide(color: p.contour)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide(color: p.contour)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide(color: p.ink, width: 2)),
      errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide(color: p.error)),
      focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide(color: p.error, width: 2)),
      labelStyle: TextStyle(color: p.muted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: p.inkFill,
        foregroundColor: Colors.white,
        minimumSize: const Size(64, 48),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        textStyle: const TextStyle(fontFamily: fontFamily, fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.ink,
        minimumSize: const Size(64, 48),
        side: BorderSide(color: p.contour),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        textStyle: const TextStyle(fontFamily: fontFamily, fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: p.water,
        textStyle: const TextStyle(fontFamily: fontFamily, fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: p.inkFill,
      foregroundColor: Colors.white,
      elevation: 2,
      focusElevation: 2,
      hoverElevation: 4,
      highlightElevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: p.highlight,
        selectedForegroundColor: p.ink,
        foregroundColor: p.ink,
        side: BorderSide(color: p.contour),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        textStyle: const TextStyle(fontFamily: fontFamily, fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    // La scelta selezionata si riconosce anche dal bordo, non solo dal colore di fondo.
    chipTheme: ChipThemeData(
      side: WidgetStateBorderSide.resolveWith((states) => BorderSide(color: states.contains(WidgetState.selected) ? p.ink : p.contour)),
    ),
    cardTheme: CardThemeData(
      color: p.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(side: BorderSide(color: p.contour), borderRadius: BorderRadius.circular(8)),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(linearTrackColor: p.contour.withValues(alpha: 0.5)),
    dividerTheme: DividerThemeData(color: p.contour, space: 1, thickness: 1),
    dialogTheme: DialogThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      titleTextStyle: TextStyle(fontFamily: fontFamily, fontSize: 25, fontWeight: FontWeight.w800, color: p.ink),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: p.surface,
      indicatorColor: p.highlight,
      selectedIconTheme: IconThemeData(color: p.ink),
      unselectedIconTheme: IconThemeData(color: p.muted),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.surface,
      indicatorColor: p.highlight,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: p.paper,
      foregroundColor: p.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(fontFamily: fontFamily, fontSize: 20, fontWeight: FontWeight.w800, color: p.ink),
    ),
  );
}
