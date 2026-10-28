import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/features/split/presentation/split_assign_screen.dart';

/// A row of four faces holding its own owners, as the screen does.
class _Harness extends StatefulWidget {
  const _Harness({required this.start});

  final Set<int> start;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  late final owners = {...widget.start};

  @override
  Widget build(BuildContext context) => FaceRow(
    itemName: 'Fries',
    owners: owners,
    initials: const ['Me', 'An', 'Al', 'C'],
    names: const ['Me', 'Anna', 'Alex', 'Chris'],
    onSet: (p, on) => setState(() => on ? owners.add(p) : owners.remove(p)),
  );
}

Future<Set<int>> _slide(
  WidgetTester tester, {
  required Set<int> start,
  required List<String> path,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.night(),
      home: Scaffold(
        body: Center(child: _Harness(start: start)),
      ),
    ),
  );
  Offset at(String name) =>
      tester.getCenter(find.bySemanticsLabel('$name, Fries'));
  var from = at(path.first);
  final gesture = await tester.startGesture(from);
  for (final name in path.skip(1)) {
    // In small steps from where the finger is, so every face on the way
    // is passed over.
    final to = at(name);
    for (var k = 1; k <= 8; k++) {
      await gesture.moveTo(Offset.lerp(from, to, k / 8)!);
      await tester.pump();
    }
    from = to;
  }
  await gesture.up();
  await tester.pump();
  return tester.state<_HarnessState>(find.byType(_Harness)).owners;
}

void main() {
  testWidgets('sliding across selects everyone passed', (tester) async {
    final owners = await _slide(tester, start: {}, path: ['Me', 'Chris']);
    expect(owners, {0, 1, 2, 3});
  });

  testWidgets('sliding back in the same slide lets go of those left', (
    tester,
  ) async {
    final owners = await _slide(
      tester,
      start: {},
      path: ['Me', 'Chris', 'Anna'],
    );
    expect(owners, {0, 1});
  });

  testWidgets('a face left behind goes back to how it was', (tester) async {
    // Alex already had it: passing over keeps them on, and backing off
    // leaves them on, as they were.
    final owners = await _slide(
      tester,
      start: {2},
      path: ['Me', 'Chris', 'Me'],
    );
    expect(owners, {0, 2});
  });
}
