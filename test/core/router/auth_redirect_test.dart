import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/core/router/app_router.dart';
import 'package:vi_os/features/auth/domain/auth_repository.dart';

void main() {
  test('signed out goes to login from anywhere', () {
    expect(
      authRedirect(isSignedIn: false, location: Routes.finance),
      Routes.login,
    );
  });

  test('signed out stays on login', () {
    expect(authRedirect(isSignedIn: false, location: Routes.login), isNull);
  });

  test('signed in leaves login for finance', () {
    expect(
      authRedirect(isSignedIn: true, location: Routes.login),
      Routes.finance,
    );
  });

  test('signed in stays where it is', () {
    expect(authRedirect(isSignedIn: true, location: Routes.finance), isNull);
  });

  test('signed in leaves login for the chosen home', () {
    expect(
      authRedirect(
        isSignedIn: true,
        location: Routes.login,
        home: Routes.fitness,
      ),
      Routes.fitness,
    );
  });

  group('first run', () {
    String? at(String location, FirstRun firstRun) =>
        authRedirect(isSignedIn: true, location: location, firstRun: firstRun);

    test('pending is held on the intro steps, wherever it lands', () {
      for (final from in [
        Routes.finance,
        Routes.login,
        Routes.fitness,
        Routes.settings,
        Routes.welcomeTour,
      ]) {
        expect(at(from, FirstRun.pending), Routes.welcome, reason: from);
      }
    });

    test('pending may walk income, split and budget', () {
      for (final step in [
        Routes.welcome,
        Routes.welcomeSplit,
        Routes.welcomeBudget,
      ]) {
        expect(at(step, FirstRun.pending), isNull, reason: step);
      }
    });

    test('budgetDone is held on the tour', () {
      for (final from in [
        Routes.finance,
        Routes.login,
        Routes.welcome,
        Routes.welcomeSplit,
        Routes.welcomeBudget,
      ]) {
        expect(at(from, FirstRun.budgetDone), Routes.welcomeTour, reason: from);
      }
      expect(at(Routes.welcomeTour, FirstRun.budgetDone), isNull);
    });

    test('done keeps the usual behaviour', () {
      expect(at(Routes.finance, FirstRun.done), isNull);
      expect(at(Routes.login, FirstRun.done), Routes.finance);
    });

    test('done leaves the intro steps but keeps the tour open to replay', () {
      for (final step in [
        Routes.welcome,
        Routes.welcomeSplit,
        Routes.welcomeBudget,
      ]) {
        expect(at(step, FirstRun.done), Routes.finance, reason: step);
      }
      expect(at(Routes.welcomeTour, FirstRun.done), isNull);
    });

    test('signed out still goes to login whatever the flag says', () {
      for (final f in FirstRun.values) {
        expect(
          authRedirect(
            isSignedIn: false,
            location: Routes.welcome,
            firstRun: f,
          ),
          Routes.login,
        );
      }
    });

    test('the flow ends on the chosen home', () {
      expect(
        authRedirect(
          isSignedIn: true,
          location: Routes.welcome,
          home: Routes.fitness,
        ),
        Routes.fitness,
      );
    });
  });

  test('homeRoute maps each module', () {
    expect(homeRoute(HomeModule.finance), Routes.finance);
    expect(homeRoute(HomeModule.fitness), Routes.fitness);
  });
}
