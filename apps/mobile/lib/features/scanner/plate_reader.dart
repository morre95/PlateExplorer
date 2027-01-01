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
      text?.length == 6 && !text!.contains('_') && scores.length == 6;
}

/// Standard Swedish plate syntax only. A matching string does not prove origin.
class PlateReader {
  PlateReader({this.mode = ConfirmationMode.consecutive});

  final ConfirmationMode mode;
  static final _pattern = RegExp(
    r'^([A-HJ-PR-UW-Z]{3})[\s-]*([0-9]{2}[0-9A-HJ-NPR-UW-Z])$',
  );

  static String? parse(String line) {
    final match = _pattern.firstMatch(line.trim().toUpperCase());
    if (match == null) return null;
    return '${match[1]!} ${match[2]!}';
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
      final track = matches[index] ?? _Track(observation.bounds, ms);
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
  _Track(this.bounds, this.lastSeen);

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
    if (plate?.canVote != true) plate = null;
    _votes.add((plate: plate, ms: ms));
    if (_votes.length > 5) _votes.removeAt(0);
    _votes.removeWhere((vote) => ms - vote.ms > 1200);
    if (plate == null) return (hits: 0, number: null);

    final text = StringBuffer();
    var hits = PlateReader.requiredHits;
    for (var index = 0; index < 6; index++) {
      final weights = <String, double>{};
      final counts = <String, int>{};
      var total = 0.0;
      for (final vote in _votes) {
        final sample = vote.plate;
        if (sample == null) continue;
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
    final number = PlateReader.parse(text.toString());
    return (hits: number == null ? 0 : hits, number: number);
  }
}
