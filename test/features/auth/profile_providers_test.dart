import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/features/auth/data/supabase_auth_repository.dart';
import 'package:vi_os/features/auth/domain/auth_repository.dart';

import '../../fake_auth_repository.dart';

ProviderContainer _container(FakeAuthRepository auth) {
  final c = ProviderContainer(
    overrides: [authRepositoryProvider.overrideWithValue(auth)],
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  test('saving a nickname updates state; blank clears it', () async {
    final auth = FakeAuthRepository(signedIn: true);
    final c = _container(auth);
    expect(c.read(displayNameProvider), isNull);
    await c.read(displayNameProvider.notifier).save('  Alex ');
    expect(c.read(displayNameProvider), 'Alex');
    await c.read(displayNameProvider.notifier).save('   ');
    expect(c.read(displayNameProvider), isNull);
  });

  test('a failed nickname save keeps the old name', () async {
    final auth = FakeAuthRepository(signedIn: true)..nickname = 'Alex';
    final c = _container(auth);
    expect(c.read(displayNameProvider), 'Alex');
    auth.saveFailWith = "Couldn't save. Try again.";
    await expectLater(
      c.read(displayNameProvider.notifier).save('Sam'),
      throwsA(isA<AuthFailure>()),
    );
    expect(c.read(displayNameProvider), 'Alex');
  });

  test('saving the home module updates state', () async {
    final auth = FakeAuthRepository(signedIn: true);
    final c = _container(auth);
    expect(c.read(homeModuleProvider), HomeModule.finance);
    await c.read(homeModuleProvider.notifier).save(HomeModule.fitness);
    expect(c.read(homeModuleProvider), HomeModule.fitness);
    expect(auth.home, HomeModule.fitness);
  });

  test('a failed home save rolls back', () async {
    final auth = FakeAuthRepository(signedIn: true);
    final c = _container(auth);
    c.read(homeModuleProvider);
    auth.saveFailWith = "Couldn't save. Try again.";
    await expectLater(
      c.read(homeModuleProvider.notifier).save(HomeModule.fitness),
      throwsA(isA<AuthFailure>()),
    );
    expect(c.read(homeModuleProvider), HomeModule.finance);
  });

  test('a failed save does not undo a newer pick', () async {
    final auth = _SlowFailingAuth();
    final c = _container(auth);
    final notifier = c.read(homeModuleProvider.notifier);
    final first = notifier.save(HomeModule.fitness);
    auth.failNext = false;
    final second = notifier.save(HomeModule.finance);
    auth.gate.complete();
    await expectLater(first, throwsA(isA<AuthFailure>()));
    await second;
    expect(c.read(homeModuleProvider), HomeModule.finance);
  });

  test('an auth event that is not a sign-in or out keeps the pick', () async {
    final auth = FakeAuthRepository(signedIn: true);
    final c = _container(auth);
    c.read(homeModuleProvider.notifier).state = HomeModule.fitness;
    auth.emit(true); // e.g. a metadata update while still signed in
    await Future<void>.delayed(Duration.zero);
    expect(c.read(homeModuleProvider), HomeModule.fitness);
  });

  test('first run saves and rolls back on failure', () async {
    final auth = FakeAuthRepository(signedIn: true)..first = FirstRun.pending;
    final c = _container(auth);
    expect(c.read(firstRunProvider), FirstRun.pending);
    await c.read(firstRunProvider.notifier).save(FirstRun.budgetDone);
    expect(c.read(firstRunProvider), FirstRun.budgetDone);
    auth.saveFailWith = "Couldn't save. Try again.";
    await expectLater(
      c.read(firstRunProvider.notifier).save(FirstRun.done),
      throwsA(isA<AuthFailure>()),
    );
    expect(c.read(firstRunProvider), FirstRun.budgetDone);
  });
}

/// Holds every save until [gate] completes; the first one fails.
class _SlowFailingAuth extends FakeAuthRepository {
  _SlowFailingAuth() : super(signedIn: true);

  final gate = Completer<void>();
  bool failNext = true;

  @override
  Future<void> setHomeModule(HomeModule module) async {
    final fail = failNext;
    await gate.future;
    if (fail) throw const AuthFailure(saveFailedMessage);
    home = module;
  }
}
