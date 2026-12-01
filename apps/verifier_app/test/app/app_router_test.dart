import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:verifier_app/api/auth_session.dart';
import 'package:verifier_app/app/app_router.dart';
import 'package:verifier_app/rails/mock_rail.dart';
import 'package:verifier_app/rails/verification_rail.dart';
import 'package:verifier_app/screens/door/door_screen.dart';

/// DoorScreen now arms scanning (and so reads a VerificationRail) the
/// instant it mounts, so every test that can reach it needs one in scope
/// — unlike before, when the rail was only touched on a button tap these
/// router-level tests never triggered.
Widget _wrap(GoRouter router) {
  return Provider<VerificationRail>.value(
    value: MockRail(),
    child: MaterialApp.router(routerConfig: router),
  );
}

void main() {
  testWidgets(
    'with no AuthSession, there is no sign-in route — goes straight to the '
    'door screen, matching behavior before auth existed',
    (tester) async {
      final router = buildAppRouter();
      await tester.pumpWidget(_wrap(router));
      await tester.pumpAndSettle();

      expect(find.byType(DoorScreen), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    },
  );

  testWidgets(
    'with an AuthSession that is signed out, the door screen redirects to '
    'sign-in',
    (tester) async {
      final authSession = AuthSession();
      final router = buildAppRouter(authSession: authSession);
      await tester.pumpWidget(_wrap(router));
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsWidgets);
      expect(find.byType(DoorScreen), findsNothing);
    },
  );

  testWidgets(
    'signing in redirects away from sign-in to the door screen, without '
    'navigating manually',
    (tester) async {
      final authSession = AuthSession();
      final router = buildAppRouter(authSession: authSession);
      await tester.pumpWidget(_wrap(router));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsWidgets);

      authSession.signIn(idToken: 'abc.def.ghi', refreshToken: 'rt-1');
      await tester.pumpAndSettle();

      expect(find.byType(DoorScreen), findsOneWidget);
    },
  );

  testWidgets('signing out redirects back to sign-in', (tester) async {
    final authSession = AuthSession()
      ..signIn(idToken: 'abc.def.ghi', refreshToken: 'rt-1');
    final router = buildAppRouter(authSession: authSession);
    await tester.pumpWidget(_wrap(router));
    await tester.pumpAndSettle();
    expect(find.byType(DoorScreen), findsOneWidget);

    authSession.signOut();
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsWidgets);
  });

  testWidgets('an unauthenticated user can reach /create-account without being '
      'redirected to sign-in', (tester) async {
    final authSession = AuthSession();
    final router = buildAppRouter(authSession: authSession);
    router.go('/create-account');
    await tester.pumpWidget(_wrap(router));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsNWidgets(3));
  });
}
