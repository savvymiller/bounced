import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:verifier_app/api/tapid_api_client.dart';
import 'package:verifier_app/screens/dashboard/dashboard_screen.dart';

Widget _wrap(TapidApiClient? apiClient) {
  return MultiProvider(
    providers: [Provider<TapidApiClient?>.value(value: apiClient)],
    child: const MaterialApp(home: DashboardScreen()),
  );
}

void main() {
  testWidgets('renders the fetched summary counts', (tester) async {
    final apiClient = TapidApiClient(
      baseUrl: Uri.parse('https://api.example.com'),
      getToken: () async => 'secret-token',
      httpClient: MockClient(
        (request) async => http.Response(
          jsonEncode({
            'venueId': 'v_savvio',
            'date': '2026-11-30',
            'totalEvents': 4,
            'byRailResult': {'approved': 3, 'cancelled': 1},
            'byHumanDecision': {'allowed': 3, 'refused': 1},
            'byAgeBand': {'25-34': 1},
            'bySex': {'F': 1},
            'byHomeState': {'IN': 1},
            'topHomeCities': [
              {'city': 'ELKHART', 'count': 1},
            ],
          }),
          200,
        ),
      ),
    );

    await tester.pumpWidget(_wrap(apiClient));
    await tester.pumpAndSettle();

    expect(find.text('2026-11-30'), findsOneWidget);
    expect(find.text('4 scans'), findsOneWidget);
    expect(find.text('approved: 3'), findsOneWidget);
    expect(find.text('cancelled: 1'), findsOneWidget);
    expect(find.text('allowed: 3'), findsOneWidget);
    expect(find.text('25-34: 1'), findsOneWidget);
    expect(find.text('F: 1'), findsOneWidget);
    expect(find.text('IN: 1'), findsOneWidget);
    expect(find.text('ELKHART: 1'), findsOneWidget);
  });

  testWidgets('shows a retry option when the fetch fails', (tester) async {
    final apiClient = TapidApiClient(
      baseUrl: Uri.parse('https://api.example.com'),
      getToken: () async => 'secret-token',
      httpClient: MockClient(
        (request) async => http.Response('forbidden', 403),
      ),
    );

    await tester.pumpWidget(_wrap(apiClient));
    await tester.pumpAndSettle();

    expect(find.text('Could not load the summary.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('shows a retry option when no backend is configured at all', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(null));
    await tester.pumpAndSettle();

    expect(find.text('Could not load the summary.'), findsOneWidget);
  });
}
