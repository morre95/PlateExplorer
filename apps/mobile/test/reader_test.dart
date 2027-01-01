import 'package:test/test.dart';
import 'package:plate_explorer/features/scanner/plate_reader.dart';

void main() {
  test('Gamla och nya svenska format', () {
    expect(PlateReader.parse(' abc123 '), 'ABC 123');
    expect(PlateReader.parse('BOD-01X'), 'BOD 01X');
    expect(PlateReader.parse('XYZ  12P'), 'XYZ 12P');
  });
  test('Norska standardnummer på bild 27 och 28 fungerar i båda lägena', () {
    for (final extended in [false, true]) {
      final reader = PlateReader(extended: extended);
      expect(reader.accept(['ST38026', 'EK76832'], 0), isEmpty);
      expect(reader.accept(['st 38026', 'ek 76832'], 120), isEmpty);
      expect(reader.accept(['ST38026', 'EK76832'], 240), [
        'ST 38026',
        'EK 76832',
      ]);
    }
    for (final invalid in [
      'ST3802',
      'EK768322',
      'ST38O26',
      '3T38026',
      'EK76 832',
    ]) {
      expect(PlateReader.parse(invalid), isNull, reason: invalid);
    }
  });
  test('Personliga skyltar är ett tillval och kräver tre hela avläsningar', () {
    for (final entry in {
      '7TECKEN': '7TECKEN',
      'TECKEN': 'TECKEN',
      'X2': 'X2',
    }.entries) {
      final standard = PlateReader();
      final extended = PlateReader(extended: true);
      for (final ms in [0, 120, 240]) {
        expect(standard.accept([entry.key], ms), isEmpty);
        expect(
          extended.accept([entry.key], ms),
          ms == 240 ? [entry.value] : isEmpty,
        );
      }
    }
    expect(PlateReader.parse('MLB36U', extended: true), 'MLB 36U');
    expect(PlateReader.parse('MLBM880', extended: true), 'MLBM880');
    for (final s in [
      'A',
      '12345678',
      'ABC12O',
      'ABC12V',
      'AQC456',
      'AB123X',
      'ABC_4',
      'A!',
    ]) {
      expect(PlateReader.parse(s, extended: true), isNull, reason: s);
    }
  });
  test('Avvisa otillåtna bokstäver, extra text och delträffar', () {
    for (final s in [
      'ABC12O',
      'BIL123',
      'AQC 456',
      'VOL 123',
      'ÅBC 123',
      'ABC 12V',
      'ABC1234',
      'ABC 1X2',
      'nr ABC123',
      'ABC12',
      '',
    ]) {
      expect(PlateReader.parse(s), isNull, reason: s);
    }
  });
  test('Tre olika bildrutor och en enda bekräftelse', () {
    final r = PlateReader();
    for (final ms in [0, 0, 120]) {
      expect(r.accept(['ABC123', 'ABC 123'], ms), isEmpty);
    }
    expect(r.accept(['ABC-123'], 240), ['ABC 123']);
    expect(r.accept(['ABC123'], 360), isEmpty);
  });
  test('Avbrott och ändrade nummer bryter en serie', () {
    final r = PlateReader();
    for (final ms in [0, 120, 1200, 1320]) {
      expect(r.accept(['ABC123'], ms), isEmpty);
    }
    expect(r.accept(['ABC124'], 1440), isEmpty);
    expect(r.accept([], 1560), isEmpty);
    expect(r.accept(['ABC123'], 1680), isEmpty);
  });
  test('Två samtidiga skyltar räknas separat', () {
    final r = PlateReader();
    for (final ms in [0, 120]) {
      r.accept(['ABC123', 'DEF45X'], ms);
    }
    expect(r.accept(['DEF45X', 'ABC123'], 240), ['DEF 45X', 'ABC 123']);
  });
}
