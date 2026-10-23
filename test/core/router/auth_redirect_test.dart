import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/core/router/app_router.dart';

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
}
