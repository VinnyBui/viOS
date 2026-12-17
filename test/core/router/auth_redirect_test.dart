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

  test('homeRoute maps each module', () {
    expect(homeRoute(HomeModule.finance), Routes.finance);
    expect(homeRoute(HomeModule.fitness), Routes.fitness);
  });
}
