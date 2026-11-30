import 'dart:collection';

import 'package:flutter_test/flutter_test.dart';
import 'package:verifier_app/rails/pdf417_rail.dart';
import 'package:verifier_app/rails/verification_outcome.dart';

import '../support/verification_rail_contract.dart';
import '../support/verification_rail_harness.dart';
import '../support/verification_rail_scenario.dart' as contract;

/// Fixed so age-at-21 math is deterministic, independent of the day the
/// test actually runs.
final _fixedNow = DateTime.utc(2026, 1, 1);

String _rawFor({
  required String iin,
  String? dob,
  String? expiration,
  String? sex,
  String? homeCity,
  String? homeState,
}) {
  final buffer = StringBuffer('@\n\x1e\rANSI ${iin}0902DL00410278ZV03190008DL');
  if (dob != null) buffer.write('DBB$dob');
  if (expiration != null) buffer.write('DBA$expiration');
  if (sex != null) buffer.write('\nDBC$sex');
  if (homeCity != null) buffer.write('\nDAI$homeCity');
  if (homeState != null) buffer.write('\nDAJ$homeState');
  return buffer.toString();
}

/// Scripts [Pdf417Rail] by queuing raw barcode payloads (or `null`, for a
/// cancelled scan) that produce each [contract.VerificationRailScenario]'s
/// outcome once decoded — the barcode-rail analogue of how
/// `_MockRailHarness` scripts `MockRail` directly.
class _Pdf417RailHarness implements VerificationRailTestHarness {
  _Pdf417RailHarness() {
    rail = Pdf417Rail(scan: () => _queue.removeFirst()(), now: () => _fixedNow);
  }

  @override
  late final Pdf417Rail rail;

  final Queue<Future<String?> Function()> _queue = Queue();

  @override
  Future<void> scriptNext(contract.VerificationRailScenario scenario) async {
    _queue.add(() => _produce(scenario));
  }

  Future<String?> _produce(contract.VerificationRailScenario scenario) async {
    await Future<void>.delayed(scenario.latency);
    return switch (scenario.result) {
      RailResult.cancelled => null,
      RailResult.readFailed => 'not a barcode at all',
      RailResult.unsupportedIssuer => _rawFor(iin: '636012'), // Ontario
      RailResult.expired => _rawFor(
        iin: '636014',
        dob: '01011970',
        expiration: '01012020', // before _fixedNow
      ),
      RailResult.approved => _rawFor(
        iin: '636014',
        dob: '01011990', // 36 as of _fixedNow
        expiration: '01012030',
      ),
      RailResult.declined => _rawFor(
        iin: '636014',
        dob: '01012010', // 16 as of _fixedNow
        expiration: '01012030',
      ),
    };
  }
}

void main() {
  runVerificationRailContractTests(() => _Pdf417RailHarness());

  /// Not part of the shared contract (see the plan doc for why) —
  /// sex/ageBand/homeCity/homeState are rail-specific extras, not a
  /// requirement every `VerificationRail` must satisfy.
  group('demographic fields (Pdf417Rail-specific, not contract-required)', () {
    Pdf417Rail railFor(String raw) =>
        Pdf417Rail(scan: () async => raw, now: () => _fixedNow);

    test(
      'an approved outcome carries sex/ageBand/homeCity/homeState',
      () async {
        final rail = railFor(
          _rawFor(
            iin: '636037',
            dob: '01011990', // 36 as of _fixedNow -> "35-44"
            expiration: '01012030',
            sex: '2',
            homeCity: 'ELKHART',
            homeState: 'IN',
          ),
        );

        final outcome = await rail.beginVerification();

        expect(outcome.result, RailResult.approved);
        expect(outcome.sex, 'F');
        expect(outcome.ageBand, '35-44');
        expect(outcome.homeCity, 'ELKHART');
        expect(outcome.homeState, 'IN');
      },
    );

    test('age bands land in the right bucket at each boundary', () async {
      final cases = {
        '01011970': '55-64', // 56
        '01012010': '<21', // 16
        '01012000': '25-34', // 26
      };

      for (final entry in cases.entries) {
        final rail = railFor(
          _rawFor(iin: '636014', dob: entry.key, expiration: '01012030'),
        );
        final outcome = await rail.beginVerification();
        expect(outcome.ageBand, entry.value, reason: entry.key);
      }
    });

    test('sex/ageBand/homeCity/homeState are null for every outcome other '
        'than approved/declined', () async {
      final expired = await railFor(
        _rawFor(iin: '636014', dob: '01011970', expiration: '01012020'),
      ).beginVerification();
      expect(expired.result, RailResult.expired);
      expect(expired.sex, isNull);
      expect(expired.ageBand, isNull);
      expect(expired.homeCity, isNull);
      expect(expired.homeState, isNull);

      final unsupported = await railFor(_rawFor(iin: '636012'))
          .beginVerification();
      expect(unsupported.result, RailResult.unsupportedIssuer);
      expect(unsupported.sex, isNull);
      expect(unsupported.ageBand, isNull);

      final readFailed = await Pdf417Rail(
        scan: () async => 'not a barcode at all',
        now: () => _fixedNow,
      ).beginVerification();
      expect(readFailed.result, RailResult.readFailed);
      expect(readFailed.sex, isNull);

      final cancelled = await Pdf417Rail(
        scan: () async => null,
        now: () => _fixedNow,
      ).beginVerification();
      expect(cancelled.result, RailResult.cancelled);
      expect(cancelled.sex, isNull);
    });
  });
}
