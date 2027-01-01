import 'dart:math';

enum ConfirmationMode { consecutive, weighted }

/// One detection in camera buffer coordinates. OCR may fail on a visible plate.
class PlateObservation {
  const PlateObservation(this.text, this.bounds, this.scores);

  factory PlateObservation.fromMap(Map data) {
    final box = (data['box'] as List).cast<num>();
    return PlateObservation(
      data['text'] as String?,
      Rectangle<double>(
        box[0].toDouble(),
        box[1].toDouble(),
        box[2].toDouble(),
        box[3].toDouble(),
      ),
      (data['scores'] as List).cast<double>(),
    );
  }

  final String? text;
  final Rectangle<double> bounds;
  final List<double> scores;

  bool get canVote =>
      text != null &&
      scores.length == text!.length &&
      PlateReader._ocrText.hasMatch(text!);
}

/// A matching string does not prove a plate's type or country of origin.
class PlateReader {
  PlateReader({
    this.mode = ConfirmationMode.consecutive,
    this.extended = false,
  });

  final ConfirmationMode mode;
  final bool extended;
  static final _pattern = RegExp(
    r'^([A-HJ-PR-UW-Z]{3})[\s-]*([0-9]{2}[0-9A-HJ-NPR-UW-Z])$',
  );
  static final _ocrText = RegExp(r'^[A-Z0-9]{2,7}$');
  static final _norwegian = RegExp(r'^([A-Z]{2})([0-9]{5})$');
  static final _reserved = RegExp(
    r'^(?:[A-Z]{3}[0-9]{2}[A-Z0-9]|[A-Z]{2}[0-9]{3}[A-Z])$',
  );

  static String? parse(String line, {bool extended = false}) {
    final text = line.trim().toUpperCase();
    final match = _pattern.firstMatch(text);
    if (match != null) return '${match[1]!} ${match[2]!}';
    // Keep invalid standard numbers (e.g. ABC12O) and diplomatic formats
    // out of the personal-plate fallback. The OCR emits no separators.
    if (!extended || !_ocrText.hasMatch(text) || _reserved.hasMatch(text)) {
      return null;
    }
    final norwegian = _norwegian.firstMatch(text);
    if (norwegian != null) return '${norwegian[1]!} ${norwegian[2]!}';
    return text;
  }

  static const requiredHits = 3;
  static const _maxGapMs = 750;
  final _hits = <String, int>{};
  final _tracks = <_Track>[];
  int _trackedProgress = 0;
  int? _previous;
  int get progress => mode == ConfirmationMode.consecutive
      ? _hits.values.fold(0, (a, b) => a > b ? a : b)
      : _trackedProgress;

  // Count each plate at most once per frame, even if OCR repeats a line.
  List<String> accept(Iterable<String> lines, int ms) {
    if (_previous != null && ms <= _previous!) return [];
    if (_previous != null && ms - _previous! > _maxGapMs) _hits.clear();
    _previous = ms;
    final seen = lines
        .map((line) => parse(line, extended: extended))
        .whereType<String>()
        .toSet();
    _hits.removeWhere((plate, _) => !seen.contains(plate));
    final confirmed = <String>[];
    for (final plate in seen) {
      final count = (_hits[plate] ?? 0) + 1;
      if (count == requiredHits) confirmed.add(plate);
      _hits[plate] = count;
    }
    return confirmed;
  }

  List<String> acceptFrame(List<PlateObservation> observations, int ms) {
    if (mode == ConfirmationMode.consecutive) {
      return accept(
        observations.map((item) => item.text).whereType<String>(),
        ms,
      );
    }
    if (_previous != null && ms <= _previous!) return [];
    _previous = ms;
    _tracks.removeWhere((track) => ms - track.lastSeen > _maxGapMs);

    // Match by position before reading the text. An OCR error must not move
    // the vote to another plate. Each box and each track can be used once.
    final pairs = <({int index, _Track track, double overlap})>[];
    for (final (index, observation) in observations.indexed) {
      for (final track in _tracks) {
        final overlap = track.overlap(observation.bounds);
        if (overlap >= 0.3) {
          pairs.add((index: index, track: track, overlap: overlap));
        }
      }
    }
    pairs.sort((a, b) => b.overlap.compareTo(a.overlap));
    final matches = <int, _Track>{};
    final used = <_Track>{};
    for (final pair in pairs) {
      if (!matches.containsKey(pair.index) && used.add(pair.track)) {
        matches[pair.index] = pair.track;
      }
    }

    _tracks.removeWhere((track) {
      if (used.contains(track)) return false;
      track.record(null, ms);
      return track.empty;
    });
    final confirmed = <String>{};
    _trackedProgress = 0;
    for (final (index, observation) in observations.indexed) {
      final track = matches[index] ?? _Track(observation.bounds, ms, extended);
      if (!matches.containsKey(index)) _tracks.add(track);
      track.bounds = observation.bounds;
      track.lastSeen = ms;
      final result = track.record(observation, ms);
      _trackedProgress = max(_trackedProgress, result.hits);
      final plate = result.number;
      if (plate != null && track.confirmed != plate) {
        track.confirmed = plate;
        confirmed.add(plate);
      }
    }
    return confirmed.toList();
  }
}

class _Track {
  _Track(this.bounds, this.lastSeen, this.extended);

  final bool extended;
  Rectangle<double> bounds;
  int lastSeen;
  String? confirmed;
  final _votes = <({PlateObservation? plate, int ms})>[];

  bool get empty => _votes.every((vote) => vote.plate == null);

  double overlap(Rectangle<double> box) {
    final common = bounds.intersection(box);
    if (common == null) return 0;
    final area = common.width * common.height;
    return area /
        (box.width * box.height + bounds.width * bounds.height - area);
  }

  ({int hits, String? number}) record(PlateObservation? plate, int ms) {
    // Every analyzed frame occupies one slot, including missed detections.
    if (plate == null ||
        !plate.canVote ||
        (!extended && plate.scores.length != 6)) {
      plate = null;
    }
    _votes.add((plate: plate, ms: ms));
    if (_votes.length > 5) _votes.removeAt(0);
    _votes.removeWhere((vote) => ms - vote.ms > 1200);
    if (plate == null) return (hits: 0, number: null);

    final text = StringBuffer();
    var hits = PlateReader.requiredHits;
    final length = plate.scores.length;
    for (var index = 0; index < length; index++) {
      final weights = <String, double>{};
      final counts = <String, int>{};
      var total = 0.0;
      for (final vote in _votes) {
        final sample = vote.plate;
        // A missing character can shift every subsequent position.
        if (sample == null || sample.scores.length != length) continue;
        final score = sample.scores[index];
        if (!score.isFinite || score < 0.5 || score > 1) continue;
        final character = sample.text![index];
        weights[character] = (weights[character] ?? 0) + score;
        counts[character] = (counts[character] ?? 0) + 1;
        total += score;
      }
      if (weights.isEmpty) return (hits: 0, number: null);
      final winner = weights.entries.reduce(
        (a, b) => a.value > b.value ? a : b,
      );
      // A weak majority should not win against two confident alternatives.
      final count = counts[winner.key]!;
      hits = min(hits, count);
      if (winner.value < total * 0.6 || winner.value / count < 0.7) {
        hits = min(hits, PlateReader.requiredHits - 1);
      }
      text.write(winner.key);
    }
    if (hits < PlateReader.requiredHits) return (hits: hits, number: null);
    final number = PlateReader.parse(text.toString(), extended: extended);
    return (hits: number == null ? 0 : hits, number: number);
  }
}
