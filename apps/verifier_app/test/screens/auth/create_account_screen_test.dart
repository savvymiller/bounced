import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:verifier_app/api/auth_session.dart';
import 'package:verifier_app/api/cognito_auth_client.dart';
import 'package:verifier_app/screens/auth/create_account_screen.dart';

/// A fake [CognitoAuthClient] stand-in letting each test script exactly
/// what signUp/confirmSignUp/signIn should do, without a real HTTP client.
class _FakeCognitoAuthClient implements CognitoAuthClient {
  _FakeCognitoAuthClient({
    this.signUpError,
    this.confirmSignUpError,
    CognitoTokens? signInResult,
  }) : signInResult =
           signInResult ??
           const CognitoTokens(
             idToken: 'the-id-token',
             refreshToken: 'the-refresh-token',
           );

  final CognitoAuthException? signUpError;
  final CognitoAuthException? confirmSignUpError;
  final CognitoTokens signInResult;

  String? capturedVenueId;
  String? capturedConfirmationCode;
  var confirmSignUpCalled = false;
  var signInCalled = false;

  @override
  Future<void> signUp({
    required String email,
    required String password,
    required String venueId,
  }) async {
    capturedVenueId = venueId;
    if (signUpError != null) throw signUpError!;
  }

  @override
  Future<void> confirmSignUp({
    required String email,
    required String confirmationCode,
  }) async {
    confirmSignUpCalled = true;
    capturedConfirmationCode = confirmationCode;
    if (confirmSignUpError != null) throw confirmSignUpError!;
  }

  @override
  Future<CognitoTokens> signIn({
    required String username,
    required String password,
  }) async {
    signInCalled = true;
    return signInResult;
  }

  @override
  Future<String> refresh({required String refreshToken}) async {
    throw UnimplementedError('not exercised by CreateAccountScreen');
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
    child: const MaterialApp(home: CreateAccountScreen()),
  );
}

void main() {
  testWidgets(
    'a successful signup moves to the confirmation step, and confirming '
    'signs the user in',
    (tester) async {
      final authClient = _FakeCognitoAuthClient();
      final authSession = AuthSession();
      await tester.pumpWidget(_wrap(authClient, authSession));

      await tester.enterText(find.byType(TextField).at(0), 'new@bounced.test');
      await tester.enterText(find.byType(TextField).at(1), 'secret123');
      await tester.enterText(find.byType(TextField).at(2), "Joe's Bar");
      await tester.tap(find.widgetWithText(ElevatedButton, 'Create account'));
      await tester.pumpAndSettle();

      expect(authClient.capturedVenueId, 'joe_s_bar');
      expect(
        find.textContaining('We emailed a confirmation code'),
        findsOneWidget,
      );

      await tester.enterText(find.byType(TextField).first, '123456');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Confirm'));
      await tester.pumpAndSettle();

      expect(authClient.confirmSignUpCalled, isTrue);
      expect(authClient.capturedConfirmationCode, '123456');
      expect(authClient.signInCalled, isTrue);
      expect(authSession.isSignedIn, isTrue);
      expect(authSession.idToken, 'the-id-token');
    },
  );

  testWidgets('a signup failure shows the error and stays on the form', (
    tester,
  ) async {
    final authClient = _FakeCognitoAuthClient(
      signUpError: const CognitoAuthException(
        'An account with this email already exists.',
      ),
    );
    await tester.pumpWidget(_wrap(authClient, AuthSession()));

    await tester.enterText(find.byType(TextField).at(0), 'new@bounced.test');
    await tester.enterText(find.byType(TextField).at(1), 'secret123');
    await tester.enterText(find.byType(TextField).at(2), 'Joes Bar');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Create account'));
    await tester.pumpAndSettle();

    expect(
      find.text('An account with this email already exists.'),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(ElevatedButton, 'Create account'),
      findsOneWidget,
    );
  });

  testWidgets(
    'a confirmation failure shows the error and stays on the confirmation '
    'step',
    (tester) async {
      final authClient = _FakeCognitoAuthClient(
        confirmSignUpError: const CognitoAuthException(
          'Invalid verification code.',
        ),
      );
      await tester.pumpWidget(_wrap(authClient, AuthSession()));

      await tester.enterText(find.byType(TextField).at(0), 'new@bounced.test');
      await tester.enterText(find.byType(TextField).at(1), 'secret123');
      await tester.enterText(find.byType(TextField).at(2), 'Joes Bar');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Create account'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'wrong');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Confirm'));
      await tester.pumpAndSettle();

      expect(find.text('Invalid verification code.'), findsOneWidget);
      expect(authClient.signInCalled, isFalse);
    },
  );
}
