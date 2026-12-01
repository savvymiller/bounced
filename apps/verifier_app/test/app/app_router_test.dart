import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:verifier_app/api/auth_session.dart';
import 'package:verifier_app/app/app_router.dart';

void main() {
  testWidgets(
    'with no AuthSession, there is no sign-in route — goes straight to the '
    'door screen, matching behavior before auth existed',
    (tester) async {
      final router = buildAppRouter();
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      expect(find.text('Scan ID'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    },
  );

  testWidgets(
    'with an AuthSession that is signed out, the door screen redirects to '
    'sign-in',
    (tester) async {
      final authSession = AuthSession();
      final router = buildAppRouter(authSession: authSession);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsWidgets);
      expect(find.text('Scan ID'), findsNothing);
    },
  );

  testWidgets(
    'signing in redirects away from sign-in to the door screen, without '
    'navigating manually',
    (tester) async {
      final authSession = AuthSession();
      final router = buildAppRouter(authSession: authSession);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsWidgets);

      authSession.signIn(idToken: 'abc.def.ghi', refreshToken: 'rt-1');
      await tester.pumpAndSettle();

      expect(find.text('Scan ID'), findsOneWidget);
    },
  );

  testWidgets('signing out redirects back to sign-in', (tester) async {
    final authSession = AuthSession()
      ..signIn(idToken: 'abc.def.ghi', refreshToken: 'rt-1');
    final router = buildAppRouter(authSession: authSession);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(find.text('Scan ID'), findsOneWidget);

    authSession.signOut();
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsWidgets);
  });

  testWidgets('an unauthenticated user can reach /create-account without being '
      'redirected to sign-in', (tester) async {
    final authSession = AuthSession();
    final router = buildAppRouter(authSession: authSession);
    router.go('/create-account');
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsNWidgets(3));
  });
}
