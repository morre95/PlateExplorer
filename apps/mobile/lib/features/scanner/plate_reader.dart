/// Standard Swedish plate syntax only. A matching string does not prove origin.
class PlateReader {
  static final _pattern = RegExp(
    r'^([A-HJ-PR-UW-Z]{3})[\s-]*([0-9]{2}[0-9A-HJ-NPR-UW-Z])$',
  );

  static String? parse(String line) {
    final match = _pattern.firstMatch(line.trim().toUpperCase());
    if (match == null) return null;
    return '${match[1]!} ${match[2]!}';
  }

  static const requiredHits = 3;
  final _hits = <String, int>{};
  int? _previous;
  int get progress => _hits.values.fold(0, (a, b) => a > b ? a : b);

  // Count each plate at most once per frame, even if OCR repeats a line.
  List<String> accept(Iterable<String> lines, int ms) {
    if (_previous != null && ms <= _previous!) return [];
    if (_previous != null && ms - _previous! > 750) _hits.clear();
    _previous = ms;
    final seen = lines.map(parse).whereType<String>().toSet();
    _hits.removeWhere((plate, _) => !seen.contains(plate));
    final confirmed = <String>[];
    for (final plate in seen) {
      final count = (_hits[plate] ?? 0) + 1;
      if (count == requiredHits) confirmed.add(plate);
      _hits[plate] = count;
    }
    return confirmed;
  }
}
