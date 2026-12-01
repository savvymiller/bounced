import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:verifier_app/api/auth_session.dart';
import 'package:verifier_app/api/tapid_api_client.dart';
import 'package:verifier_app/api/token_store.dart';
import 'package:verifier_app/app/app_shell.dart';
import 'package:verifier_app/rails/mock_rail.dart';
import 'package:verifier_app/rails/verification_rail.dart';
import 'package:verifier_app/screens/auth/account_screen.dart';
import 'package:verifier_app/screens/dashboard/dashboard_screen.dart';
import 'package:verifier_app/screens/door/door_screen.dart';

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
  testWidgets('renders the door screen and makes the rail available via DI', (
    tester,
  ) async {
    final rail = MockRail();

    await tester.pumpWidget(AppShell(rail: rail));
    await tester.pumpAndSettle();

    expect(find.byType(DoorScreen), findsOneWidget);

    final context = tester.element(find.byType(DoorScreen));
    expect(Provider.of<VerificationRail>(context, listen: false), same(rail));
  });

  testWidgets(
    'tapping the venue-summary icon navigates to a dashboard rendering '
    'real fetched data',
    (tester) async {
      final authSession = AuthSession()
        ..signIn(idToken: 'id-token', refreshToken: 'rt-1');
      final apiClient = TapidApiClient(
        baseUrl: Uri.parse('https://api.example.com'),
        getToken: () async => authSession.idToken,
        httpClient: MockClient(
          (request) async => http.Response(
            '{"venueId":"v_savvio","date":"2026-11-30","totalEvents":2,'
            '"byRailResult":{"approved":2},"byHumanDecision":{"allowed":2},'
            '"byAgeBand":{},"bySex":{},"byHomeState":{},"topHomeCities":[]}',
            200,
          ),
        ),
      );

      await tester.pumpWidget(
        AppShell(
          rail: MockRail(),
          apiClient: apiClient,
          authSession: authSession,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.bar_chart), findsOneWidget);

      await tester.tap(find.byIcon(Icons.bar_chart));
      await tester.pumpAndSettle();

      expect(find.byType(DashboardScreen), findsOneWidget);
      expect(find.text('2 scans'), findsOneWidget);
      expect(find.text('approved: 2'), findsOneWidget);
    },
  );

  testWidgets(
    'tapping the account icon navigates to the account screen, and signing '
    'out from there sends the user back to sign-in',
    (tester) async {
      final authSession = AuthSession()
        ..signIn(idToken: 'id-token', refreshToken: 'rt-1');

      await tester.pumpWidget(
        AppShell(rail: MockRail(), authSession: authSession),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.account_circle), findsOneWidget);

      await tester.tap(find.byIcon(Icons.account_circle));
      await tester.pumpAndSettle();

      expect(find.byType(AccountScreen), findsOneWidget);

      await tester.tap(find.widgetWithText(ElevatedButton, 'Sign out'));
      await tester.pumpAndSettle();

      expect(authSession.isSignedIn, isFalse);
      expect(find.byType(TextField), findsWidgets);
    },
  );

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

      await tester.pumpWidget(
        AppShell(rail: MockRail(), authSession: authSession),
      );
      await tester.pump();

      expect(authSession.isRestoring, isTrue);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byType(DoorScreen), findsNothing);
      expect(find.byType(TextField), findsNothing);

      pending.complete(null);
      await restoreFuture;
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsWidgets);
    },
  );
}
