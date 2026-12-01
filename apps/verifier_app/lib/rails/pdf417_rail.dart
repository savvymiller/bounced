import 'package:mobile_scanner/mobile_scanner.dart';

import 'aamva.dart';
import 'verification_outcome.dart';
import 'verification_rail.dart';

/// Reads the PDF417 barcode on the back of a physical ID via the device
/// camera. No Apple entitlement required, unlike the ProximityReader-based
/// rail this replaced before it was ever built.
///
/// Mirrors [MockRail]'s shape: [scan] and [now] are injectable so the
/// decision logic (age math, expiration, issuer support) is fully
/// unit-testable against the shared contract suite without a camera —
/// `test/rails/pdf417_rail_test.dart` does exactly that. [Pdf417Rail.live]
/// wires the real camera for production.
class Pdf417Rail implements VerificationRail {
  Pdf417Rail({
    required Future<String?> Function() scan,
    DateTime Function() now = DateTime.now,
  }) : _performScan = scan,
       _clock = now;

  /// Consumes [controller]'s detection stream rather than starting/stopping
  /// the camera itself — [controller] is owned and rendered by whatever
  /// embeds the live preview (`DoorScreen`), so the camera is already
  /// running continuously by the time any given [beginVerification] call
  /// starts waiting for the next barcode.
  factory Pdf417Rail.live({required MobileScannerController controller}) {
    return Pdf417Rail(scan: () => _nextBarcode(controller));
  }

  static Future<String?> _nextBarcode(
    MobileScannerController controller,
  ) async {
    final capture = await controller.barcodes.firstWhere(
      (capture) => capture.barcodes.any((b) => b.rawValue != null),
    );
    return capture.barcodes.firstWhere((b) => b.rawValue != null).rawValue;
  }

  final Future<String?> Function() _performScan;
  final DateTime Function() _clock;
  int _counter = 0;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<VerificationOutcome> beginVerification() async {
    final started = DateTime.now();
    final raw = await _performScan();
    final readLatency = DateTime.now().difference(started);
    final eventId =
        'pdf417_${DateTime.now().microsecondsSinceEpoch}_${_counter++}';
    final occurredAt = _clock().toUtc();

    if (raw == null) {
      return VerificationOutcome(
        eventId: eventId,
        result: RailResult.cancelled,
        occurredAt: occurredAt,
        readLatency: readLatency,
      );
    }

    return switch (parseAamva(raw)) {
      AamvaMalformed() => VerificationOutcome(
        eventId: eventId,
        result: RailResult.readFailed,
        occurredAt: occurredAt,
        readLatency: readLatency,
      ),
      AamvaUnsupportedIssuer(jurisdiction: final jurisdiction) =>
        VerificationOutcome(
          eventId: eventId,
          result: RailResult.unsupportedIssuer,
          issuingJurisdiction: jurisdiction,
          occurredAt: occurredAt,
          readLatency: readLatency,
        ),
      AamvaParsed(
        expiration: final expiration,
        dateOfBirth: final dob,
        jurisdiction: final jurisdiction,
        sex: final sex,
        homeCity: final homeCity,
        homeState: final homeState,
      ) =>
        _decide(
          expiration: expiration,
          dob: dob,
          jurisdiction: jurisdiction,
          sex: sex,
          homeCity: homeCity,
          homeState: homeState,
          eventId: eventId,
          occurredAt: occurredAt,
          readLatency: readLatency,
        ),
    };
  }

  VerificationOutcome _decide({
    required DateTime expiration,
    required DateTime dob,
    required String jurisdiction,
    required String sex,
    required String? homeCity,
    required String? homeState,
    required String eventId,
    required DateTime occurredAt,
    required Duration readLatency,
  }) {
    final now = _clock();
    if (expiration.isBefore(now)) {
      return VerificationOutcome(
        eventId: eventId,
        result: RailResult.expired,
        issuingJurisdiction: jurisdiction,
        occurredAt: occurredAt,
        readLatency: readLatency,
      );
    }

    final age = _ageInYears(dob, now);
    final ageAtLeast21 = age >= 21;
    return VerificationOutcome(
      eventId: eventId,
      result: ageAtLeast21 ? RailResult.approved : RailResult.declined,
      ageAtLeast21: ageAtLeast21,
      issuingJurisdiction: jurisdiction,
      sex: sex,
      ageBand: _ageBand(age),
      homeCity: homeCity,
      homeState: homeState,
      occurredAt: occurredAt,
      readLatency: readLatency,
    );
  }
}

int _ageInYears(DateTime dob, DateTime now) {
  var age = now.year - dob.year;
  final hadBirthdayThisYear =
      now.month > dob.month || (now.month == dob.month && now.day >= dob.day);
  if (!hadBirthdayThisYear) age--;
  return age;
}

/// A coarse bucket, not the exact age — see [VerificationOutcome.ageBand].
String _ageBand(int age) => switch (age) {
  < 21 => '<21',
  >= 21 && < 25 => '21-24',
  >= 25 && < 35 => '25-34',
  >= 35 && < 45 => '35-44',
  >= 45 && < 55 => '45-54',
  >= 55 && < 65 => '55-64',
  _ => '65+',
};
