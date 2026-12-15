import '../../../core/persistence/key_value_store.dart';
import '../domain/domain.dart';

/// Saves the in-progress board (one slot per difficulty) on every move and
/// on app pause, so a killed app resumes exactly where the player left off.
class GameSessionRepository {
  GameSessionRepository(this._store);

  final KeyValueStore _store;

  String _key(Difficulty d) => 'session.${d.name}.v1';

  GameState? load(LevelConfig level) {
    final json = _store.getJson(_key(level.difficulty));
    if (json == null) return null;
    try {
      final s = GameState.fromJson(json);
      if (s.level != level || s.status != GameStatus.playing) return null;
      return s;
    } on Object {
      return null; // Old or corrupt snapshot: start fresh.
    }
  }

  Future<void> save(GameState state) =>
      _store.setJson(_key(state.level.difficulty), state.toJson());

  Future<void> clear(Difficulty d) => _store.remove(_key(d));
}
