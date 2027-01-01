import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vi_os/features/fitness/data/fitness_providers.dart';

void main() {
  test('a write during a reload is not lost', () async {
    SharedPreferences.setMockInitialValues({'finance.owner.waiting': 'old'});
    final prefs = await SharedPreferences.getInstance();
    final store = PrefsFitnessStore(prefs);
    expect(store.read('finance.owner.waiting'), 'old');

    final reload = prefs.reload();
    final write = store.write('finance.owner.waiting', 'new');
    await Future.wait([reload, write]);
    expect(store.read('finance.owner.waiting'), 'new');

    await prefs.reload();
    expect(prefs.getString('finance.owner.waiting'), 'new');
  });

  test('a removed value stays gone', () async {
    SharedPreferences.setMockInitialValues({'fitness.owner.pending': 'x'});
    final store = PrefsFitnessStore(await SharedPreferences.getInstance());
    await store.write('fitness.owner.pending', null);
    expect(store.read('fitness.owner.pending'), isNull);
    expect(store.keys, isEmpty);
  });
}
