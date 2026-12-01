import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:verifier_app/api/auth_session.dart';
import 'package:verifier_app/screens/auth/account_screen.dart';

void main() {
  testWidgets('tapping Sign out signs the session out', (tester) async {
    final authSession = AuthSession()
      ..signIn(idToken: 'abc.def.ghi', refreshToken: 'rt-1');

    await tester.pumpWidget(
      ChangeNotifierProvider<AuthSession?>.value(
        value: authSession,
        child: const MaterialApp(home: AccountScreen()),
      ),
    );

    expect(authSession.isSignedIn, isTrue);

    await tester.tap(find.widgetWithText(ElevatedButton, 'Sign out'));
    await tester.pumpAndSettle();

    expect(authSession.isSignedIn, isFalse);
  });
}
