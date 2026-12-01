import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:verifier_app/api/auth_session.dart';
import 'package:verifier_app/api/cognito_auth_client.dart';
import 'package:verifier_app/screens/auth/sign_in_screen.dart';

/// A fake [CognitoAuthClient] stand-in — [SignInScreen] only ever calls
/// `signIn`, so there's no need to go through the real HTTP-based client
/// (and its constructor requires a region/appClientId this test doesn't
/// care about) to exercise the screen's behavior.
class _FakeCognitoAuthClient implements CognitoAuthClient {
  _FakeCognitoAuthClient(this._result);

  /// Either [CognitoTokens] to return, or a [CognitoAuthException] to throw.
  final Object _result;

  @override
  Future<CognitoTokens> signIn({
    required String username,
    required String password,
  }) async {
    final result = _result;
    if (result is CognitoAuthException) throw result;
    return result as CognitoTokens;
  }

  @override
  Future<String> refresh({required String refreshToken}) async {
    throw UnimplementedError('not exercised by SignInScreen');
  }

  @override
  Future<void> signUp({
    required String email,
    required String password,
    required String venueId,
  }) async {
    throw UnimplementedError('not exercised by SignInScreen');
  }

  @override
  Future<void> confirmSignUp({
    required String email,
    required String confirmationCode,
  }) async {
    throw UnimplementedError('not exercised by SignInScreen');
  }

  @override
  String get appClientId => 'unused-in-this-fake';
}

Widget _wrap(CognitoAuthClient authClient, AuthSession authSession) {
  return MultiProvider(
    providers: [
      Provider<CognitoAuthClient?>.value(value: authClient),
      ChangeNotifierProvider<AuthSession>.value(value: authSession),
    ],
    child: const MaterialApp(home: SignInScreen()),
  );
}

void main() {
  testWidgets('a successful sign-in stores the token in AuthSession', (
    tester,
  ) async {
    final authSession = AuthSession();
    await tester.pumpWidget(
      _wrap(
        _FakeCognitoAuthClient(
          const CognitoTokens(idToken: 'the-id-token', refreshToken: 'rt-1'),
        ),
        authSession,
      ),
    );

    await tester.enterText(find.byType(TextField).at(0), 'demo@tapid.test');
    await tester.enterText(find.byType(TextField).at(1), 'secret');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(authSession.isSignedIn, isTrue);
    expect(authSession.idToken, 'the-id-token');
  });

  testWidgets('a failed sign-in shows the error and leaves the session '
      'signed out', (tester) async {
    final authSession = AuthSession();
    await tester.pumpWidget(
      _wrap(
        _FakeCognitoAuthClient(
          const CognitoAuthException('Incorrect username or password.'),
        ),
        authSession,
      ),
    );

    await tester.enterText(find.byType(TextField).at(0), 'demo@tapid.test');
    await tester.enterText(find.byType(TextField).at(1), 'wrong');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Incorrect username or password.'), findsOneWidget);
    expect(authSession.isSignedIn, isFalse);
  });
}
