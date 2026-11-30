/// Parsed response of `GET /v1/summary` — one day's demographic rollup for
/// the signed-in user's own venue (server-enforced, see
/// `services/api/lambda/handler.js`'s `handleSummary`). Counts only; the
/// backend never returns raw per-patron records.
class VenueSummary {
  const VenueSummary({
    required this.venueId,
    required this.date,
    required this.totalEvents,
    required this.byRailResult,
    required this.byHumanDecision,
    required this.byAgeBand,
    required this.bySex,
    required this.byHomeState,
    required this.topHomeCities,
  });

  final String venueId;
  final String date;
  final int totalEvents;
  final Map<String, int> byRailResult;
  final Map<String, int> byHumanDecision;
  final Map<String, int> byAgeBand;
  final Map<String, int> bySex;
  final Map<String, int> byHomeState;
  final List<CityCount> topHomeCities;

  factory VenueSummary.fromJson(Map<String, dynamic> json) {
    Map<String, int> counts(String key) => (json[key] as Map<String, dynamic>)
        .map((k, v) => MapEntry(k, v as int));

    return VenueSummary(
      venueId: json['venueId'] as String,
      date: json['date'] as String,
      totalEvents: json['totalEvents'] as int,
      byRailResult: counts('byRailResult'),
      byHumanDecision: counts('byHumanDecision'),
      byAgeBand: counts('byAgeBand'),
      bySex: counts('bySex'),
      byHomeState: counts('byHomeState'),
      topHomeCities: (json['topHomeCities'] as List<dynamic>)
          .map((e) => CityCount.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class CityCount {
  const CityCount({required this.city, required this.count});

  final String city;
  final int count;

  factory CityCount.fromJson(Map<String, dynamic> json) =>
      CityCount(city: json['city'] as String, count: json['count'] as int);
}
