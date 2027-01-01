import 'package:test/test.dart';
import 'package:plate_explorer/features/scanner/plate_reader.dart';

void main() {
  test('Gamla och nya svenska format', () {
    expect(PlateReader.parse(' abc123 '), 'ABC 123');
    expect(PlateReader.parse('BOD-01X'), 'BOD 01X');
    expect(PlateReader.parse('XYZ  12P'), 'XYZ 12P');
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
