/// Facts about any age-verification mechanism, rail-independent by design —
/// not artifacts of any one rail's API.
enum RailResult {
  approved,
  declined,
  expired,
  unsupportedIssuer,
  readFailed,
  cancelled,
}

/// The result of a single verification attempt. No name, no raw DOB, no
/// portrait, no document identifier — just enough for the door screen and
/// the backend event log (plus, as of the manager-dashboard work, a few
/// coarse demographic fields — see [sex]/[ageBand]/[homeCity]/[homeState]).
class VerificationOutcome {
  const VerificationOutcome({
    required this.eventId,
    required this.result,
    required this.occurredAt,
    required this.readLatency,
    this.ageAtLeast21,
    this.issuingJurisdiction,
    this.sex,
    this.ageBand,
    this.homeCity,
    this.homeState,
  });

  /// Client-generated, doubles as the server-side idempotency key.
  final String eventId;

  final RailResult result;

  /// Authoritative only when non-null — absent for outcomes where no
  /// credential was successfully read (e.g. [RailResult.readFailed]).
  final bool? ageAtLeast21;

  /// State only, e.g. "CA" — never a document number. Null when the rail
  /// never got far enough to learn it.
  final String? issuingJurisdiction;

  /// `M`/`F`/`X`. Same nullability rule as [ageAtLeast21]: present only
  /// when a credential was actually read and an age decision was made —
  /// not surfaced for [RailResult.expired]/`unsupportedIssuer`/etc., even
  /// though a rail might technically know it by then. Feeds the manager
  /// dashboard's demographic rollup — never shown on the door screen
  /// itself (see `door_screen.dart`/`outcome_card.dart`).
  final String? sex;

  /// A coarse bucket (e.g. `"25-34"`), not an exact age — the raw date of
  /// birth is never retained past computing this and [ageAtLeast21]. Same
  /// nullability rule as [ageAtLeast21].
  final String? ageBand;

  /// Home address city/state — independently nullable even when [sex]/
  /// [ageBand] are present, since this extraction can fail on its own.
  /// Not the issuing state ([issuingJurisdiction]): a card's holder may
  /// have moved since it was issued.
  final String? homeCity;
  final String? homeState;

  /// Device clock. Not fully trustworthy on its own — the server also
  /// records its own receive time.
  final DateTime occurredAt;

  final Duration readLatency;

  @override
  bool operator ==(Object other) =>
      other is VerificationOutcome &&
      other.eventId == eventId &&
      other.result == result &&
      other.ageAtLeast21 == ageAtLeast21 &&
      other.issuingJurisdiction == issuingJurisdiction &&
      other.sex == sex &&
      other.ageBand == ageBand &&
      other.homeCity == homeCity &&
      other.homeState == homeState &&
      other.occurredAt == occurredAt &&
      other.readLatency == readLatency;

  @override
  int get hashCode => Object.hash(
    eventId,
    result,
    ageAtLeast21,
    issuingJurisdiction,
    sex,
    ageBand,
    homeCity,
    homeState,
    occurredAt,
    readLatency,
  );

  @override
  String toString() =>
      'VerificationOutcome(eventId: $eventId, result: $result, '
      'ageAtLeast21: $ageAtLeast21, issuingJurisdiction: $issuingJurisdiction, '
      'sex: $sex, ageBand: $ageBand, homeCity: $homeCity, '
      'homeState: $homeState, occurredAt: $occurredAt, '
      'readLatency: $readLatency)';
}
