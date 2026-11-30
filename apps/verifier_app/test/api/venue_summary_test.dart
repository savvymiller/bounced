import 'package:flutter_test/flutter_test.dart';
import 'package:verifier_app/api/venue_summary.dart';

void main() {
  test('VenueSummary.fromJson parses every field', () {
    final summary = VenueSummary.fromJson({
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
    });

    expect(summary.venueId, 'v_savvio');
    expect(summary.date, '2026-11-30');
    expect(summary.totalEvents, 4);
    expect(summary.byRailResult, {'approved': 3, 'cancelled': 1});
    expect(summary.byHumanDecision, {'allowed': 3, 'refused': 1});
    expect(summary.byAgeBand, {'25-34': 1});
    expect(summary.bySex, {'F': 1});
    expect(summary.byHomeState, {'IN': 1});
    expect(summary.topHomeCities, hasLength(1));
    expect(summary.topHomeCities.single.city, 'ELKHART');
    expect(summary.topHomeCities.single.count, 1);
  });

  test('VenueSummary.fromJson handles an all-empty (zero-event) response', () {
    final summary = VenueSummary.fromJson({
      'venueId': 'v_savvio',
      'date': '2020-01-01',
      'totalEvents': 0,
      'byRailResult': <String, dynamic>{},
      'byHumanDecision': <String, dynamic>{},
      'byAgeBand': <String, dynamic>{},
      'bySex': <String, dynamic>{},
      'byHomeState': <String, dynamic>{},
      'topHomeCities': <dynamic>[],
    });

    expect(summary.totalEvents, 0);
    expect(summary.byRailResult, isEmpty);
    expect(summary.topHomeCities, isEmpty);
  });
}
