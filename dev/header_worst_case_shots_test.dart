// Renders the Home header, over tiles and breakdown sheet with worst-case
// months to build/worst_case/. Dev only.
//
//   flutter test dev/header_worst_case_shots_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/core/theme/motion.dart';

import 'header_fixtures.dart';

final _out = Directory('build/worst_case');
final _boundary = GlobalKey();

Future<void> _loadFonts() async {
  Future<void> family(String name, List<String> files) async {
    final loader = FontLoader(name);
    for (final f in files) {
      loader.addFont(
        File(f).readAsBytes().then((b) => ByteData.sublistView(b)),
      );
    }
    await loader.load();
  }

  await family('Geist', [
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold'])
      'assets/fonts/Geist-$w.ttf',
  ]);
  await family('PlayfairDisplay', [
    for (final f in Directory('assets/fonts').listSync())
      if (f.path.contains('PlayfairDisplay') && f.path.endsWith('.ttf')) f.path,
  ]);
  final sdk = File(Platform.resolvedExecutable).parent.parent.parent.parent;
  final material = '${sdk.path}/artifacts/material_fonts';
  await family('MaterialIcons', ['$material/MaterialIcons-Regular.otf']);
  await family('Roboto', [
    for (final w in ['Regular', 'Medium', 'Bold']) '$material/Roboto-$w.ttf',
  ]);
}

Future<void> _shot(WidgetTester tester, String name) async {
  await tester.pumpAndSettle();
  final boundary =
      _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    _out.createSync(recursive: true);
    await File('${_out.path}/$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(() async {
    Motion.ambient = false;
    await _loadFonts();
  });

  for (final (name, month, today) in headerCases) {
    for (final (label, size, scale) in headerSizes) {
      testWidgets('$name at $label', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          RepaintBoundary(
            key: _boundary,
            child: headerApp(month, today, scale),
          ),
        );
        await _shot(tester, 'header_${name}_$label');
        final header = find.byKey(const ValueKey('home header'));
        if (header.evaluate().isEmpty) return;
        // The middle of a tall header can be below a short screen.
        await tester.tapAt(tester.getTopLeft(header) + const Offset(40, 14));
        await _shot(tester, 'sheet_${name}_$label');
      });
    }
  }
}
