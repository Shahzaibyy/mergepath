import '../../../core/persistence/key_value_store.dart';
import '../../game/domain/difficulty.dart';

/// One finished run, stored on device.
class ScoreEntry {
  const ScoreEntry({
    required this.score,
    required this.level,
    required this.maxTile,
    required this.won,
    required this.at,
  });

  final int score;
  final int level;
  final int maxTile;
  final bool won;
  final DateTime at;

  Map<String, dynamic> toJson() => {
    's': score,
    'l': level,
    'm': maxTile,
    'w': won,
    't': at.millisecondsSinceEpoch,
  };

  static ScoreEntry fromJson(Map<String, dynamic> j) => ScoreEntry(
    score: j['s'] as int,
    level: j['l'] as int,
    maxTile: j['m'] as int,
    won: j['w'] as bool? ?? false,
    at: DateTime.fromMillisecondsSinceEpoch(j['t'] as int),
  );
}

/// Local leaderboard: top runs per difficulty. Nothing leaves the device.
class ScoreRepository {
  ScoreRepository(this._store, {this.maxEntries = 20});

  final KeyValueStore _store;
  final int maxEntries;

  String _key(Difficulty d) => 'scores.${d.name}.v1';

  List<ScoreEntry> top(Difficulty d) {
    final json = _store.getJson(_key(d));
    final raw = (json?['entries'] as List?) ?? const [];
    return [for (final e in raw) ScoreEntry.fromJson(e as Map<String, dynamic>)]
      ..sort((a, b) => b.score.compareTo(a.score));
  }

  int best(Difficulty d) {
    final t = top(d);
    return t.isEmpty ? 0 : t.first.score;
  }

  /// Adds [entry] and returns its 1-based rank (or null if it didn't place).
  Future<int?> add(Difficulty d, ScoreEntry entry) async {
    if (entry.score <= 0) return null;
    final list = [...top(d), entry]..sort((a, b) => b.score.compareTo(a.score));
    final kept = list.take(maxEntries).toList();
    await _store.setJson(_key(d), {
      'entries': [for (final e in kept) e.toJson()],
    });
    final rank = kept.indexOf(entry);
    return rank < 0 ? null : rank + 1;
  }
}
