import '../../../core/persistence/key_value_store.dart';
import '../domain/domain.dart';

/// Saves the in-progress board (one slot per difficulty) on every move and
/// on app pause, so a killed app resumes exactly where the player left off.
class GameSessionRepository {
  GameSessionRepository(this._store);

  final KeyValueStore _store;

  /// One slot per difficulty for classic levels, one shared slot for
  /// streak levels.
  String _key(LevelConfig l) =>
      l.mode.isStreak ? 'session.streak.v1' : 'session.${l.difficulty.name}.v1';

  /// The saved attempt at [level], if any. Lost attempts are restored too,
  /// so "Undo & Continue" still works after the app was killed on the
  /// game-over screen. Won attempts are never saved.
  GameState? load(LevelConfig level) {
    final json = _store.getJson(_key(level));
    if (json == null) return null;
    try {
      final s = GameState.fromJson(json);
      if (s.level != level || s.status == GameStatus.won) return null;
      return s;
    } on Object {
      return null; // Old or corrupt snapshot: start fresh.
    }
  }

  Future<void> save(GameState state) =>
      _store.setJson(_key(state.level), state.toJson());

  Future<void> clear(LevelConfig level) => _store.remove(_key(level));
}
