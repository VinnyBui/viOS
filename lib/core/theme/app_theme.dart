import 'package:flutter/material.dart';

/// Indigo Ledger: a household ledger in a few kinds of screen.
///
/// Shell screens (settings) are full indigo: [AppColors], [AppTheme.dark].
/// Screens that hold data (finance, later gym and runs) are night screens:
/// near-black indigo under a coloured glow at the top: [NightColors],
/// [AppTheme.night]. Login is a white sheet: [PaperColors],
/// [AppTheme.paper]. None follows the system light/dark setting.
abstract final class AppColors {
  /// The brand indigo; the ground of every shell screen.
  static const ground = Color(0xFF231942);

  /// Deeper band for headers.
  static const band = Color(0xFF171030);

  /// Ledger page: inputs, lists and anything that sits on the ground.
  static const page = Color(0xFF2C2152);

  /// Ruled lines between ledger rows.
  static const rule = Color(0xFF3A2E66);

  /// Outlines on interactive fields (≥3:1 on ground and page).
  static const outline = Color(0xFF7A6EB5);

  static const ink = Color(0xFFF4F1FF);
  static const inkSoft = Color(0xFFB9B2D6);
  static const inkMuted = Color(0xFF9A91C2);

  /// Accent: the text cursor and selection, highlights, small marks of
  /// attention. Never a button fill.
  static const gold = Color(0xFFF2C66D);

  /// The one primary action on an indigo screen (filled button or FAB).
  static const black = Color(0xFF000000);

  /// Seal red: over-limit and errors. Light enough to stay ≥5:1 on the
  /// brightest point of the moving mesh behind shell screens.
  static const seal = Color(0xFFFF97A0);

  /// Income and positive change.
  static const teal = Color(0xFF7FD6C9);
}

/// Ledger screens: the kakeibo page. Ink is the brand indigo, and the band
/// across the top stays indigo to carry the brand.
abstract final class PaperColors {
  /// Pale indigo-washed paper; the ground of ledger screens.
  static const ground = Color(0xFFE9ECF4);

  /// White ledger sheet: lists, inputs and anything on the paper.
  static const sheet = Color(0xFFFFFFFF);

  static const rule = Color(0xFFDDE1EC);

  /// Outlines on interactive fields (>=3:1 on the sheet).
  static const outline = Color(0xFF8C86A8);

  static const ink = AppColors.ground;
  static const inkSoft = Color(0xFF5E5880);
  static const inkMuted = Color(0xFF66617F);

  /// Gold vanishes on paper (1.4:1), so the primary action is indigo here.
  static const action = AppColors.ground;

  /// Darker seal and teal so they stay >=4.5:1 on paper.
  static const seal = Color(0xFFB92D37);
  static const teal = Color(0xFF1B6F63);
}

/// Night screens: data on near-black indigo, with the glow as the one
/// colourful moment at the top.
abstract final class NightColors {
  static const ground = Color(0xFF120C26);

  /// Cards and tiles that sit on the ground.
  static const card = Color(0xFF1E1640);

  /// Ruled lines, tracks, and the lifted "All transactions" card.
  static const rule = Color(0xFF2C2152);

  /// The month's plain-language summary under the big number.
  static const note = Color(0xFFC9B8FF);

  /// The glow behind the top of the screen. Category tiles take their
  /// colours from the same set so the page reads as one scene.
  static const violet = Color(0xFF8A5CF6);
  static const blue = Color(0xFF3B6BEB);
  static const pink = Color(0xFFD46BCF);
  static const deep = Color(0xFF5B3FD9);

  /// Category tiles, in order. White icons stay ≥3:1 on each.
  static const tiles = [violet, pink, blue, deep, AppColors.outline];

  /// Income tiles: the darker teal keeps a white icon readable.
  static const incomeTile = PaperColors.teal;
}

/// The budget donut: one colour per group money goes out to. Picked so
/// neighbouring slices stay apart for colour-blind eyes on the night
/// ground (checked with the dataviz validator), which the glow colours
/// don't. A group's categories are shades of its colour.
abstract final class ChartColors {
  static const savings = Color(0xFF3987E5);
  static const bills = Color(0xFFC98500);
  static const expenses = NightColors.violet;
  static const debt = Color(0xFFD55181);

  /// Income that has no job yet.
  static const unassigned = NightColors.rule;

  /// The empty ring behind the slices.
  static const track = NightColors.card;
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
    this.bandShape,
  });

  final Brightness brightness;
  final Color ground, band, bandInk, page, rule, outline;
  final Color ink, inkSoft, inkMuted, action, onAction, accent, seal, teal;
  final ShapeBorder? bandShape;
}

abstract final class AppTheme {
  /// Shell screens: settings.
  static ThemeData dark() => _build(
    const _Palette(
      brightness: Brightness.dark,
      ground: AppColors.ground,
      band: AppColors.band,
      bandInk: AppColors.ink,
      page: AppColors.page,
      rule: AppColors.rule,
      outline: AppColors.outline,
      ink: AppColors.ink,
      inkSoft: AppColors.inkSoft,
      inkMuted: AppColors.inkMuted,
      action: AppColors.black,
      onAction: AppColors.ink,
      accent: AppColors.gold,
      seal: AppColors.seal,
      teal: AppColors.teal,
    ),
  );

  /// Screens that hold data: finance, later gym and runs.
  static ThemeData night() => _build(
    const _Palette(
      brightness: Brightness.dark,
      ground: NightColors.ground,
      band: NightColors.ground,
      bandInk: AppColors.ink,
      page: NightColors.card,
      rule: NightColors.rule,
      outline: AppColors.outline,
      ink: AppColors.ink,
      inkSoft: AppColors.inkSoft,
      inkMuted: AppColors.inkMuted,
      // Black disappears on near-black, so the one action is light here.
      action: AppColors.ink,
      onAction: NightColors.ground,
      accent: AppColors.gold,
      seal: AppColors.seal,
      teal: AppColors.teal,
    ),
  );

  /// The login sheet.
  static ThemeData paper() => _build(
    const _Palette(
      brightness: Brightness.light,
      ground: PaperColors.ground,
      band: AppColors.ground,
      bandInk: AppColors.ink,
      page: PaperColors.sheet,
      rule: PaperColors.rule,
      outline: PaperColors.outline,
      ink: PaperColors.ink,
      inkSoft: PaperColors.inkSoft,
      inkMuted: PaperColors.inkMuted,
      action: PaperColors.action,
      onAction: AppColors.ink,
      accent: PaperColors.action,
      seal: PaperColors.seal,
      teal: PaperColors.teal,
      // The kakeibo cover: an indigo band with rounded lower corners.
      bandShape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
    ),
  );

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
        shape: c.bandShape,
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
        // Fields are ledger lines: page fill, open top corners, one rule.
        border: _rule(c.outline),
        enabledBorder: _rule(c.outline),
        disabledBorder: _rule(c.rule),
        focusedBorder: _rule(c.ink, 2),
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
      // The action colour (black on indigo, indigo on paper) is reserved for
      // the one primary action: filled button or FAB. Everything else draws
      // in ink, teal or the page colour.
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
        labelTextStyle: WidgetStatePropertyAll(text.labelMedium),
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
