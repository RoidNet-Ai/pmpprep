import 'package:material_ui/material_ui.dart';

/// Semantic colors. The raw brand constants are brightness-agnostic;
/// anything drawn as text or an icon MUST go through [AppColors.correct],
/// [AppColors.wrong] or [AppColors.warning], which return a shade that
/// meets WCAG AA (>= 4.5:1) against the current theme's surfaces.
class AppColors {
  static const Color seed = Color(0xFF3730A3); // indigo 800

  // Project-board identity: corporate indigo/violet with an amber
  // critical path. Every domain owns one accent, like a work package
  // colour on a kanban board.
  static const Color indigo = Color(0xFF3730A3);
  static const Color indigoDeep = Color(0xFF1E1B4B);
  static const Color violet = Color(0xFF7C3AED);
  static const Color amber = Color(0xFFF59E0B);
  static const Color amberDeep = Color(0xFFB45309);
  static const List<Color> domainAccents = [
    Color(0xFF4F46E5), // people: indigo
    Color(0xFF7C3AED), // process: violet
    Color(0xFFB45309), // business: amber deep
    Color(0xFF0F766E), // agile: teal
  ];
  static Color accentFor(String categoryId) => switch (categoryId) {
    'people' => domainAccents[0],
    'process' => domainAccents[1],
    'business' => domainAccents[2],
    'agile' => domainAccents[3],
    _ => indigo,
  };

  // Light-theme shades: AA on surface (#F7F9FE) and cards.
  static const Color _correctLight = Color(0xFF1B7340); // 5.6:1 / 5.0:1
  static const Color _wrongLight = Color(0xFFB3261E); //   6.2:1 / 5.6:1
  static const Color _warningLight = Color(0xFF7A4E00); // 6.8:1 / 6.1:1

  // Dark-theme shades: AA on dark surface and cards.
  static const Color _correctDark = Color(0xFF7BD89B); // 10.7:1
  static const Color _wrongDark = Color(0xFFF2B8B5); //   10.8:1
  static const Color _warningDark = Color(0xFFF2C66D); // 11.5:1

  static bool _isLight(BuildContext context) =>
      Theme.of(context).brightness == Brightness.light;

  static Color correct(BuildContext context) =>
      _isLight(context) ? _correctLight : _correctDark;
  static Color wrong(BuildContext context) =>
      _isLight(context) ? _wrongLight : _wrongDark;
  static Color warning(BuildContext context) =>
      _isLight(context) ? _warningLight : _warningDark;

  /// Translucent fill behind a correct/wrong choice tile. Alpha only,
  /// drawn under regular onSurface text, so it carries no contrast duty.
  static Color correctFill(BuildContext context) =>
      correct(context).withValues(alpha: 0.12);
  static Color wrongFill(BuildContext context) =>
      wrong(context).withValues(alpha: 0.12);
}

class AppTheme {
  static ThemeData build(Brightness brightness) {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: AppColors.seed,
          brightness: brightness,
        ).copyWith(
          primary: brightness == Brightness.light
              ? AppColors.indigo
              : const Color(0xFFA5B4FC),
          secondary: brightness == Brightness.light
              ? AppColors.violet
              : const Color(0xFFC4B5FD),
          tertiary: AppColors.amber,
        );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      // Name the family the app already draws with. With no fontFamily at all,
      // the widget tree has no family to resolve, and the Flutter test binding
      // falls back to Ahem: every glyph a solid block, so the store captures
      // were composed with bars where the labels should be. Roboto is Android's
      // own default and iOS falls back to the system face, so the device is
      // unchanged; what changes is that the tree names a family the capture
      // harness can load.
      fontFamily: 'Roboto',
      // Task-card shape: medium corners and a visible outline, like a
      // card pinned on a board — not the soft 16px generic tile.
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          // The family is named, not left to the platform. On a device an
          // unnamed style inherits Roboto and looks right; in a widget test it
          // inherits the binding's Ahem, which draws every glyph as a solid
          // block - so a captured frame of this button is two white bars and
          // nothing in the pipeline notices.
          textStyle: const TextStyle(
            fontFamily: 'Roboto',
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Roboto',
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      appBarTheme: const AppBarTheme(centerTitle: false),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 60,
        indicatorColor: AppColors.amber.withValues(alpha: 0.28),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 13,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w800
                : FontWeight.w600,
          ),
        ),
      ),
    );
  }

  /// Locale pass: Arabic gets a touch more line height for readability.
  static ThemeData forLocale(ThemeData base, Locale locale) {
    if (locale.languageCode != 'ar') return base;
    return base.copyWith(textTheme: base.textTheme.apply(heightFactor: 1.15));
  }
}
