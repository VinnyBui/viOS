import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/core/theme/app_theme.dart';

/// Every colour a shared widget can pick up from the theme, by role.
Map<String, Color?> _roles(ThemeData t) {
  final input = t.inputDecorationTheme;
  Color? side(InputBorder? b) => b?.borderSide.color;
  return {
    'colorScheme.outline': t.colorScheme.outline,
    'cursor': t.textSelectionTheme.cursorColor,
    'selectionHandle': t.textSelectionTheme.selectionHandleColor,
    'selection': t.textSelectionTheme.selectionColor?.withValues(alpha: 1),
    'focusedBorder': side(input.focusedBorder),
    'outlinedButton': t.outlinedButtonTheme.style?.side?.resolve({})?.color,
    'switchOutline': t.switchTheme.trackOutlineColor?.resolve({}),
    'checkboxSide': t.checkboxTheme.side?.color,
    'radio': t.radioTheme.fillColor?.resolve({}),
  };
}

void main() {
  test('fitness takes red wherever finance takes blue, and nothing else', () {
    final night = _roles(AppTheme.night());
    final fitness = _roles(AppTheme.fitness());

    for (final role in night.keys) {
      if (night[role] == AppColors.outline) {
        expect(fitness[role], FitnessColors.record, reason: role);
      } else {
        expect(fitness[role], night[role], reason: role);
      }
    }
    expect(fitness.values, isNot(contains(AppColors.outline)));
  });
}
