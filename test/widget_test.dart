import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_app/app.dart';

void main() {
  testWidgets('app boots to the finance screen', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: LifeApp()));
    await tester.pumpAndSettle();

    expect(find.text('Finance'), findsOneWidget);
  });
}
