import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/data/wallet_sync.dart';

void main() {
  Future<void> resume(WidgetTester tester) async {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
  }

  testWidgets('coming back on a new day moves today on', (tester) async {
    var now = DateTime(2020, 3, 10);
    final container = ProviderContainer(
      overrides: [todayProvider.overrideWith((ref) => now)],
    );
    addTearDown(container.dispose);
    container.listen(viewedMonthProvider, (_, _) {});
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const WalletSync(child: SizedBox()),
      ),
    );
    container.read(viewedMonthProvider.notifier).show(DateTime(2020, 1));

    // A new day in the same month keeps the month being looked at.
    now = DateTime(2020, 3, 11);
    await resume(tester);
    expect(container.read(todayProvider), now);
    expect(container.read(viewedMonthProvider), DateTime(2020, 1));

    now = DateTime(2020, 4, 1);
    await resume(tester);
    expect(container.read(viewedMonthProvider), DateTime(2020, 4));
  });

  testWidgets('coming back the same day changes nothing', (tester) async {
    var builds = 0;
    final container = ProviderContainer(
      overrides: [
        todayProvider.overrideWith((ref) {
          builds++;
          return DateTime.now();
        }),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const WalletSync(child: SizedBox()),
      ),
    );
    container.listen(todayProvider, (_, _) {});
    await resume(tester);
    expect(builds, 1);
  });
}
