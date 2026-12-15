import 'package:flutter/material.dart';

/// Two kinds of screen. Screens that hold data (finance, fitness)
/// are night screens: black, with at most one cobalt surface:
/// [NightColors], [AppTheme.night]. Login is plain black: [AppTheme.login].
/// Neither follows the system light/dark setting.
///
/// [AppColors] holds what both share: ink, the signals and cobalt.
abstract final class AppColors {
  /// Finance's cobalt: the card or field on its night screens.
  static const cobalt = Color(0xFF00216A);

  /// Outlines on interactive fields (≥3:1 on the night card), the text
  /// cursor and selection.
  static const outline = Color(0xFF7FA2E0);

  /// Paper white: the one white, for text, icons and the primary action.
  static const ink = Color(0xFFF6F2E8);
  static const inkSoft = Color(0xFFC2C2C2);

  /// Hints and disabled text only.
  static const inkMuted = Color(0xFF9C9C9C);

  /// Seal red: over-limit and errors.
  static const seal = Color(0xFFFF97A0);

  /// Income and positive change.
  static const teal = Color(0xFF7FD6C9);

  /// A spending bar at half its budget.
  static const caution = Color(0xFFF2C94C);
}

/// Night screens: data on black, with at most one cobalt surface.
abstract final class NightColors {
  static const ground = Color(0xFF111111);

  /// Cards and tiles that sit on the ground.
  static const card = Color(0xFF1C1C1C);

  /// Ruled lines, tracks, and the lifted "All transactions" card.
  static const rule = Color(0xFF2C2C2C);

  static const pressed = Color(0xFF080808);

  /// The month's plain-language summary under the big number.
  static const note = Color(0xFFD5DDF2);

  /// The two lights that drift slowly across cobalt.
  static const lightBright = Color(0xFF1A5BD6);
  static const lightDeep = Color(0xFF00429E);

  /// Category tiles, in order. Ink icons stay ≥3:1 on each.
  static const azure = Color(0xFF3E7BF0);
  static const periwinkle = Color(0xFF5679C2);
  static const steel = Color(0xFF2A6AA8);
  static const iris = Color(0xFF5B5FC7);
  static const slate = Color(0xFF53709A);
  static const tiles = [azure, periwinkle, steel, iris, slate];

  /// Income tiles: the darker teal keeps an ink icon readable.
  static const incomeTile = Color(0xFF1B6F63);

  /// Home's spend line, over a dotted fill in [lightBright].
  static const line = azure;
}

/// The budget donut: one colour per group money goes out to, set apart in
/// hue and lightness so neighbouring slices stay distinct on the ground.
/// A group's categories are shades of its colour.
abstract final class ChartColors {
  static const savings = Color(0xFF1F8FB5);
  static const bills = Color(0xFFD9622B);
  static const expenses = NightColors.azure;
  static const debt = Color(0xFFD55181);

  /// Income that has no job yet.
  static const unassigned = NightColors.rule;

  /// The empty ring behind the slices.
  static const track = NightColors.card;
}

/// Fitness's signal colour: the red of a workout being recorded (the Record
/// dot and "Recording"). Never an error; errors stay seal red.
abstract final class FitnessColors {
  static const record = Color(0xFFD0453A);

  /// Identity colours given out per workout name, in slot order (also the
  /// stacking order in charts). No red (recording) and no
  /// blue (Finance) and no teal (good news); each holds `NightColors.ground`
  /// text at 4.5:1 or better.
  static const workout = <Color>[
    Color(0xFF8A6CE8), // violet
    Color(0xFFC68C1C), // amber
    Color(0xFF2E9A6A), // green
    Color(0xFFD0682C), // orange
    Color(0xFFC65292), // magenta
    Color(0xFF7E9C2E), // olive
    Color(0xFFE3C94A), // gold
    Color(0xFF9FD04A), // lime
    Color(0xFFC07AD8), // orchid
    Color(0xFFC2A67C), // sand
  ];

  /// [workout] mixed toward `NightColors.card`, each still 3:1 against it:
  /// the muscles a workout only helps with.
  static const workoutTint = <Color>[
    Color(0xFF6F59B6), // violet
    Color(0xFF85621C), // amber
    Color(0xFF297553), // green
    Color(0xFF9F5428), // orange
    Color(0xFFA4477A), // magenta
    Color(0xFF5C6F28), // olive
    Color(0xFF746830), // gold
    Color(0xFF597031), // lime
    Color(0xFF845793), // orchid
    Color(0xFF75664F), // sand
  ];
}

abstract final class AppFonts {
  /// Playfair Display: headings, screen titles, the wordmark.
  static const serif = 'PlayfairDisplay';

  /// Geist: everything else, and every number.
  static const sans = 'Geist';

  /// Geist's digits are proportional by default; amounts need them equal
  /// width so columns of numbers line up.
  static const tabular = [FontFeature.tabularFigures()];

  /// `display-entry`: the amount being typed on New entry, bigger than a
  /// total because it's the only thing on that screen. Applied over
  /// `displayLarge`, so it still follows the system font size.
  static const entrySize = 76.0;
  static const entryTracking = -2.0;
}

/// The colour roles one theme is built from.
class _Palette {
  const _Palette({
    required this.brightness,
    required this.ground,
    required this.band,
    required this.bandInk,
    required this.page,
    required this.rule,
    required this.outline,
    required this.ink,
    required this.inkSoft,
    required this.inkMuted,
    required this.action,
    required this.onAction,
    required this.accent,
    required this.seal,
    required this.teal,
    required this.fieldLine,
    required this.fieldFocus,
  });

  final Brightness brightness;
  final Color ground, band, bandInk, page, rule, outline;
  final Color ink, inkSoft, inkMuted, action, onAction, accent, seal, teal;

  /// A text field's underline at rest and while focused.
  final Color fieldLine, fieldFocus;
}

abstract final class AppTheme {
  /// Screens that hold data: finance, later gym and runs. Also the app's
  /// default, so anything outside a route reads as night too.
  static ThemeData night() => _build(_night());

  /// Night, with fitness's red in every role finance gives its blue:
  /// outlines, the focused field, cursor and selection.
  static ThemeData fitness() => _build(_night(module: FitnessColors.record));

  /// [module] is the module's own colour; everything else is shared.
  static _Palette _night({Color module = AppColors.outline}) => _Palette(
    brightness: Brightness.dark,
    ground: NightColors.ground,
    band: NightColors.ground,
    bandInk: AppColors.ink,
    page: NightColors.card,
    rule: NightColors.rule,
    outline: module,
    ink: AppColors.ink,
    inkSoft: AppColors.inkSoft,
    inkMuted: AppColors.inkMuted,
    // Dark actions vanish on near-black, so the one action is light.
    action: AppColors.ink,
    onAction: NightColors.ground,
    accent: module,
    seal: AppColors.seal,
    teal: AppColors.teal,
    // White at rest, coloured while typing: says which field is live.
    fieldLine: AppColors.ink,
    fieldFocus: module,
  );

  /// Night with no module colour: the focused field, cursor and selection
  /// are paper white.
  static ThemeData login() => _build(_night(module: AppColors.ink));

  static ThemeData _build(_Palette c) {
    final scheme = ColorScheme(
      brightness: c.brightness,
      // Ink, not the action colour: components without their own theme fall
      // back to primary, and the action colour is reserved for one action.
      primary: c.ink,
      onPrimary: c.ground,
      primaryContainer: c.page,
      onPrimaryContainer: c.ink,
      secondary: c.inkSoft,
      onSecondary: c.ground,
      tertiary: c.teal,
      onTertiary: c.ground,
      error: c.seal,
      onError: c.page,
      surface: c.ground,
      onSurface: c.ink,
      onSurfaceVariant: c.inkSoft,
      surfaceContainerLowest: c.ground,
      surfaceContainerLow: c.page,
      surfaceContainer: c.page,
      surfaceContainerHigh: c.page,
      surfaceContainerHighest: c.page,
      outline: c.outline,
      outlineVariant: c.rule,
      inverseSurface: c.ink,
      onInverseSurface: c.ground,
      inversePrimary: c.ground,
    );

    final base = ThemeData(
      colorScheme: scheme,
      brightness: c.brightness,
      fontFamily: AppFonts.sans,
    );
    final radius = BorderRadius.circular(14);
    final text = _textTheme(base.textTheme, c);

    return base.copyWith(
      scaffoldBackgroundColor: c.ground,
      textTheme: text,
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: c.accent,
        selectionColor: c.accent.withValues(alpha: 0.3),
        selectionHandleColor: c.accent,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: c.band,
        foregroundColor: c.bandInk,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleTextStyle: text.headlineSmall?.copyWith(color: c.bandInk),
        iconTheme: IconThemeData(color: c.bandInk),
        actionsIconTheme: IconThemeData(color: c.bandInk),
      ),
      dividerTheme: DividerThemeData(color: c.rule, space: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.page,
        labelStyle: text.bodyLarge?.copyWith(color: c.inkSoft),
        floatingLabelStyle: text.bodyMedium?.copyWith(color: c.ink),
        hintStyle: text.bodyLarge?.copyWith(color: c.inkMuted),
        suffixIconColor: c.inkSoft,
        errorStyle: text.bodySmall?.copyWith(color: c.seal),
        // Large system text must never cut a validation message short.
        errorMaxLines: 3,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 18,
        ),
        // Filled, rounded at the top, closed by a single underline.
        border: _rule(c.fieldLine),
        enabledBorder: _rule(c.fieldLine),
        disabledBorder: _rule(c.rule),
        focusedBorder: _rule(c.fieldFocus, 2),
        errorBorder: _rule(c.seal),
        focusedErrorBorder: _rule(c.seal, 2),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: c.inkSoft,
        textColor: c.ink,
        titleTextStyle: text.bodyLarge,
        subtitleTextStyle: text.bodySmall,
        leadingAndTrailingTextStyle: text.titleMedium,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        minVerticalPadding: 12,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: c.action,
          foregroundColor: c.onAction,
          disabledBackgroundColor: c.rule,
          disabledForegroundColor: c.inkMuted,
          minimumSize: const Size.fromHeight(56),
          shape: RoundedRectangleBorder(borderRadius: radius),
          textStyle: text.titleMedium,
        ),
      ),
      // The action colour (paper white) is
      // reserved for the one primary action: filled button or FAB.
      // Everything else draws in ink, teal or the page colour.
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: c.action,
        foregroundColor: c.onAction,
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: c.ink,
          textStyle: text.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.ink,
          side: BorderSide(color: c.outline),
          minimumSize: const Size.fromHeight(56),
          shape: RoundedRectangleBorder(borderRadius: radius),
          textStyle: text.titleMedium,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: c.inkSoft),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.ground : c.inkSoft,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.teal : c.page,
        ),
        trackOutlineColor: WidgetStatePropertyAll(c.outline),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.teal : Colors.transparent,
        ),
        checkColor: WidgetStatePropertyAll(c.ground),
        side: BorderSide(color: c.outline, width: 2),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.teal : c.outline,
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: c.teal,
        inactiveTrackColor: c.page,
        thumbColor: c.teal,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: c.ink,
        linearTrackColor: c.page,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: c.ink,
        unselectedLabelColor: c.inkSoft,
        indicatorColor: c.ink,
        dividerColor: c.rule,
        labelStyle: text.titleSmall,
        unselectedLabelStyle: text.titleSmall,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: c.band,
        indicatorColor: c.page,
        surfaceTintColor: Colors.transparent,
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(
            color: s.contains(WidgetState.selected) ? c.ink : c.inkSoft,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? text.labelMedium?.copyWith(
                  color: c.ink,
                  fontWeight: FontWeight.w700,
                )
              : text.labelMedium,
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: c.page,
        headerBackgroundColor: c.band,
        headerForegroundColor: c.ink,
        surfaceTintColor: Colors.transparent,
        dayForegroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.ground : c.ink,
        ),
        dayBackgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.ink : null,
        ),
        // Today is ringed in ink, not teal: teal only means income or a
        // positive change. Selected wins, so today-and-picked is a solid
        // ink circle like any other picked day.
        todayForegroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.ground : c.ink,
        ),
        todayBackgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.ink : null,
        ),
        todayBorder: BorderSide(color: c.ink),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: c.ink,
        contentTextStyle: text.bodyMedium?.copyWith(color: c.ground),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  static UnderlineInputBorder _rule(Color color, [double width = 1]) =>
      UnderlineInputBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
        borderSide: BorderSide(color: color, width: width),
      );

  /// Serif for headings, sans for reading and data. Sizes stay on the
  /// Material scale so text follows the system font-size setting.
  static TextTheme _textTheme(TextTheme base, _Palette c) {
    TextStyle? serif(TextStyle? s, FontWeight w, [double tracking = 0]) =>
        s?.copyWith(
          fontFamily: AppFonts.serif,
          fontWeight: w,
          letterSpacing: tracking,
          color: c.ink,
        );
    // Geist is drawn tight; Material's default tracking would loosen it
    // into the generic Android look, so every role sets its own.
    TextStyle? sans(
      TextStyle? s,
      FontWeight w,
      double tracking, {
      Color? color,
    }) => s?.copyWith(
      fontFamily: AppFonts.sans,
      fontWeight: w,
      letterSpacing: tracking,
      fontFeatures: AppFonts.tabular,
      color: color ?? c.ink,
    );

    return base.copyWith(
      // Totals.
      displayLarge: sans(
        base.displayLarge,
        FontWeight.w700,
        -2.5,
      )?.copyWith(height: 1.05),
      // The "viOS" wordmark only; set large like a cover title.
      displayMedium: serif(
        base.displayMedium,
        FontWeight.w800,
        -2,
      )?.copyWith(fontSize: 88, height: 0.95),
      displaySmall: sans(base.displaySmall, FontWeight.w700, -1.2),
      // Screen titles and section heads.
      headlineLarge: serif(base.headlineLarge, FontWeight.w800, -0.5),
      headlineMedium: serif(base.headlineMedium, FontWeight.w700, -0.3),
      headlineSmall: serif(base.headlineSmall, FontWeight.w700, -0.2),
      titleLarge: serif(base.titleLarge, FontWeight.w700),
      // Row titles, card names, amounts and buttons in sans.
      titleMedium: sans(base.titleMedium, FontWeight.w600, -0.3),
      titleSmall: sans(base.titleSmall, FontWeight.w500, -0.1),
      bodyLarge: sans(base.bodyLarge, FontWeight.w400, -0.15),
      bodyMedium: sans(base.bodyMedium, FontWeight.w400, -0.1),
      bodySmall: sans(base.bodySmall, FontWeight.w400, 0, color: c.inkSoft),
      labelLarge: sans(base.labelLarge, FontWeight.w500, 0),
      labelMedium: sans(
        base.labelMedium,
        FontWeight.w500,
        0.1,
        color: c.inkSoft,
      ),
      labelSmall: sans(base.labelSmall, FontWeight.w500, 0.2, color: c.inkSoft),
    );
  }
}
