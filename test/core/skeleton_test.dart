import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/core/widgets/skeleton.dart';

/// Brightness of each 20px column across the middle of the block.
Future<List<int>> _strip(WidgetTester tester, GlobalKey key) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await tester.runAsync(() => boundary.toImage());
  final bytes = await tester.runAsync(
    () => image!.toByteData(format: ui.ImageByteFormat.rawRgba),
  );
  final width = image!.width;
  final y = image.height ~/ 2;
  return [
    for (var x = 10; x < width; x += 20)
      bytes!.getUint8((y * width + x) * 4), // red channel
  ];
}

void main() {
  testWidgets('the shimmer band actually moves across the blocks', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.night(),
        // Tests run with animations off; the shimmer only runs with them on.
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: false),
          child: child!,
        ),
        home: Scaffold(
          body: RepaintBoundary(
            key: key,
            child: Skeleton(
              label: 'Loading',
              onRetry: () {},
              child: const SkeletonBox(width: 390, height: 80),
            ),
          ),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 400));
    final early = await _strip(tester, key);
    await tester.pump(const Duration(milliseconds: 500));
    final later = await _strip(tester, key);

    expect(early, isNot(later));
    final base = NightColors.card.r * 255;
    expect(early.any((v) => v > base + 4), isTrue);
    expect(later.any((v) => v > base + 4), isTrue);
  });

  testWidgets('says nothing about loading while its tab is hidden', (
    tester,
  ) async {
    Widget app({required bool visible}) => MaterialApp(
      theme: AppTheme.night(),
      home: Scaffold(
        body: TickerMode(
          enabled: visible,
          child: Skeleton(
            label: 'Loading',
            onRetry: () {},
            child: const SkeletonBox(width: 100, height: 20),
          ),
        ),
      ),
    );
    final slow = find.textContaining('Still loading');

    await tester.pumpWidget(app(visible: false));
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(seconds: 1));
    expect(slow, findsNothing);

    await tester.pumpWidget(app(visible: true));
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(seconds: 1));
    expect(slow, findsOneWidget);

    await tester.pumpWidget(app(visible: false));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(slow, findsNothing);
  });
}
