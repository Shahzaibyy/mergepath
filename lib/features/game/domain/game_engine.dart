import 'board.dart';
import 'game_state.dart';
import 'level_config.dart';
import 'move.dart';
import 'position.dart';
import 'seeded_random.dart';
import 'tile.dart';
import 'undo_stack.dart';

/// Result of [GameEngine.apply] and [GameEngine.quickMerge].
sealed class MoveResult {
  const MoveResult();
}

class MoveAccepted extends MoveResult {
  const MoveAccepted(
    this.state,
    this.events, {
    this.scoreGained = 0,
    this.combo = 0,
    this.timeBonusMs = 0,
  });
  final GameState state;

  /// Points this move earned (merge value times the combo multiplier).
  final int scoreGained;

  /// Merge streak after this move; 0 after a slide.
  final int combo;

  /// Seconds (in ms) added to a time attack clock by this move.
  final int timeBonusMs;

  /// Ordered events for the presentation layer to animate.
  final List<BoardEvent> events;

  int get mergedValue =>
      events.whereType<TilesMerged>().fold(0, (sum, e) => sum + e.newValue);

  int get mergeCount => events.whereType<TilesMerged>().length;
}

class MoveRejected extends MoveResult {
  const MoveRejected(this.reason);
  final MoveRejection reason;
}

/// Pure, deterministic rules of Kingtile. No Flutter or Flame imports.
///
/// Rules:
/// * Drag a tile onto an orthogonally adjacent tile of the same value to
///   merge them into one tile of double the value at the target cell.
/// * Dragging onto an adjacent empty cell moves the tile there.
/// * After every slide one new tile (the level's spawn base, sometimes
///   double) spawns in a random empty cell. Merges do not spawn, so good
///   merging clears space. Big Block levels never spawn.
/// * Merging several times in a row without a slide builds a combo that
///   multiplies the points (see [pointsFor]).
/// * Quick Merge merges a maximum set of disjoint matching pairs at once.
/// * Classic and time attack levels are won when any tile reaches the goal;
///   Big Block is won when one tile is left (it must equal the goal because
///   merges conserve the board's total).
/// * The level is lost when no legal move remains, the clock hits zero, or
///   the move limit is used up.
class GameEngine {
  const GameEngine({this.historyCapacity = 20});

  final int historyCapacity;

  /// Seconds added for each merge made at combo 2 or more in time attack.
  static const comboTimeBonusMs = 1000;

  /// Charge that fills the Blast meter.
  static const blastCapacity = 12;

  /// Charge a merge adds: 1, then 2 and 3 as a combo builds, so streaks
  /// fill the meter about twice as fast as single merges.
  static int blastGainFor(int combo) => combo.clamp(1, 3);

  /// Creates the deterministic starting state for [level].
  GameState newGame(LevelConfig level) {
    final rng = SeededRandom(level.seed);
    var nextId = 1;
    Board board;
    if (level.mode == GameMode.bigBlock) {
      final values = splitIntoTiles(level.goal, level.openingTiles, rng);
      board = Board.empty(level.boardSize);
      final cells = board.positions.toList();
      // Fisher-Yates with the level's RNG: a uniform, reproducible layout.
      for (var i = cells.length - 1; i > 0; i--) {
        final j = rng.nextInt(i + 1);
        final t = cells[i];
        cells[i] = cells[j];
        cells[j] = t;
      }
      for (var i = 0; i < values.length; i++) {
        board = board.withTile(cells[i], Tile(id: nextId++, value: values[i]));
      }
    } else {
      board = Board.empty(level.boardSize);
      for (var i = 0; i < level.openingTiles; i++) {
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
            board = board.withTile(
              n,
              Tile(id: nextId++, value: anchor.$2.value),
            );
            break;
          }
        }
      }
    }
    return GameState(
      level: level,
      status: GameStatus.playing,
      timeLeftMs: level.hasClock ? level.timeLimitSeconds * 1000 : null,
      current: BoardSnapshot(
        board: board,
        score: 0,
        moves: 0,
        rngState: rng.state,
        nextTileId: nextId,
      ),
    );
  }

  /// Splits [total] (a power of two) into [count] powers of two that add up
  /// to it, by repeatedly halving a random tile (uniform over tiles that are
  /// still big enough). That makes a lopsided mix, say one 256 next to a
  /// pair of 4s, which reads better than a board of equal tiles.
  ///
  /// Each split is the inverse of a merge, so the result can always be
  /// merged back into a single [total] tile: solvable by construction.
  static List<int> splitIntoTiles(
    int total,
    int count,
    SeededRandom rng, {
    int minValue = 4,
  }) {
    final values = [total];
    while (values.length < count) {
      final splittable = [
        for (var i = 0; i < values.length; i++)
          if (values[i] >= minValue * 2) i,
      ];
      if (splittable.isEmpty) break;
      final index = splittable[rng.nextInt(splittable.length)];
      final half = values[index] ~/ 2;
      values[index] = half;
      values.add(half);
    }
    return values;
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
    var combo = 0;
    var gained = 0;
    var charge = snap.blastCharge;

    if (target == null) {
      board = board.withTile(move.to, source);
      events.add(TileMoved(tileId: source.id, from: move.from, to: move.to));
    } else {
      final merged = target.copyWith(value: target.value * 2);
      board = board.withTile(move.to, merged);
      combo = snap.combo + 1;
      charge = (charge + blastGainFor(combo)).clamp(0, blastCapacity);
      gained = pointsFor(merged.value, combo, base: state.level.spawnBase);
      score += gained;
      events.add(
        TilesMerged(
          consumedId: source.id,
          survivorId: target.id,
          from: move.from,
          at: move.to,
          newValue: merged.value,
          points: gained,
        ),
      );
    }

    final rng = SeededRandom.fromState(snap.rngState);
    var nextId = snap.nextTileId;
    final won = isWon(board, state.level);
    // Only slides spawn; merges clear space.
    if (!won && target == null && state.level.spawns) {
      final spawn = _spawn(board, rng, nextId, state.level);
      if (spawn != null) {
        board = spawn.$1;
        events.add(spawn.$2);
        nextId++;
      }
    }

    var timeLeft = state.timeLeftMs;
    var bonus = 0;
    if (state.level.hasClock && combo >= 2 && timeLeft != null) {
      bonus = comboTimeBonusMs;
      timeLeft += bonus;
    }

    return MoveAccepted(
      _advance(
        state,
        snap,
        BoardSnapshot(
          board: board,
          score: score,
          moves: snap.moves + 1,
          rngState: rng.state,
          nextTileId: nextId,
          combo: combo,
          blastCharge: charge,
        ),
        timeLeftMs: timeLeft,
      ),
      events,
      scoreGained: gained,
      combo: combo,
      timeBonusMs: bonus,
    );
  }

  /// Quick Merge: merges every matching pair it can in one move.
  ///
  /// Pairs are a maximum matching (see [quickMergePairs]), so no tile takes
  /// part in two merges and the result is always a legal board. Each merged
  /// pair lands on the tile closer to the board's biggest tile, which keeps
  /// big values clustered. It counts as one move, pushes one undo snapshot,
  /// never spawns, scores each merge at the base rate and ends a combo.
  MoveResult quickMerge(GameState state) {
    if (state.status != GameStatus.playing) {
      return const MoveRejected(MoveRejection.gameOver);
    }
    if (state.quickMergesLeft <= 0) {
      return const MoveRejected(MoveRejection.noQuickMerges);
    }
    final snap = state.current;
    final pairs = quickMergePairs(snap.board);
    if (pairs.isEmpty) return const MoveRejected(MoveRejection.noPairs);

    final (board, events, gained) = _mergePairs(
      snap.board,
      pairs,
      state.level.spawnBase,
    );
    final score = snap.score + gained;

    final next = _advance(
      state,
      snap,
      BoardSnapshot(
        board: board,
        score: score,
        moves: snap.moves + 1,
        rngState: snap.rngState,
        nextTileId: snap.nextTileId,
        blastCharge: snap.blastCharge,
      ),
      timeLeftMs: state.timeLeftMs,
    ).copyWith(quickMergesUsed: state.quickMergesUsed + 1);
    return MoveAccepted(next, events, scoreGained: gained);
  }

  /// Merges [pairs] (in place), each landing on the tile closer to the
  /// board's biggest tile, ordered outwards from it so the animation reads
  /// as a wave. Each merge scores at the base rate.
  (Board, List<BoardEvent>, int) _mergePairs(
    Board start,
    List<(Position, Position)> pairs,
    int spawnBase,
  ) {
    final anchor = _biggestTile(start);
    int dist(Position p) =>
        (p.row - anchor.row).abs() + (p.col - anchor.col).abs();
    pairs.sort((a, b) {
      final da = dist(a.$1) + dist(a.$2);
      final db = dist(b.$1) + dist(b.$2);
      return da != db ? da.compareTo(db) : _cmp(a.$1, b.$1);
    });
    var board = start;
    var gained = 0;
    final events = <BoardEvent>[];
    for (final (a, b) in pairs) {
      final da = dist(a);
      final db = dist(b);
      final keep = da < db || (da == db && _cmp(a, b) <= 0) ? a : b;
      final drop = keep == a ? b : a;
      final survivor = board.tileAt(keep)!;
      final consumed = board.tileAt(drop)!;
      final merged = survivor.copyWith(value: survivor.value * 2);
      final points = pointsFor(merged.value, 1, base: spawnBase);
      board = board.withTile(drop, null).withTile(keep, merged);
      gained += points;
      events.add(
        TilesMerged(
          consumedId: consumed.id,
          survivorId: survivor.id,
          from: drop,
          at: keep,
          newValue: merged.value,
          points: points,
        ),
      );
    }
    return (board, events, gained);
  }

  /// The Blast: fired when the meter is full. Merges every matching pair
  /// (like Quick Merge), then shatters every tile of the smallest value
  /// left, clearing room. One Big Block only merges (see
  /// [LevelConfig.allowsRemoval]). One move and one undo snapshot; empties
  /// the meter; never spawns.
  MoveResult blast(GameState state) {
    if (state.status != GameStatus.playing) {
      return const MoveRejected(MoveRejection.gameOver);
    }
    final snap = state.current;
    if (snap.blastCharge < blastCapacity) {
      return const MoveRejected(MoveRejection.blastNotReady);
    }
    var (board, events, gained) = _mergePairs(
      snap.board,
      quickMergePairs(snap.board),
      state.level.spawnBase,
    );
    if (state.level.allowsRemoval && !isWon(board, state.level)) {
      final values = [for (final (_, t) in board.tiles) t.value];
      if (values.isNotEmpty) {
        final low = values.reduce((a, b) => a < b ? a : b);
        // Only shatter when something bigger survives.
        if (values.any((v) => v > low)) {
          for (final (p, t) in board.tiles.toList()) {
            if (t.value != low) continue;
            board = board.withTile(p, null);
            events.add(TileRemoved(tileId: t.id, at: p));
          }
        }
      }
    }
    if (events.isEmpty) return const MoveRejected(MoveRejection.noPairs);
    final next = _advance(
      state,
      snap,
      BoardSnapshot(
        board: board,
        score: snap.score + gained,
        moves: snap.moves + 1,
        rngState: snap.rngState,
        nextTileId: snap.nextTileId,
      ),
      timeLeftMs: state.timeLeftMs,
    );
    return MoveAccepted(next, events, scoreGained: gained);
  }

  /// The Hammer: smashes the tile at [at]. Not a move (the move count and
  /// spawns are untouched) but it pushes an undo snapshot.
  MoveResult smash(GameState state, Position at) {
    if (state.status != GameStatus.playing) {
      return const MoveRejected(MoveRejection.gameOver);
    }
    final snap = state.current;
    final tile = snap.board.contains(at) ? snap.board.tileAt(at) : null;
    if (!state.level.allowsRemoval ||
        tile == null ||
        snap.board.tiles.length <= 1) {
      return const MoveRejected(MoveRejection.cannotSmash);
    }
    final next = _advance(
      state,
      snap,
      BoardSnapshot(
        board: snap.board.withTile(at, null),
        score: snap.score,
        moves: snap.moves,
        rngState: snap.rngState,
        nextTileId: snap.nextTileId,
        blastCharge: snap.blastCharge,
      ),
      timeLeftMs: state.timeLeftMs,
    );
    return MoveAccepted(next, [TileRemoved(tileId: tile.id, at: at)]);
  }

  /// Number of pairs [quickMerge] would merge right now.
  int quickMergeCount(Board board) => quickMergePairs(board).length;

  /// A maximum set of disjoint, orthogonally adjacent, equal-valued pairs.
  ///
  /// The grid is bipartite (colour cells like a chessboard: every neighbour
  /// of a black cell is white), so Kuhn's augmenting-path algorithm finds a
  /// maximum matching in O(V·E), trivial for 25 cells. A greedy scan would
  /// miss pairs: in a row 2-2-2-2 it could take the middle two and strand
  /// the ends, merging 1 pair instead of 2.
  List<(Position, Position)> quickMergePairs(Board board) {
    final matchOf = <Position, Position>{};

    bool augment(Position u, Set<Position> seen) {
      final v = board.tileAt(u)!.value;
      for (final n in board.neighbours(u)) {
        if (board.tileAt(n)?.value != v || !seen.add(n)) continue;
        final owner = matchOf[n];
        if (owner == null || augment(owner, seen)) {
          matchOf[n] = u;
          return true;
        }
      }
      return false;
    }

    for (final (p, _) in board.tiles) {
      if ((p.row + p.col).isEven) augment(p, <Position>{});
    }
    return [for (final e in matchOf.entries) (e.value, e.key)];
  }

  /// Time attack: spends [elapsedMs] of the clock. Reaching zero loses.
  GameState elapse(GameState state, int elapsedMs) {
    final left = state.timeLeftMs;
    if (!state.level.hasClock ||
        left == null ||
        state.status != GameStatus.playing ||
        elapsedMs <= 0) {
      return state;
    }
    final next = left - elapsedMs;
    if (next > 0) return state.copyWith(timeLeftMs: next);
    return state.copyWith(timeLeftMs: 0, status: GameStatus.lost);
  }

  /// Continue after losing on the clock or the move limit, adding
  /// [seconds] or [moves]. Returns null when that loss can't be continued.
  GameState? extend(GameState state, {int seconds = 0, int moves = 0}) {
    final reason = state.lossReason;
    if (reason == null || reason == LossReason.noMoves) return null;
    final next = state.copyWith(
      timeLeftMs: reason == LossReason.timeUp ? seconds * 1000 : null,
      bonusMoves:
          state.bonusMoves + (reason == LossReason.outOfMoves ? moves : 0),
      continues: state.continues + 1,
      status: GameStatus.playing,
    );
    return next.copyWith(status: _statusFor(next.board, next));
  }

  /// Restores the previous snapshot. Returns null when there is no history
  /// or the level was lost on the clock (undo can't buy time back).
  GameState? undo(GameState state) {
    if (state.history.isEmpty) return null;
    if (state.lossReason == LossReason.timeUp) return null;
    final history = List<BoardSnapshot>.of(state.history);
    final previous = history.removeLast();
    final next = state.copyWith(
      current: previous,
      history: history,
      status: GameStatus.playing,
      undosUsed: state.undosUsed + 1,
    );
    return next.copyWith(status: _statusFor(previous.board, next));
  }

  bool isWon(Board board, LevelConfig level) => switch (level.mode) {
    GameMode.bigBlock => board.tiles.length == 1,
    _ => board.maxValue >= level.goal,
  };

  /// Points for a merge that made [value] as the [combo]-th merge in a row.
  /// Each extra merge in the streak adds 25%, up to 2x at five in a row.
  ///
  /// Points are measured in units of the level's spawn [base] times 2, so a
  /// level whose numbers are 8x bigger doesn't score 8x more for the same
  /// play: score tracks skill, not inflation.
  static int pointsFor(int value, int combo, {int base = 2}) {
    final streak = combo.clamp(1, 5) - 1;
    final scaled = value * 2 ~/ (base < 2 ? 2 : base);
    return (scaled * (4 + streak) / 4).round();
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

  GameState _advance(
    GameState state,
    BoardSnapshot previous,
    BoardSnapshot next, {
    int? timeLeftMs,
  }) {
    final history = UndoStack<BoardSnapshot>(
      capacity: historyCapacity,
      initial: state.history,
    )..push(previous);
    final advanced = state.copyWith(
      current: next,
      history: history.items,
      timeLeftMs: timeLeftMs,
    );
    return advanced.copyWith(status: _statusFor(next.board, advanced));
  }

  GameStatus _statusFor(Board board, GameState s) {
    if (isWon(board, s.level)) return GameStatus.won;
    if (s.level.hasClock && (s.timeLeftMs ?? 1) <= 0) return GameStatus.lost;
    if (s.movesLeft == 0) return GameStatus.lost;
    return hasLegalMove(board) ? GameStatus.playing : GameStatus.lost;
  }

  static int _cmp(Position a, Position b) =>
      a.row != b.row ? a.row.compareTo(b.row) : a.col.compareTo(b.col);

  static Position _biggestTile(Board board) {
    Position? best;
    var v = -1;
    for (final (p, t) in board.tiles) {
      if (t.value > v) {
        v = t.value;
        best = p;
      }
    }
    return best ?? const Position(0, 0);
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
    final value = rng.nextDouble() < level.difficulty.fourSpawnChance
        ? level.spawnBase * 2
        : level.spawnBase;
    return (
      board.withTile(at, Tile(id: id, value: value)),
      TileSpawned(tileId: id, at: at, value: value),
    );
  }
}
