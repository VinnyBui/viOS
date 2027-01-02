import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/core/theme/sheet_edge.dart';

void main() {
  for (final (name, theme) in [
    ('night', AppTheme.night()),
    ('fitness', AppTheme.fitness()),
    ('login', AppTheme.login()),
  ]) {
    testWidgets('a $name sheet takes the sidebar edge', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  builder: (_) => const SizedBox(height: 200),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      final sheet = tester.widget<Material>(
        find
            .descendant(
              of: find.byType(BottomSheet),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(sheet.shape, isA<SheetEdge>());
      expect(sheet.color, NightColors.card);
      expect(sheet.elevation, 0);
      expect(
        tester.widget<ModalBarrier>(find.byType(ModalBarrier).last).color,
        NightColors.ground.withValues(alpha: 0.6),
      );
    });
  }

  test('the rim runs left, top and right, not along the bottom', () async {
    const size = 100;
    final recorder = ui.PictureRecorder();
    const SheetEdge().paint(
      Canvas(recorder),
      const Rect.fromLTWH(0, 0, 100, 100),
    );
    final image = await recorder.endRecording().toImage(size, size);
    final bytes = (await image.toByteData())!;
    int alpha(int x, int y) => bytes.getUint8((y * size + x) * 4 + 3);

    expect(alpha(0, 50), 255);
    expect(alpha(50, 0), 255);
    expect(alpha(99, 50), 255);
    expect(alpha(50, 99), 0);
    expect(alpha(50, 50), 0);
    expect(alpha(0, 0), 0);
  });
}
