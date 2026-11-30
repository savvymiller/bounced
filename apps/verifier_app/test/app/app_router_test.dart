import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:verifier_app/api/auth_session.dart';
import 'package:verifier_app/api/token_store.dart';
import 'package:verifier_app/app/app_router.dart';

/// A [SecureTokenStore] whose [read] hangs until the test resolves
/// [pending] — lets a test observe the brief window where [AuthSession]
/// is mid-[AuthSession.restore].
class _PausableTokenStore implements SecureTokenStore {
  _PausableTokenStore(this.pending);
  final Future<StoredTokens?> pending;

  @override
  Future<StoredTokens?> read() => pending;

  @override
  Future<void> save({required String idToken, required String refreshToken}) =>
      Future.value();

  @override
  Future<void> clear() => Future.value();
}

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

  testWidgets(
    'while restoring a persisted session, the splash screen shows instead '
    'of sign-in or the door screen',
    (tester) async {
      final pending = Completer<StoredTokens?>();
      final authSession = AuthSession(
        tokenStore: _PausableTokenStore(pending.future),
      );
      final restoreFuture = authSession.restore(
        refreshIdToken: (_) async => 'unused',
      );

      final router = buildAppRouter(authSession: authSession);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pump();

      expect(authSession.isRestoring, isTrue);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Scan ID'), findsNothing);
      expect(find.byType(TextField), findsNothing);

      pending.complete(null);
      await restoreFuture;
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsWidgets);
    },
  );
}
