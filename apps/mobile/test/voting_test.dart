import 'dart:math';

import 'package:plate_explorer/features/scanner/plate_reader.dart';
import 'package:test/test.dart';

PlateObservation read(String? text, {double x = 0, double score = 0.95}) =>
    PlateObservation(
      text,
      Rectangle<double>(x, 0, 100, 25),
      List.filled(text?.length ?? 0, score),
    );

void main() {
  late PlateReader reader;
  setUp(() => reader = PlateReader(mode: ConfirmationMode.weighted));

  test('Norska standardnummer kan få sju röster per bild utan tillval', () {
    for (final extended in [false, true]) {
      final scanner = PlateReader(
        mode: ConfirmationMode.weighted,
        extended: extended,
      );
      final plates = [read('ST38026'), read('EK76832', x: 400)];
      expect(scanner.acceptFrame(plates, 0), isEmpty);
      expect(scanner.acceptFrame(plates, 120), isEmpty);
      expect(scanner.progress, 2);
      expect(scanner.acceptFrame(plates, 240), ['ST 38026', 'EK 76832']);
    }
  });

  test('Röster för olika långa skyltar får inte blandas', () {
    reader = PlateReader(mode: ConfirmationMode.weighted, extended: true);
    for (final (i, text) in ['TECKEN', 'TECKEN7', 'TECKEN7'].indexed) {
      expect(reader.acceptFrame([read(text)], 120 * i), isEmpty);
    }
    expect(reader.progress, 2);
    expect(reader.acceptFrame([read('TECKEN')], 360), isEmpty);
    expect(reader.acceptFrame([read('TECKEN7')], 480), ['TECKEN7']);
  });

  test('Personliga skyltar kräver rätt antal säkra teckenpoäng', () {
    for (final text in ['7TECKEN', 'TECKEN', 'X2']) {
      final extended = PlateReader(
        mode: ConfirmationMode.weighted,
        extended: true,
      );
      for (final ms in [0, 100, 200]) {
        expect(reader.acceptFrame([read(text)], ms), isEmpty);
        expect(
          extended.acceptFrame([read(text)], ms),
          ms == 200 ? [text] : isEmpty,
        );
      }
    }
    final seven = read('7TECKEN');
    expect(
      PlateObservation(seven.text, seven.bounds, List.filled(6, 1.0)).canVote,
      isFalse,
    );
    expect(read('7TE_KEN').canVote, isFalse);
  });

  test('Tre träffar per position räcker utan tre identiska helnummer', () {
    for (final (i, text) in ['ABC123', 'ABC128', 'ABC123'].indexed) {
      expect(reader.acceptFrame([read(text)], i * 120), isEmpty);
    }
    expect(reader.acceptFrame([read('ABG123')], 360), ['ABC 123']);
    expect(reader.acceptFrame([read('ABC123')], 480), isEmpty);
    expect(reader.progress, 3);
  });

  test('Svaga majoriteter och ogiltiga sluttecken ger ingen bekräftelse', () {
    for (final (i, text) in [
      'ABC12X',
      'ABC123',
      'ABC12X',
      'ABC123',
      'ABC12X',
    ].indexed) {
      expect(
        reader.acceptFrame([
          read(text, score: text.endsWith('X') ? 0.75 : 0.99),
        ], i * 100),
        isEmpty,
      );
    }
    for (final ms in [1400, 1500, 1600]) {
      expect(reader.acceptFrame([read('ABC12O')], ms), isEmpty);
    }
    expect(reader.progress, 0);
  });

  test('En osäker bokstav påverkar bara sin egen position', () {
    for (var i = 0; i < 4; i++) {
      final observation = read('ABC12X');
      observation.scores[i] = 0.2;
      expect(
        reader.acceptFrame([observation], i * 100),
        i == 3 ? ['ABC 12X'] : isEmpty,
      );
    }
  });

  test('Olika positioner hålls isär när detektionsordningen ändras', () {
    final a = read('ABC123');
    final b = read('ABC123', x: 400);
    final c = read('DEF45X', x: 410);
    expect(reader.acceptFrame([a], 100), isEmpty);
    expect(reader.acceptFrame([b], 200), isEmpty);
    expect(reader.acceptFrame([a, c], 300), isEmpty);
    expect(reader.acceptFrame([c, read('ABC123', x: 5)], 400), ['ABC 123']);
    expect(reader.acceptFrame([a, c], 500), ['DEF 45X']);
  });

  test('Tomma bilder, tidsgränser och dubbla tidsstämplar', () {
    final a = read('ABC123');
    expect(reader.acceptFrame([a], 100), isEmpty);
    expect(reader.acceptFrame([a], 100), isEmpty);
    expect(reader.acceptFrame([a], 200), isEmpty);
    expect(reader.acceptFrame([], 300), isEmpty);
    expect(reader.progress, 0);
    expect(reader.acceptFrame([read(null)], 400), isEmpty);
    expect(reader.acceptFrame([], 500), isEmpty);
    expect(reader.acceptFrame([a], 600), isEmpty);
    expect(reader.acceptFrame([a], 1400), isEmpty);
    expect(reader.acceptFrame([a], 2050), isEmpty);
    expect(reader.acceptFrame([a], 2700), isEmpty);
    expect(reader.acceptFrame([a], 2850), ['ABC 123']);
  });
}
