import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/features/finance/domain/merchant_name.dart';

KnownMerchant _typed(String s) => (location: s, fromWallet: false);
KnownMerchant _wallet(String s) => (location: s, fromWallet: true);

void main() {
  group('cleanMerchant', () {
    const cases = {
      'SQ *CH-SEVEN LEAVES CAFE': 'Seven Leaves Cafe',
      'SQU*Blue Bottle': 'Blue Bottle',
      'TST* Night Owl': 'Night Owl',
      'TST-Night Owl': 'Night Owl',
      'SP * Allbirds': 'Allbirds',
      'PY *Deli': 'Deli',
      'PP*STEAM': 'Steam',
      'PAYPAL *SPOTIFY': 'Spotify',
      'CLV*Pho 79': 'Pho 79',
      'SP Coffee': 'SP Coffee',
      'Square One': 'Square One',
      'CH-Cheese': 'CH-Cheese',
      'Target #1234': 'Target',
      'TARGET STORE 00123': 'Target',
      '7-ELEVEN': '7-Eleven',
      '7-Eleven': '7-Eleven',
      'Studio 54': 'Studio 54',
      'Pier 39': 'Pier 39',
      'CVS': 'CVS',
      'KFC BBQ': 'KFC BBQ',
      "JOE'S GYM": "Joe's Gym",
      "O'BRIEN PUB": "O'Brien Pub",
      'iHOP': 'iHOP',
      '  SQ *  ': 'SQ *',
      '#1234': '#1234',
    };
    for (final MapEntry(key: raw, value: clean) in cases.entries) {
      test('"$raw"', () => expect(cleanMerchant(raw), clean));
    }
  });

  group('matchKnownMerchant', () {
    String? match(String name, List<KnownMerchant> known) =>
        matchKnownMerchant(name, known);

    test('ignores case, punctuation and apostrophes', () {
      expect(match('Joes Diner', [_typed("Joe's Diner")]), "Joe's Diner");
      expect(match('7 Eleven', [_typed('7-Eleven')]), '7-Eleven');
    });

    test('allows generic words on either side', () {
      expect(
        match('Seven Leaves Cafe', [_typed('Seven Leaves')]),
        'Seven Leaves',
      );
      expect(
        match('Seven Leaves', [_typed('Seven Leaves Cafe')]),
        'Seven Leaves Cafe',
      );
    });

    test('keeps different places apart', () {
      expect(match('Uber Eats', [_typed('Uber')]), isNull);
      expect(match('Uber', [_typed('Uber Eats')]), isNull);
      expect(match('Target Optical', [_typed('Target')]), isNull);
      expect(match('Coffee House', [_typed('Coffee')]), isNull);
      expect(match('Coffee', [_typed('Coffee House')]), isNull);
      expect(match('Deli', const []), isNull);
    });

    test('keeps a typed name as typed', () {
      expect(match('Ikea', [_typed('IKEA')]), 'IKEA');
    });

    test('an old raw entry comes back cleaned', () {
      expect(
        match('Seven Leaves Cafe', [_wallet('SQ *CH-SEVEN LEAVES CAFE')]),
        'Seven Leaves Cafe',
      );
    });

    test('prefers typed, then most used, then newest', () {
      expect(
        match('Seven Leaves', [
          _wallet('Seven Leaves Cafe'),
          _wallet('Seven Leaves Cafe'),
          _typed('Seven Leaves'),
        ]),
        'Seven Leaves',
      );
      expect(
        match('Seven Leaves', [
          _typed('Seven Leaves Tea'),
          _typed('Seven Leaves'),
          _typed('Seven Leaves'),
        ]),
        'Seven Leaves',
      );
      expect(
        match('Seven Leaves', [
          _typed('Seven Leaves Tea'),
          _typed('Seven Leaves'),
        ]),
        'Seven Leaves Tea',
      );
    });
  });

  group('a numbered name is a different place', () {
    for (final (name, other) in [
      ('Pier', 'Pier 39'),
      ('Studio', 'Studio 54'),
      ('Pho', 'Pho 79'),
      ('Super', 'Super 8'),
    ]) {
      test('$name / $other', () {
        for (final (a, b) in [(name, other), (other, name)]) {
          expect(
            matchKnownMerchant(a, [(location: b, fromWallet: false)]),
            isNull,
          );
        }
      });
    }
  });

  group('a hyphenated name keeps its first part', () {
    for (final (raw, clean) in [
      ('SQ *IN-N-OUT', 'In-N-Out'),
      ('SQ *LA-Z-BOY', 'La-Z-Boy'),
      ('SQ *EL-PASO TACOS', 'El-Paso Tacos'),
      ('TST* JO-JO DINER', 'Jo-Jo Diner'),
    ]) {
      test(raw, () => expect(cleanMerchant(raw), clean));
    }
  });
}
