import 'board.dart';
import 'game_state.dart';
import 'level_config.dart';
import 'move.dart';
import 'position.dart';
import 'seeded_random.dart';
import 'tile.dart';
import 'undo_stack.dart';

/// Result of [GameEngine.apply].
sealed class MoveResult {
  const MoveResult();
}

class MoveAccepted extends MoveResult {
  const MoveAccepted(this.state, this.events);
  final GameState state;

  /// Ordered events for the presentation layer to animate.
  final List<BoardEvent> events;

  int get mergedValue =>
      events.whereType<TilesMerged>().fold(0, (sum, e) => sum + e.newValue);
}

class MoveRejected extends MoveResult {
  const MoveRejected(this.reason);
  final MoveRejection reason;
}

/// Pure, deterministic rules of Merge Path. No Flutter or Flame imports.
///
/// Rules:
/// * Drag a tile onto an orthogonally adjacent tile of the same value to
///   merge them into one tile of double the value at the target cell.
/// * Dragging onto an adjacent empty cell moves the tile there.
/// * After every slide one new tile (2, sometimes 4) spawns in a random
///   empty cell. Merges do not spawn, so good merging clears space.
///   (Spawning on every move made 3x3 levels nearly unwinnable; see
///   tool/simulate.dart for the balance check.)
/// * The level is won when any tile reaches the level goal.
/// * The level is lost when no legal move remains (board full, no equal
///   neighbours).
class GameEngine {
  const GameEngine({this.historyCapacity = 20});

  final int historyCapacity;

  /// Creates the deterministic starting state for [level].
  GameState newGame(LevelConfig level) {
    final rng = SeededRandom(level.seed);
    var board = Board.empty(level.boardSize);
    var nextId = 1;
    for (var i = 0; i < level.difficulty.startTiles; i++) {
      final spawn = _spawn(board, rng, nextId++, level);
      if (spawn == null) break;
      board = spawn.$1;
    }
    // Guarantee at least one merge is available at the start.
    if (legalMoves(board).every((m) => !_isMerge(board, m))) {
      final empties = board.emptyPositions;
      final anchor = board.tiles.first;
      for (final n in board.neighbours(anchor.$1)) {
        if (empties.contains(n)) {
          board = board.withTile(n, Tile(id: nextId++, value: anchor.$2.value));
          break;
        }
      }
    }
    return GameState(
      level: level,
      status: GameStatus.playing,
      current: BoardSnapshot(
        board: board,
        score: 0,
        moves: 0,
        rngState: rng.state,
        nextTileId: nextId,
      ),
    );
  }

  /// Validates [move] without applying it.
  MoveRejection? validate(Board board, Move move) {
    if (!board.contains(move.from) || !board.contains(move.to)) {
      return MoveRejection.outOfBounds;
    }
    if (!move.from.isAdjacentTo(move.to)) return MoveRejection.notAdjacent;
    final source = board.tileAt(move.from);
    if (source == null) return MoveRejection.emptySource;
    final target = board.tileAt(move.to);
    if (target != null && target.value != source.value) {
      return MoveRejection.valueMismatch;
    }
    return null;
  }

  MoveResult apply(GameState state, Move move) {
    if (state.status != GameStatus.playing) {
      return const MoveRejected(MoveRejection.gameOver);
    }
    final rejection = validate(state.board, move);
    if (rejection != null) return MoveRejected(rejection);

    final snap = state.current;
    final source = snap.board.tileAt(move.from)!;
    final target = snap.board.tileAt(move.to);
    final events = <BoardEvent>[];
    var board = snap.board.withTile(move.from, null);
    var score = snap.score;

    if (target == null) {
      board = board.withTile(move.to, source);
      events.add(TileMoved(tileId: source.id, from: move.from, to: move.to));
    } else {
      final merged = target.copyWith(value: target.value * 2);
      board = board.withTile(move.to, merged);
      score += merged.value;
      events.add(
        TilesMerged(
          consumedId: source.id,
          survivorId: target.id,
          from: move.from,
          at: move.to,
          newValue: merged.value,
        ),
      );
    }

    final rng = SeededRandom.fromState(snap.rngState);
    var nextId = snap.nextTileId;
    final won = board.maxValue >= state.level.goal;
    // Only slides spawn; merges clear space.
    if (!won && target == null) {
      final spawn = _spawn(board, rng, nextId, state.level);
      if (spawn != null) {
        board = spawn.$1;
        events.add(spawn.$2);
        nextId++;
      }
    }

    final status = won
        ? GameStatus.won
        : (hasLegalMove(board) ? GameStatus.playing : GameStatus.lost);

    final history = UndoStack<BoardSnapshot>(
      capacity: historyCapacity,
      initial: state.history,
    )..push(snap);

    return MoveAccepted(
      state.copyWith(
        current: BoardSnapshot(
          board: board,
          score: score,
          moves: snap.moves + 1,
          rngState: rng.state,
          nextTileId: nextId,
        ),
        status: status,
        history: history.items,
      ),
      events,
    );
  }

  /// Restores the previous snapshot. Returns null when there is no history.
  GameState? undo(GameState state) {
    if (state.history.isEmpty) return null;
    final history = List<BoardSnapshot>.of(state.history);
    final previous = history.removeLast();
    return state.copyWith(
      current: previous,
      history: history,
      status: GameStatus.playing,
      undosUsed: state.undosUsed + 1,
    );
  }

  bool hasLegalMove(Board board) => legalMoves(board).isNotEmpty;

  /// Every legal move on [board]. Each unordered merge pair appears in both
  /// directions because the target cell matters for strategy.
  List<Move> legalMoves(Board board) {
    final moves = <Move>[];
    for (final (p, _) in board.tiles) {
      for (final n in board.neighbours(p)) {
        final m = Move(p, n);
        if (validate(board, m) == null) moves.add(m);
      }
    }
    return moves;
  }

  bool _isMerge(Board board, Move m) => board.tileAt(m.to) != null;

  (Board, TileSpawned)? _spawn(
    Board board,
    SeededRandom rng,
    int id,
    LevelConfig level,
  ) {
    final empties = board.emptyPositions;
    if (empties.isEmpty) return null;
    final Position at = empties[rng.nextInt(empties.length)];
    final value = rng.nextDouble() < level.difficulty.fourSpawnChance ? 4 : 2;
    return (
      board.withTile(at, Tile(id: id, value: value)),
      TileSpawned(tileId: id, at: at, value: value),
    );
  }
}
