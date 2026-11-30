import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:verifier_app/api/tapid_api_client.dart';
import 'package:verifier_app/rails/verification_outcome.dart';
import 'package:verifier_app/screens/door/human_decision.dart';

final _outcome = VerificationOutcome(
  eventId: 'evt_01H8X',
  result: RailResult.approved,
  ageAtLeast21: true,
  issuingJurisdiction: 'CA',
  sex: 'F',
  ageBand: '25-34',
  homeCity: 'ELKHART',
  homeState: 'IN',
  occurredAt: DateTime.utc(2026, 7, 29, 4, 12, 33),
  readLatency: const Duration(milliseconds: 1800),
);

void main() {
  test('submitEvent POSTs the expected shape and headers', () async {
    http.Request? captured;
    final client = TapidApiClient(
      baseUrl: Uri.parse('https://api.example.com'),
      getToken: () async => 'secret-token',
      httpClient: MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode({
            'results': [
              {'eventId': 'evt_01H8X', 'status': 'accepted'},
            ],
          }),
          200,
        );
      }),
    );

    final accepted = await client.submitEvent(
      _outcome,
      decision: HumanDecision.allowed,
      reason: null,
      shiftId: 'sft_demo',
    );

    expect(accepted, isTrue);
    expect(captured, isNotNull);
    expect(captured!.method, 'POST');
    expect(captured!.url, Uri.parse('https://api.example.com/v1/events'));
    expect(captured!.headers['authorization'], 'Bearer secret-token');
    expect(captured!.headers['content-type'], 'application/json');

    final body = jsonDecode(captured!.body) as Map<String, dynamic>;
    final event = (body['events'] as List).single as Map<String, dynamic>;
    expect(event['eventId'], 'evt_01H8X');
    expect(event['railResult'], 'approved');
    expect(event['ageAtLeast21'], isTrue);
    expect(event['humanDecision'], 'allowed');
    expect(event['refusalReason'], isNull);
    expect(event['issuingJurisdiction'], 'CA');
    expect(event['sex'], 'F');
    expect(event['ageBand'], '25-34');
    expect(event['homeCity'], 'ELKHART');
    expect(event['homeState'], 'IN');
    expect(event['shiftId'], 'sft_demo');
    expect(event['readLatencyMs'], 1800);
    expect(event['syncedOffline'], isFalse);
  });

  test('demographic fields are included as null when the outcome never had '
      'them (e.g. expired/cancelled/readFailed)', () async {
    final outcomeWithoutDemographics = VerificationOutcome(
      eventId: 'evt_01H8Y',
      result: RailResult.expired,
      issuingJurisdiction: 'CA',
      occurredAt: DateTime.utc(2026, 7, 29, 4, 12, 33),
      readLatency: const Duration(milliseconds: 1200),
    );

    Map<String, dynamic>? captured;
    final client = TapidApiClient(
      baseUrl: Uri.parse('https://api.example.com'),
      getToken: () async => 'secret-token',
      httpClient: MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        captured = (body['events'] as List).single as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'results': [
              {'eventId': 'evt_01H8Y', 'status': 'accepted'},
            ],
          }),
          200,
        );
      }),
    );

    await client.submitEvent(
      outcomeWithoutDemographics,
      decision: HumanDecision.allowed,
      reason: null,
      shiftId: 'sft_demo',
    );

    expect(captured, isNotNull);
    expect(captured!['sex'], isNull);
    expect(captured!['ageBand'], isNull);
    expect(captured!['homeCity'], isNull);
    expect(captured!['homeState'], isNull);
  });

  test('a refusal reason is included when present', () async {
    final client = TapidApiClient(
      baseUrl: Uri.parse('https://api.example.com'),
      getToken: () async => 'secret-token',
      httpClient: MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final event = (body['events'] as List).single as Map<String, dynamic>;
        expect(event['humanDecision'], 'refused');
        expect(event['refusalReason'], 'underage');
        return http.Response(
          jsonEncode({
            'results': [
              {'eventId': 'evt_01H8X', 'status': 'accepted'},
            ],
          }),
          200,
        );
      }),
    );

    final accepted = await client.submitEvent(
      _outcome,
      decision: HumanDecision.refused,
      reason: RefusalReason.underage,
      shiftId: 'sft_demo',
    );

    expect(accepted, isTrue);
  });

  test('a duplicate result still counts as accepted', () async {
    final client = TapidApiClient(
      baseUrl: Uri.parse('https://api.example.com'),
      getToken: () async => 'secret-token',
      httpClient: MockClient(
        (request) async => http.Response(
          jsonEncode({
            'results': [
              {'eventId': 'evt_01H8X', 'status': 'duplicate'},
            ],
          }),
          200,
        ),
      ),
    );

    final accepted = await client.submitEvent(
      _outcome,
      decision: HumanDecision.allowed,
      reason: null,
      shiftId: 'sft_demo',
    );

    expect(accepted, isTrue);
  });

  test('a rejected result is reported as not accepted', () async {
    final client = TapidApiClient(
      baseUrl: Uri.parse('https://api.example.com'),
      getToken: () async => 'secret-token',
      httpClient: MockClient(
        (request) async => http.Response(
          jsonEncode({
            'results': [
              {'eventId': 'evt_01H8X', 'status': 'rejected'},
            ],
          }),
          200,
        ),
      ),
    );

    final accepted = await client.submitEvent(
      _outcome,
      decision: HumanDecision.allowed,
      reason: null,
      shiftId: 'sft_demo',
    );

    expect(accepted, isFalse);
  });

  test('a non-2xx response is reported as not accepted', () async {
    final client = TapidApiClient(
      baseUrl: Uri.parse('https://api.example.com'),
      getToken: () async => 'secret-token',
      httpClient: MockClient(
        (request) async => http.Response('unauthorized', 401),
      ),
    );

    final accepted = await client.submitEvent(
      _outcome,
      decision: HumanDecision.allowed,
      reason: null,
      shiftId: 'sft_demo',
    );

    expect(accepted, isFalse);
  });

  test('no available token (not signed in) is reported as not accepted, '
      'without attempting a network call', () async {
    var requested = false;
    final client = TapidApiClient(
      baseUrl: Uri.parse('https://api.example.com'),
      getToken: () async => null,
      httpClient: MockClient((request) async {
        requested = true;
        return http.Response('should not be called', 500);
      }),
    );

    final accepted = await client.submitEvent(
      _outcome,
      decision: HumanDecision.allowed,
      reason: null,
      shiftId: 'sft_demo',
    );

    expect(accepted, isFalse);
    expect(requested, isFalse);
  });

  test(
    'a thrown network error is reported as not accepted, not rethrown',
    () async {
      final client = TapidApiClient(
        baseUrl: Uri.parse('https://api.example.com'),
        getToken: () async => 'secret-token',
        httpClient: MockClient((request) async {
          throw const SocketExceptionStub();
        }),
      );

      final accepted = await client.submitEvent(
        _outcome,
        decision: HumanDecision.allowed,
        reason: null,
        shiftId: 'sft_demo',
      );

      expect(accepted, isFalse);
    },
  );

  group('fetchSummary', () {
    const summaryJson = {
      'venueId': 'v_savvio',
      'date': '2026-11-30',
      'totalEvents': 1,
      'byRailResult': {'approved': 1},
      'byHumanDecision': {'allowed': 1},
      'byAgeBand': {'25-34': 1},
      'bySex': {'F': 1},
      'byHomeState': {'IN': 1},
      'topHomeCities': [
        {'city': 'ELKHART', 'count': 1},
      ],
    };

    test('GETs /v1/summary with no date param when none is given', () async {
      http.Request? captured;
      final client = TapidApiClient(
        baseUrl: Uri.parse('https://api.example.com'),
        getToken: () async => 'secret-token',
        httpClient: MockClient((request) async {
          captured = request;
          return http.Response(jsonEncode(summaryJson), 200);
        }),
      );

      final summary = await client.fetchSummary();

      expect(summary, isNotNull);
      expect(captured!.method, 'GET');
      expect(captured!.url, Uri.parse('https://api.example.com/v1/summary'));
      expect(captured!.headers['authorization'], 'Bearer secret-token');
    });

    test('includes a YYYY-MM-DD date param when a date is given', () async {
      http.Request? captured;
      final client = TapidApiClient(
        baseUrl: Uri.parse('https://api.example.com'),
        getToken: () async => 'secret-token',
        httpClient: MockClient((request) async {
          captured = request;
          return http.Response(jsonEncode(summaryJson), 200);
        }),
      );

      await client.fetchSummary(date: DateTime.utc(2026, 1, 5));

      expect(captured!.url.queryParameters['date'], '2026-01-05');
    });

    test('parses a successful response into a VenueSummary', () async {
      final client = TapidApiClient(
        baseUrl: Uri.parse('https://api.example.com'),
        getToken: () async => 'secret-token',
        httpClient: MockClient(
          (request) async => http.Response(jsonEncode(summaryJson), 200),
        ),
      );

      final summary = await client.fetchSummary();

      expect(summary, isNotNull);
      expect(summary!.totalEvents, 1);
      expect(summary.bySex, {'F': 1});
      expect(summary.topHomeCities.single.city, 'ELKHART');
    });

    test(
      'returns null without a network call when there is no token',
      () async {
        var requested = false;
        final client = TapidApiClient(
          baseUrl: Uri.parse('https://api.example.com'),
          getToken: () async => null,
          httpClient: MockClient((request) async {
            requested = true;
            return http.Response('should not be called', 500);
          }),
        );

        expect(await client.fetchSummary(), isNull);
        expect(requested, isFalse);
      },
    );

    test('returns null on a non-2xx response', () async {
      final client = TapidApiClient(
        baseUrl: Uri.parse('https://api.example.com'),
        getToken: () async => 'secret-token',
        httpClient: MockClient(
          (request) async => http.Response('forbidden', 403),
        ),
      );

      expect(await client.fetchSummary(), isNull);
    });

    test('returns null rather than throwing on a network error', () async {
      final client = TapidApiClient(
        baseUrl: Uri.parse('https://api.example.com'),
        getToken: () async => 'secret-token',
        httpClient: MockClient((request) async {
          throw const SocketExceptionStub();
        }),
      );

      expect(await client.fetchSummary(), isNull);
    });
  });
}

/// A throwaway stand-in for `dart:io`'s `SocketException` — avoids pulling
/// in `dart:io` just to prove `submitEvent` swallows arbitrary exceptions.
class SocketExceptionStub implements Exception {
  const SocketExceptionStub();
}
