import 'package:flutter_test/flutter_test.dart';
import 'package:verifier_app/api/auth_session.dart';

void main() {
  test('starts signed out', () {
    final session = AuthSession();
    expect(session.isSignedIn, isFalse);
    expect(session.idToken, isNull);
  });

  test('signIn stores the token and notifies listeners', () {
    final session = AuthSession();
    var notified = 0;
    session.addListener(() => notified++);

    session.signIn(idToken: 'abc.def.ghi');

    expect(session.isSignedIn, isTrue);
    expect(session.idToken, 'abc.def.ghi');
    expect(notified, 1);
  });

  test('signOut clears the token and notifies listeners', () {
    final session = AuthSession()..signIn(idToken: 'abc.def.ghi');
    var notified = 0;
    session.addListener(() => notified++);

    session.signOut();

    expect(session.isSignedIn, isFalse);
    expect(session.idToken, isNull);
    expect(notified, 1);
  });
}
