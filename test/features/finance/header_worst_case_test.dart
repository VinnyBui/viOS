import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../dev/header_fixtures.dart';

void main() {
  for (final (name, month, today) in headerCases) {
    for (final (label, size, scale) in headerSizes) {
      testWidgets('header and sheet fit: $name at $label', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(headerApp(month, today, scale));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final header = find.byKey(const ValueKey('home header'));
        if (header.evaluate().isEmpty) return;
        // The middle of a tall header can be below a short screen.
        await tester.tapAt(tester.getTopLeft(header) + const Offset(40, 14));
        await tester.pumpAndSettle();
        expect(find.text('Expense categories'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
