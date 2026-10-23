import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/app.dart';

void main() {
  testWidgets('app boots to the finance screen', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: ViosApp()));
    await tester.pumpAndSettle();

    expect(find.text('Finance'), findsOneWidget);
  });
}
