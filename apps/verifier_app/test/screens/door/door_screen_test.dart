import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:verifier_app/api/auth_session.dart';
import 'package:verifier_app/api/tapid_api_client.dart';
import 'package:verifier_app/rails/mock_rail.dart';
import 'package:verifier_app/rails/mock_scenario.dart';
import 'package:verifier_app/rails/verification_outcome.dart';
import 'package:verifier_app/rails/verification_rail.dart';
import 'package:verifier_app/screens/door/door_screen.dart';

Widget _wrap(
  VerificationRail rail, {
  TapidApiClient? apiClient,
  AuthSession? authSession,
}) {
  return MultiProvider(
    providers: [
      Provider<VerificationRail>.value(value: rail),
      // No backend/auth configured by default — DoorScreen must treat
      // this as a no-op, not a missing-provider crash.
      Provider<TapidApiClient?>.value(value: apiClient),
      ChangeNotifierProvider<AuthSession?>.value(value: authSession),
    ],
    child: const MaterialApp(home: DoorScreen()),
  );
}

void main() {
  testWidgets(
    'scanning starts automatically on mount, and next patron re-arms it '
    'for a second scan',
    (tester) async {
      final rail = MockRail();
      rail.enqueue(
        const MockScenario(
          result: RailResult.approved,
          ageAtLeast21: true,
          issuingJurisdiction: 'CA',
          latency: Duration.zero,
        ),
      );
      rail.enqueue(
        const MockScenario(
          result: RailResult.declined,
          ageAtLeast21: false,
          issuingJurisdiction: 'NY',
          latency: Duration.zero,
        ),
      );

      await tester.pumpWidget(_wrap(rail));
      await tester.pumpAndSettle();

      expect(find.text('Approved — 21 or older'), findsOneWidget);
      expect(find.text('Allow entry'), findsOneWidget);

      await tester.tap(find.text('Allow entry'));
      await tester.pump();

      expect(find.text('Allowed entry'), findsOneWidget);
      expect(find.text('Next patron'), findsOneWidget);

      await tester.tap(find.text('Next patron'));
      await tester.pumpAndSettle();

      // Proves "Next patron" genuinely re-armed the rail for a fresh
      // scan, rather than just resetting local UI state — the second
      // scripted scenario only shows up if beginVerification() was
      // actually called again.
      expect(find.text('Declined — under 21'), findsOneWidget);
    },
  );

  testWidgets('refuse flow records the chosen reason in the summary', (
    tester,
  ) async {
    final rail = MockRail();
    rail.enqueue(
      const MockScenario(
        result: RailResult.declined,
        ageAtLeast21: false,
        issuingJurisdiction: 'CA',
        latency: Duration.zero,
      ),
    );

    await tester.pumpWidget(_wrap(rail));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Refuse entry'));
    await tester.pump();
    await tester.tap(find.text('Underage'));
    await tester.pump();
    await tester.tap(find.text('Confirm refusal'));
    await tester.pump();

    expect(find.text('Refused entry — Underage'), findsOneWidget);
  });

  testWidgets('reports the decision to the API client when one is configured', (
    tester,
  ) async {
    http.Request? captured;
    final apiClient = TapidApiClient(
      baseUrl: Uri.parse('https://api.example.com'),
      getToken: () async => 'secret-token',
      httpClient: MockClient((request) async {
        captured = request;
        return http.Response('{"results":[{"status":"accepted"}]}', 200);
      }),
    );

    final rail = MockRail();
    rail.enqueue(
      const MockScenario(
        result: RailResult.approved,
        ageAtLeast21: true,
        issuingJurisdiction: 'CA',
        latency: Duration.zero,
      ),
    );

    await tester.pumpWidget(_wrap(rail, apiClient: apiClient));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Allow entry'));
    await tester.pumpAndSettle();

    expect(captured, isNotNull);
    expect(captured!.url.path, '/v1/events');
  });

  testWidgets('the venue-summary icon only appears when a backend is '
      'configured', (tester) async {
    await tester.pumpWidget(_wrap(MockRail()));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.bar_chart), findsNothing);
  });

  testWidgets('the venue-summary icon appears when a backend is configured', (
    tester,
  ) async {
    final apiClient = TapidApiClient(
      baseUrl: Uri.parse('https://api.example.com'),
      getToken: () async => 'secret-token',
      httpClient: MockClient((request) async {
        return http.Response('{"results":[]}', 200);
      }),
    );

    await tester.pumpWidget(_wrap(MockRail(), apiClient: apiClient));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.bar_chart), findsOneWidget);
  });

  testWidgets('the account icon only appears when auth exists at all', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(MockRail()));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.account_circle), findsNothing);
  });

  testWidgets('the account icon appears when auth exists', (tester) async {
    await tester.pumpWidget(_wrap(MockRail(), authSession: AuthSession()));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.account_circle), findsOneWidget);
  });

  testWidgets('a thrown error surfaces a retry screen instead of crashing', (
    tester,
  ) async {
    final rail = MockRail(); // nothing scripted, autoLoop false -> beginVerification() throws

    await tester.pumpWidget(_wrap(rail));
    await tester.pumpAndSettle();

    expect(find.textContaining('Verification failed'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);

    // Script a real scenario before retrying, proving Retry genuinely
    // re-calls the rail rather than just clearing the error state.
    rail.enqueue(
      const MockScenario(
        result: RailResult.approved,
        ageAtLeast21: true,
        issuingJurisdiction: 'CA',
        latency: Duration.zero,
      ),
    );

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('Approved — 21 or older'), findsOneWidget);
  });
}
