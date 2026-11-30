import 'dart:convert';

import 'package:http/http.dart' as http;

import '../rails/verification_outcome.dart';
import '../screens/door/human_decision.dart';
import 'venue_summary.dart';

/// Reports a verification outcome and the attendant's decision to the demo
/// backend's `POST /v1/events` (services/api/lambda/handler.js), including
/// [VerificationOutcome]'s demographic fields (`sex`/`ageBand`/`homeCity`/
/// `homeState`) feeding the manager dashboard — null for any outcome that
/// never had them in the first place.
/// Bearer-auth with a real, per-user Cognito ID token (see
/// `AuthSession`/`CognitoAuthClient`) — [getToken] is read fresh on every
/// call rather than captured once at construction, since a signed-in
/// session's token can change (sign-out, re-sign-in) over the client's
/// lifetime.
///
/// Fire-and-forget by design: [submitEvent] swallows network/HTTP errors and
/// returns a bool rather than throwing, so a dropped connection never blocks
/// the door screen. This is not the real offline-outbox system described in
/// the project's earlier design docs — just enough to prove outcomes make it
/// to DynamoDB in a demo.
class TapidApiClient {
  TapidApiClient({
    required Uri baseUrl,
    required Future<String?> Function() getToken,
    http.Client? httpClient,
  }) : _eventsUrl = baseUrl.resolve('/v1/events'),
       _summaryUrl = baseUrl.resolve('/v1/summary'),
       _tokenProvider = getToken,
       _client = httpClient ?? http.Client();

  final Uri _eventsUrl;
  final Uri _summaryUrl;
  final Future<String?> Function() _tokenProvider;
  final http.Client _client;

  /// Posts one event. Returns true if the server accepted or recognized it
  /// as a duplicate (both are success from the caller's point of view —
  /// idempotent retries are expected); false on any network error, non-2xx
  /// response, or a server-side `rejected` result.
  Future<bool> submitEvent(
    VerificationOutcome outcome, {
    required HumanDecision decision,
    RefusalReason? reason,
    required String shiftId,
  }) async {
    final token = await _tokenProvider();
    if (token == null) return false;

    final body = jsonEncode({
      'events': [
        {
          'eventId': outcome.eventId,
          'railResult': outcome.result.name,
          'ageAtLeast21': outcome.ageAtLeast21,
          'humanDecision': decision.name,
          'refusalReason': reason?.name,
          'issuingJurisdiction': outcome.issuingJurisdiction,
          'sex': outcome.sex,
          'ageBand': outcome.ageBand,
          'homeCity': outcome.homeCity,
          'homeState': outcome.homeState,
          'occurredAt': outcome.occurredAt.toIso8601String(),
          'shiftId': shiftId,
          'readLatencyMs': outcome.readLatency.inMilliseconds,
          'syncedOffline': false,
        },
      ],
    });

    try {
      final response = await _client.post(
        _eventsUrl,
        headers: {
          'content-type': 'application/json',
          'authorization': 'Bearer $token',
        },
        body: body,
      );

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return false;
      }

      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final results = decoded['results'] as List<dynamic>?;
      if (results == null || results.isEmpty) return false;
      final status = (results.first as Map<String, dynamic>)['status'];
      return status == 'accepted' || status == 'duplicate';
    } catch (_) {
      return false;
    }
  }

  /// Fetches the demographic rollup for [date] (defaults to today, UTC —
  /// matches how the backend slices `occurredAt` into a day), scoped to
  /// the signed-in user's own venue server-side. Returns null on any
  /// failure (no token, network error, non-2xx, unparseable body) rather
  /// than throwing — the dashboard screen shows an error state either way.
  Future<VenueSummary?> fetchSummary({DateTime? date}) async {
    final token = await _tokenProvider();
    if (token == null) return null;

    final uri = date == null
        ? _summaryUrl
        : _summaryUrl.replace(queryParameters: {'date': _isoDate(date)});

    try {
      final response = await _client.get(
        uri,
        headers: {'authorization': 'Bearer $token'},
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return null;
      }
      return VenueSummary.fromJson(
        jsonDecode(response.body) as Map<String, dynamic>,
      );
    } catch (_) {
      return null;
    }
  }

  void close() => _client.close();
}

String _isoDate(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}
