import 'package:flutter/material.dart';

/// Indigo Ledger: a household ledger kept at night.
///
/// One dark world on purpose: the #231942 ground is the brand, so the app
/// does not switch to a light scheme.
abstract final class AppColors {
  /// The brand indigo; the ground of every screen.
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

  /// Reserved for the one primary action on a screen.
  static const gold = Color(0xFFF2C66D);

  /// Seal red: over-limit and errors.
  static const seal = Color(0xFFF0626E);

  /// Income and positive change.
  static const teal = Color(0xFF7FD6C9);
}

abstract final class AppFonts {
  /// Headings, screen titles, the wordmark.
  static const serif = 'ShipporiMincho';

  /// Everything else. Digits are tabular in the bundled files.
  static const sans = 'ZenKakuGothicNew';
}

abstract final class AppTheme {
  static ThemeData dark() {
    const scheme = ColorScheme(
      brightness: Brightness.dark,
      // Ink, not gold: components without their own theme fall back to
      // primary, and gold is reserved for the one primary action.
      primary: AppColors.ink,
      onPrimary: AppColors.ground,
      primaryContainer: AppColors.page,
      onPrimaryContainer: AppColors.ink,
      secondary: AppColors.inkSoft,
      onSecondary: AppColors.ground,
      tertiary: AppColors.teal,
      onTertiary: AppColors.ground,
      error: AppColors.seal,
      onError: AppColors.ground,
      surface: AppColors.ground,
      onSurface: AppColors.ink,
      onSurfaceVariant: AppColors.inkSoft,
      surfaceContainerLowest: AppColors.band,
      surfaceContainerLow: AppColors.band,
      surfaceContainer: AppColors.page,
      surfaceContainerHigh: AppColors.page,
      surfaceContainerHighest: AppColors.page,
      outline: AppColors.outline,
      outlineVariant: AppColors.rule,
      inverseSurface: AppColors.ink,
      onInverseSurface: AppColors.ground,
      inversePrimary: AppColors.ground,
    );

    final base = ThemeData(
      colorScheme: scheme,
      brightness: Brightness.dark,
      fontFamily: AppFonts.sans,
    );
    final radius = BorderRadius.circular(14);
    final text = _textTheme(base.textTheme);

    return base.copyWith(
      scaffoldBackgroundColor: AppColors.ground,
      textTheme: text,
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: AppColors.gold,
        selectionColor: AppColors.gold.withValues(alpha: 0.35),
        selectionHandleColor: AppColors.gold,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.band,
        foregroundColor: AppColors.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleTextStyle: text.headlineSmall,
      ),
      dividerTheme: const DividerThemeData(color: AppColors.rule, space: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.page,
        labelStyle: text.bodyLarge?.copyWith(color: AppColors.inkSoft),
        floatingLabelStyle: text.bodyMedium?.copyWith(color: AppColors.ink),
        hintStyle: text.bodyLarge?.copyWith(color: AppColors.inkMuted),
        suffixIconColor: AppColors.inkSoft,
        errorStyle: text.bodySmall?.copyWith(color: AppColors.seal),
        // Large system text must never cut a validation message short.
        errorMaxLines: 3,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 18,
        ),
        // Fields are ledger lines: page fill, open top corners, one rule.
        border: _rule(AppColors.outline),
        enabledBorder: _rule(AppColors.outline),
        disabledBorder: _rule(AppColors.rule),
        focusedBorder: _rule(AppColors.ink, 2),
        errorBorder: _rule(AppColors.seal),
        focusedErrorBorder: _rule(AppColors.seal, 2),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: AppColors.inkSoft,
        textColor: AppColors.ink,
        titleTextStyle: text.bodyLarge,
        subtitleTextStyle: text.bodySmall,
        leadingAndTrailingTextStyle: text.titleMedium,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        minVerticalPadding: 12,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.gold,
          foregroundColor: AppColors.ground,
          disabledBackgroundColor: AppColors.rule,
          disabledForegroundColor: AppColors.inkMuted,
          minimumSize: const Size.fromHeight(56),
          shape: RoundedRectangleBorder(borderRadius: radius),
          textStyle: text.titleMedium,
        ),
      ),
      // Gold stays reserved for the one primary action (filled button or
      // FAB). Every other control draws in ink, teal or the page colour.
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: AppColors.gold,
        foregroundColor: AppColors.ground,
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.ink,
          textStyle: text.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.ink,
          side: const BorderSide(color: AppColors.outline),
          minimumSize: const Size.fromHeight(56),
          shape: RoundedRectangleBorder(borderRadius: radius),
          textStyle: text.titleMedium,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: AppColors.inkSoft),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? AppColors.ground
              : AppColors.inkSoft,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? AppColors.teal
              : AppColors.page,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(AppColors.outline),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? AppColors.teal
              : Colors.transparent,
        ),
        checkColor: const WidgetStatePropertyAll(AppColors.ground),
        side: const BorderSide(color: AppColors.outline, width: 2),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? AppColors.teal
              : AppColors.outline,
        ),
      ),
      sliderTheme: const SliderThemeData(
        activeTrackColor: AppColors.teal,
        inactiveTrackColor: AppColors.page,
        thumbColor: AppColors.teal,
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.ink,
        linearTrackColor: AppColors.page,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: AppColors.ink,
        unselectedLabelColor: AppColors.inkSoft,
        indicatorColor: AppColors.ink,
        dividerColor: AppColors.rule,
        labelStyle: text.titleSmall,
        unselectedLabelStyle: text.titleSmall,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.band,
        indicatorColor: AppColors.page,
        surfaceTintColor: Colors.transparent,
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(
            color: s.contains(WidgetState.selected)
                ? AppColors.ink
                : AppColors.inkSoft,
          ),
        ),
        labelTextStyle: WidgetStatePropertyAll(text.labelMedium),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: AppColors.page,
        headerBackgroundColor: AppColors.band,
        headerForegroundColor: AppColors.ink,
        surfaceTintColor: Colors.transparent,
        dayForegroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? AppColors.ground
              : AppColors.ink,
        ),
        dayBackgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? AppColors.ink : null,
        ),
        todayForegroundColor: const WidgetStatePropertyAll(AppColors.teal),
        todayBorder: const BorderSide(color: AppColors.teal),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.ink,
        contentTextStyle: text.bodyMedium?.copyWith(color: AppColors.ground),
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
  static TextTheme _textTheme(TextTheme base) {
    TextStyle? serif(TextStyle? s, FontWeight w, [double tracking = 0]) =>
        s?.copyWith(
          fontFamily: AppFonts.serif,
          fontWeight: w,
          letterSpacing: tracking,
          color: AppColors.ink,
        );
    TextStyle? sans(TextStyle? s, FontWeight w, {Color? color}) => s?.copyWith(
      fontFamily: AppFonts.sans,
      fontWeight: w,
      color: color ?? AppColors.ink,
    );

    return base.copyWith(
      // Totals and the wordmark.
      displayLarge: sans(
        base.displayLarge,
        FontWeight.w700,
      )?.copyWith(letterSpacing: -1.5, height: 1.05),
      displayMedium: serif(
        base.displayMedium,
        FontWeight.w800,
        -1.5,
      )?.copyWith(height: 1.05),
      displaySmall: sans(
        base.displaySmall,
        FontWeight.w700,
      )?.copyWith(letterSpacing: -1),
      // Screen titles and the month.
      headlineLarge: serif(base.headlineLarge, FontWeight.w800, -0.5),
      headlineMedium: serif(base.headlineMedium, FontWeight.w800, -0.3),
      headlineSmall: serif(base.headlineSmall, FontWeight.w800),
      // Section heads in serif; row titles and buttons in sans.
      titleLarge: serif(base.titleLarge, FontWeight.w600),
      titleMedium: sans(base.titleMedium, FontWeight.w700),
      titleSmall: sans(base.titleSmall, FontWeight.w500),
      bodyLarge: sans(base.bodyLarge, FontWeight.w400),
      bodyMedium: sans(base.bodyMedium, FontWeight.w400),
      bodySmall: sans(
        base.bodySmall,
        FontWeight.w400,
        color: AppColors.inkSoft,
      ),
      labelLarge: sans(base.labelLarge, FontWeight.w500),
      labelMedium: sans(
        base.labelMedium,
        FontWeight.w500,
        color: AppColors.inkSoft,
      ),
      labelSmall: sans(
        base.labelSmall,
        FontWeight.w500,
        color: AppColors.inkSoft,
      ),
    );
  }
}
