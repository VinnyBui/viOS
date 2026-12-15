import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/features/fitness/domain/fitness.dart';
import 'package:vi_os/features/fitness/domain/fitness_repository.dart';

import '../../fake_fitness.dart';

void main() {
  renameTests();
  test(
    'merge moves the sets onto the custom exercise and drops the other',
    () async {
      final repo = FakeFitnessRepository(
        const FitnessLog(
          exercises: [
            Exercise(id: 'imported', name: 'Side delt machine raises'),
            Exercise(
              id: 'mine',
              name: 'Seated Lateral Raise Machine',
              custom: true,
            ),
          ],
          sessions: [],
        ),
      );

      final kept = await repo.merge('imported', 'mine');
      final log = await repo.load();

      expect(kept, 'mine');
      expect(log.exercises.map((e) => e.id), ['mine']);
    },
  );

  test('merge refuses an unknown or identical exercise', () async {
    final repo = FakeFitnessRepository(
      const FitnessLog(
        exercises: [Exercise(id: 'a', name: 'A')],
        sessions: [],
      ),
    );
    expect(() => repo.merge('a', 'a'), throwsA(isA<FitnessFailure>()));
    expect(() => repo.merge('a', 'zzz'), throwsA(isA<FitnessFailure>()));
  });
}

void renameTests() {
  test('renameExercise changes just that name', () async {
    final repo = FakeFitnessRepository(
      const FitnessLog(
        exercises: [
          Exercise(id: 'a', name: 'Side delts machine raise', custom: true),
          Exercise(id: 'b', name: 'Chin-Up'),
        ],
        sessions: [],
      ),
    );
    await repo.renameExercise('a', ' Seated Lateral Raise Machine ');
    final log = await repo.load();
    expect(log.exercise('a')!.name, 'Seated Lateral Raise Machine');
    expect(log.exercise('b')!.name, 'Chin-Up');
  });
}
