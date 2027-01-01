import 'dart:math';

import 'package:plate_explorer/features/scanner/plate_reader.dart';
import 'package:test/test.dart';

PlateObservation read(String? text, {double x = 0, double score = 0.95}) =>
    PlateObservation(
      text,
      Rectangle<double>(x, 0, 100, 25),
      List.filled(6, score),
    );

void main() {
  late PlateReader reader;
  setUp(() => reader = PlateReader(mode: ConfirmationMode.weighted));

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
