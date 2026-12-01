import 'package:flutter_test/flutter_test.dart';
import 'package:verifier_app/api/venue_slug.dart';

void main() {
  test('lowercases and replaces spaces with underscores', () {
    expect(venueSlugFor("Joe's Bar"), 'joe_s_bar');
  });

  test('collapses runs of punctuation into a single underscore', () {
    expect(venueSlugFor('The  Blue---Note!!'), 'the_blue_note');
  });

  test('strips leading and trailing underscores', () {
    expect(venueSlugFor('--Rooftop--'), 'rooftop');
  });

  test('two signups with the identical venue name produce the same slug', () {
    expect(venueSlugFor('The Alibi Room'), venueSlugFor('the alibi room'));
  });

  test('falls back to "venue" when nothing alphanumeric survives', () {
    expect(venueSlugFor('!!!'), 'venue');
    expect(venueSlugFor('   '), 'venue');
  });

  test('clamps to 64 characters', () {
    final longName = 'a' * 100;
    expect(venueSlugFor(longName).length, 64);
  });
}
