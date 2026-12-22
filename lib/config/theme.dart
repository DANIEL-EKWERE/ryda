import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Ryda's design system.
///
/// Built for a specific user in a specific place: someone on a motorcycle,
/// outdoors, in Nigerian sunlight, glancing at a phone for a second at a
/// time, often one-handed. Every choice below follows from that.
///
///   * High contrast over subtlety. Pale grey on white looks elegant indoors
///     and disappears completely at midday.
///   * Big type and big targets. Nothing interactive is under 50px tall.
///   * One accent colour, used sparingly, so that when something IS orange
///     it means "this is the thing to press".
///   * Depth from soft shadow rather than borders -- lighter, more modern,
///     and it survives being scaled up for large-text accessibility.
///
/// No webfont is bundled or downloaded: a field app should not need the
/// network to render text correctly, so this leans on the platform font with
/// disciplined weight and tracking instead.
class RydaTheme {
  RydaTheme._();

  // ── Palette ───────────────────────────────────────────────────────────
  // Taken straight from the app icon so the launcher, the splash and every
  // screen are one colour story. Sampled from the artwork rather than eyed:
  // the orange is the wordmark ink, the cream is its background.
  //
  // No gradients anywhere. A flat fill is what the icon does, and a two-stop
  // ramp under a flat mark reads as two different brands.
  static const Color brand = Color(0xFFE93C00);   // icon wordmark
  static const Color cream = Color(0xFFFCF8DD);   // icon background

  // Warm neutrals. Cool slate greys (the old #64748B / #E8ECF2) look grubby
  // against cream -- the blue in them fights the yellow. These are measured,
  // not guessed: muted clears 5.5:1 on cream, so body text passes WCAG AA.
  static const Color ink = Color(0xFF17120A);
  static const Color muted = Color(0xFF6B6354);
  static const Color line = Color(0xFFEDE6C4);
  static const Color canvas = cream;

  static const Color success = Color(0xFF0E8F5A);
  static const Color info = Color(0xFF2563EB);
  static const Color danger = Color(0xFFCC2F28);
  static const Color warning = Color(0xFFB45309);

  // Dark surfaces, for night shifts. Warm-dark rather than navy, so night
  // mode still belongs to the same family as the icon.
  static const Color darkCanvas = Color(0xFF14100A);
  static const Color darkSurface = Color(0xFF221C12);
  static const Color darkLine = Color(0xFF3A3122);

  /// One elevation, applied consistently. Five different shadows read as
  /// noise; one reads as deliberate.
  static List<BoxShadow> shadow({bool strong = false}) => [
        BoxShadow(
          color: const Color(0xFF0B1220).withValues(alpha: strong ? .10 : .05),
          blurRadius: strong ? 28 : 16,
          offset: Offset(0, strong ? 10 : 6),
        ),
      ];

  static const double radius = 18;
  static const double radiusSmall = 12;

  // ── Type scale ────────────────────────────────────────────────────────
  // Negative tracking on the large sizes is what makes a system font look
  // designed rather than default.
  static const TextStyle display = TextStyle(
      fontSize: 30,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.8,
      height: 1.15);
  static const TextStyle title = TextStyle(
      fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.4);
  static const TextStyle heading = TextStyle(
      fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: -0.2);
  static const TextStyle body = TextStyle(
      fontSize: 14, fontWeight: FontWeight.w500, height: 1.45);
  static const TextStyle label = TextStyle(
      fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.7);
  static const TextStyle caption = TextStyle(
      fontSize: 12, fontWeight: FontWeight.w500, height: 1.4);

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final surface = isDark ? darkSurface : Colors.white;
    final background = isDark ? darkCanvas : canvas;
    final foreground = isDark ? const Color(0xFFF1F5F9) : ink;
    final border = isDark ? darkLine : line;

    final base = ThemeData(useMaterial3: true, brightness: brightness);
    return base.copyWith(
      scaffoldBackgroundColor: background,
      colorScheme: base.colorScheme.copyWith(
        primary: brand,
        secondary: brand,
        surface: surface,
        error: danger,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: foreground,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle:
            isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        titleTextStyle: title.copyWith(color: foreground),
      ),
      textTheme: base.textTheme.apply(
        bodyColor: foreground,
        displayColor: foreground,
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: brand,
          foregroundColor: Colors.white,
          disabledBackgroundColor: isDark ? darkLine : const Color(0xFFE2E8F0),
          disabledForegroundColor: muted,
          minimumSize: const Size.fromHeight(56),
          elevation: 0,
          textStyle: const TextStyle(
              fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: -0.2),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radiusSmall + 2)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: foreground,
          minimumSize: const Size.fromHeight(50),
          side: BorderSide(color: border),
          textStyle:
              const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radiusSmall)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        // White, not `canvas`. The canvas IS cream now, so filling a field
        // with it would make the field invisible on any cream background --
        // which is most of the app. White reads as an inset well against
        // cream and keeps the border doing the work.
        fillColor: isDark ? darkCanvas : Colors.white,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSmall),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSmall),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSmall),
          borderSide: const BorderSide(color: brand, width: 1.6),
        ),
        labelStyle: const TextStyle(color: muted, fontWeight: FontWeight.w500),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? darkSurface : ink,
        contentTextStyle:
            const TextStyle(color: Colors.white, fontSize: 14, height: 1.35),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      dialogTheme: DialogThemeData(
        // Cream, not white. Input fields are filled white app-wide so they
        // read as inset wells; on a white dialog that makes them invisible,
        // and one of these dialogs is where the rider types the 4-digit
        // delivery code. Cream keeps field-on-surface contrast everywhere.
        backgroundColor: isDark ? darkSurface : cream,
        elevation: 0,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
      ),
    );
  }
}

/// Context shortcuts, so screens read as design intent rather than lookups.
extension RydaColours on BuildContext {
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
  Color get surface => isDark ? RydaTheme.darkSurface : Colors.white;
  Color get hairline => isDark ? RydaTheme.darkLine : RydaTheme.line;
  Color get foreground => isDark ? const Color(0xFFF1F5F9) : RydaTheme.ink;
  Color get subtle => isDark ? const Color(0xFF8CA0BA) : RydaTheme.muted;
}
