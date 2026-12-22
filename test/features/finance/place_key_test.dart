import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/features/finance/domain/analytics.dart';

void main() {
  // The same cases as supabase/local_tests/ask_test.sql, which checks
  // ask_place_key: a place total from Ask must match the one on the chart.
  test('place keys match the database', () {
    for (final (place, key) in [
      ('  Corner Bistro ', 'corner bistro'),
      ('corner bistro #12', 'corner bistro'),
      ('Corner Bistro 12.', 'corner bistro'),
      ("Trader Joe's #552", 'trader joes'),
      ('Café   Roma', 'café roma'),
      ('7-Eleven', '7eleven'),
      ('Route 66', 'route'),
      ('#12', '#12'),
      ('!!!', '!!!'),
    ]) {
      expect(placeKey(place), key, reason: place);
    }
  });
}
