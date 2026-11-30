import 'package:flutter_test/flutter_test.dart';
import 'package:verifier_app/rails/aamva.dart';

/// Builds a raw AAMVA-ish payload good enough to exercise [parseAamva] —
/// real decoders care about more header bytes than this, but [parseAamva]
/// only looks for the ANSI/IIN marker and a handful of element codes, so
/// that's all this needs to provide. [sex]/[homeCity]/[homeState] are put
/// on their own lines, matching real AAMVA payloads (confirmed from an
/// actual scan): fields are newline-separated, which is why
/// `aamva.dart`'s sex/city/state regexes are line-anchored.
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

void main() {
  group('parseAamva', () {
    test('decodes a supported state with DOB and expiration', () {
      final result = parseAamva(
        _rawFor(iin: '636014', dob: '05151990', expiration: '05152030'),
      );

      expect(result, isA<AamvaParsed>());
      final parsed = result as AamvaParsed;
      expect(parsed.jurisdiction, 'CA');
      expect(parsed.dateOfBirth, DateTime.utc(1990, 5, 15));
      expect(parsed.expiration, DateTime.utc(2030, 5, 15));
    });

    test('recognizes every curated supported IIN', () {
      for (final entry in supportedIins.entries) {
        final result = parseAamva(
          _rawFor(iin: entry.key, dob: '01011990', expiration: '01012030'),
        );
        expect(result, isA<AamvaParsed>(), reason: entry.value);
        expect((result as AamvaParsed).jurisdiction, entry.value);
      }
    });

    test('an IIN outside the supported set is unsupportedIssuer, with the '
        'jurisdiction filled in when it happens to be a known one', () {
      final result = parseAamva(
        _rawFor(iin: '636012', dob: '01011990', expiration: '01012030'),
      );

      expect(result, isA<AamvaUnsupportedIssuer>());
      expect((result as AamvaUnsupportedIssuer).jurisdiction, 'ON');
    });

    test('recognizes every curated known-unsupported IIN', () {
      for (final entry in knownUnsupportedIins.entries) {
        final result = parseAamva(
          _rawFor(iin: entry.key, dob: '01011990', expiration: '01012030'),
        );
        expect(result, isA<AamvaUnsupportedIssuer>(), reason: entry.value);
        expect((result as AamvaUnsupportedIssuer).jurisdiction, entry.value);
      }
    });

    test('a wholly unknown IIN is unsupportedIssuer with no jurisdiction', () {
      final result = parseAamva(
        _rawFor(iin: '999999', dob: '01011990', expiration: '01012030'),
      );

      expect(result, isA<AamvaUnsupportedIssuer>());
      expect((result as AamvaUnsupportedIssuer).jurisdiction, isNull);
    });

    test('missing the ANSI/IIN marker entirely is malformed', () {
      expect(parseAamva('not a barcode at all'), isA<AamvaMalformed>());
    });

    test('a supported issuer missing DOB is malformed', () {
      final result = parseAamva(_rawFor(iin: '636014', expiration: '01012030'));
      expect(result, isA<AamvaMalformed>());
    });

    test('a supported issuer missing expiration is malformed', () {
      final result = parseAamva(_rawFor(iin: '636014', dob: '01011990'));
      expect(result, isA<AamvaMalformed>());
    });

    test('an unparseable date is malformed', () {
      final result = parseAamva(
        _rawFor(iin: '636014', dob: '13991990', expiration: '01012030'),
      );
      expect(result, isA<AamvaMalformed>());
    });

    test('sex code 1 maps to M, code 2 maps to F', () {
      final male = parseAamva(
        _rawFor(
          iin: '636014',
          dob: '01011990',
          expiration: '01012030',
          sex: '1',
        ),
      );
      expect((male as AamvaParsed).sex, 'M');

      final female = parseAamva(
        _rawFor(
          iin: '636014',
          dob: '01011990',
          expiration: '01012030',
          sex: '2',
        ),
      );
      expect((female as AamvaParsed).sex, 'F');
    });

    test('an unrecognized sex code, or a missing one, defaults to X rather '
        'than failing the parse', () {
      final unspecified = parseAamva(
        _rawFor(
          iin: '636014',
          dob: '01011990',
          expiration: '01012030',
          sex: '9',
        ),
      );
      expect((unspecified as AamvaParsed).sex, 'X');

      final missing = parseAamva(
        _rawFor(iin: '636014', dob: '01011990', expiration: '01012030'),
      );
      expect((missing as AamvaParsed).sex, 'X');
    });

    test('home city/state are extracted when present', () {
      final result = parseAamva(
        _rawFor(
          iin: '636037',
          dob: '01011990',
          expiration: '01012030',
          homeCity: 'ELKHART',
          homeState: 'IN',
        ),
      );

      final parsed = result as AamvaParsed;
      expect(parsed.homeCity, 'ELKHART');
      expect(parsed.homeState, 'IN');
    });

    test('home city/state are independently null when absent', () {
      final result = parseAamva(
        _rawFor(iin: '636014', dob: '01011990', expiration: '01012030'),
      );

      final parsed = result as AamvaParsed;
      expect(parsed.homeCity, isNull);
      expect(parsed.homeState, isNull);
    });
  });
}
