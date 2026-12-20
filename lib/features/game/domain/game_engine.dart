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

/// Everything one move changes, built up step by step (player move, ice,
/// gravity, cascades, spawn) and frozen into a [BoardSnapshot] at the end.
class _Turn {
  _Turn(BoardSnapshot s, this.level)
    : board = s.board,
      score = s.score,
      combo = s.combo,
      charge = s.blastCharge,
      made = s.made,
      bag = s.bag,
      nextId = s.nextTileId;

  final LevelConfig level;
  Board board;
  int score;
  int combo;
  int charge;
  int made;
  List<int> bag;
  int nextId;
  int gained = 0;
  final events = <BoardEvent>[];

  /// Merges the tile at [drop] into the tile at [keep] as the [streak]-th
  /// merge in a row, then chips any ice next to [keep].
  void merge(Position drop, Position keep, int streak) {
    final survivor = board.tileAt(keep)!;
    final consumed = board.tileAt(drop)!;
    final merged = survivor.copyWith(value: survivor.value * 2);
    final points = GameEngine.pointsFor(
      merged.value,
      streak,
      base: level.spawnBase,
    );
    board = board.withTile(drop, null).withTile(keep, merged);
    score += points;
    gained += points;
    charge = (charge + GameEngine.blastGainFor(streak)).clamp(
      0,
      GameEngine.blastCapacity,
    );
    if (level.goalKind == GoalKind.makeTiles && merged.value == level.goal) {
      made++;
    }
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
    for (final n in board.neighbours(keep)) {
      final w = board.wallAt(n);
      if (!Wall.isIce(w)) continue;
      final left = w - 1;
      board = board.withWall(n, left <= 0 ? Wall.open : left);
      events.add(IceCracked(at: n, hitsLeft: left < 0 ? 0 : left));
    }
  }

  /// Tiles fall down their column until they rest on the floor, a rock,
  /// ice or another tile. Returns whether anything moved.
  bool fall() {
    var moved = false;
    final n = board.size;
    for (var c = 0; c < n; c++) {
      var floor = n - 1;
      for (var r = n - 1; r >= 0; r--) {
        final p = Position(r, c);
        if (board.isBlocked(p)) {
          floor = r - 1;
          continue;
        }
        final t = board.tileAt(p);
        if (t == null) continue;
        if (floor != r) {
          final to = Position(floor, c);
          board = board.withTile(p, null).withTile(to, t);
          events.add(TileMoved(tileId: t.id, from: p, to: to));
          moved = true;
        }
        floor--;
      }
    }
    return moved;
  }

  /// Gravity levels: fall, then merge every touching equal pair, fall
  /// again, and so on until the board rests. Each wave is one more step in
  /// the combo, so a single slide can set off x2, x3, x4...
  void settle(GameEngine engine) {
    if (!level.gravity) return;
    if (fall()) events.add(const CascadeStep());
    for (var wave = 0; wave < 64; wave++) {
      final pairs = engine.quickMergePairs(board);
      if (pairs.isEmpty) return;
      combo++;
      for (final (a, b) in pairs) {
        // The lower tile survives (it is the one resting on something).
        final keep = a.row > b.row || (a.row == b.row && a.col <= b.col)
            ? a
            : b;
        merge(keep == a ? b : a, keep, combo);
      }
      events.add(const CascadeStep());
      if (fall()) events.add(const CascadeStep());
    }
  }

  BoardSnapshot snapshot(int moves, int rngState) => BoardSnapshot(
    board: board,
    score: score,
    moves: moves,
    rngState: rngState,
    nextTileId: nextId,
    combo: combo,
    blastCharge: charge,
    bag: bag,
    made: made,
  );
}

/// Pure, deterministic rules of Kingtile. No Flutter or Flame imports.
///
/// Rules:
/// * Drag a tile onto an orthogonally adjacent tile of the same value to
///   merge them into one tile of double the value at the target cell.
/// * Dragging onto an adjacent empty cell moves the tile there. Rocks and
///   ice block cells; a merge next to ice chips it.
/// * After every slide one new tile spawns in a random empty cell. Its
///   value comes from a shuffled bag (see [BoardSnapshot.bag]) and is shown
///   in advance. Merges do not spawn, so good merging clears space. Big
///   Block levels never spawn.
/// * Gravity levels: tiles fall, touching equal tiles merge on their own in
///   chain reactions, and the player slides tiles sideways.
/// * Merging several times in a row without a slide builds a combo that
///   multiplies the points (see [pointsFor]).
/// * Quick Merge merges a maximum set of disjoint matching pairs at once.
/// * Goals: reach a tile, clear the ice, or make N goal tiles; Big Block is
///   won when one tile is left.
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

  /// Spawns per bag.
  static const bagSize = 10;

  /// A shuffled bag of spawn multipliers: `round(10 · p)` doubles (p is the
  /// difficulty's double-spawn chance) and the rest singles. Same average
  /// as an independent coin flip, far less variance. [assist] removes the
  /// doubles.
  static List<int> newBag(SeededRandom rng, LevelConfig level, bool assist) {
    // Fewer doubles slow growth, which would hurt on a move budget; there
    // the assist only helps with placement.
    final doubles = assist && !level.hasMoveLimit
        ? 0
        : (bagSize * level.difficulty.fourSpawnChance).round();
    final bag = [for (var i = 0; i < bagSize; i++) i < doubles ? 2 : 1];
    for (var i = bag.length - 1; i > 0; i--) {
      final j = rng.nextInt(i + 1);
      final t = bag[i];
      bag[i] = bag[j];
      bag[j] = t;
    }
    return bag;
  }

  /// Creates the deterministic starting state for [level]. [assist] is the
  /// hidden help after repeated losses.
  GameState newGame(LevelConfig level, {bool assist = false}) {
    final rng = SeededRandom(level.seed);
    var nextId = 1;
    var board = Board.empty(level.boardSize, walls: level.walls);
    var bag = const <int>[];
    if (level.mode == GameMode.bigBlock) {
      final values = splitIntoTiles(level.goal, level.openingTiles, rng);
      final cells = board.emptyPositions;
      // Fisher-Yates with the level's RNG: a uniform, reproducible layout.
      for (var i = cells.length - 1; i > 0; i--) {
        final j = rng.nextInt(i + 1);
        final t = cells[i];
        cells[i] = cells[j];
        cells[j] = t;
      }
      for (var i = 0; i < values.length && i < cells.length; i++) {
        board = board.withTile(cells[i], Tile(id: nextId++, value: values[i]));
      }
    } else {
      bag = newBag(rng, level, assist);
      for (var i = 0; i < level.openingTiles; i++) {
        final spawn = _spawn(board, rng, nextId, level, bag, assist);
        if (spawn == null) break;
        (board, _, bag) = spawn;
        nextId++;
      }
      if (level.gravity) {
        // Let the opening settle quietly: no score, no combo.
        final turn = _Turn(
          BoardSnapshot(
            board: board,
            score: 0,
            moves: 0,
            rngState: 0,
            nextTileId: nextId,
          ),
          level,
        )..settle(this);
        board = turn.board;
      } else if (legalMoves(board).every((m) => !_isMerge(board, m))) {
        // Guarantee at least one merge is available at the start.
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
      assist: assist,
      current: BoardSnapshot(
        board: board,
        score: 0,
        moves: 0,
        rngState: rng.state,
        nextTileId: nextId,
        bag: bag,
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

  /// Validates [move] without applying it. On [gravity] boards only
  /// sideways moves count: up would fall straight back, down is free.
  MoveRejection? validate(Board board, Move move, {bool gravity = false}) {
    if (!board.contains(move.from) || !board.contains(move.to)) {
      return MoveRejection.outOfBounds;
    }
    if (!move.from.isAdjacentTo(move.to)) return MoveRejection.notAdjacent;
    final source = board.tileAt(move.from);
    if (source == null) return MoveRejection.emptySource;
    if (board.isBlocked(move.to)) return MoveRejection.blocked;
    if (gravity && move.from.row != move.to.row) {
      return MoveRejection.sidewaysOnly;
    }
    final target = board.tileAt(move.to);
    if (target != null && target.value != source.value) {
      // Gravity: pushed against a different tile, it hops onto that stack.
      if (gravity && hopTarget(board, move.to) != null) return null;
      return MoveRejection.valueMismatch;
    }
    return null;
  }

  /// Gravity levels: where a tile pushed sideways into the occupied cell
  /// [to] lands: the first open, empty cell above [to] in its column, below
  /// any rock or ice. Null when that stack is full.
  static Position? hopTarget(Board board, Position to) {
    for (var r = to.row - 1; r >= 0; r--) {
      final p = Position(r, to.col);
      if (board.isBlocked(p)) return null;
      if (board.tileAt(p) == null) return p;
    }
    return null;
  }

  MoveResult apply(GameState state, Move move) {
    if (state.status != GameStatus.playing) {
      return const MoveRejected(MoveRejection.gameOver);
    }
    final level = state.level;
    final rejection = validate(state.board, move, gravity: level.gravity);
    if (rejection != null) return MoveRejected(rejection);

    final snap = state.current;
    final turn = _Turn(snap, level);
    final source = snap.board.tileAt(move.from)!;
    final target = snap.board.tileAt(move.to);

    final hop = target != null && target.value != source.value
        ? hopTarget(snap.board, move.to)
        : null;
    if (target == null || hop != null) {
      final to = hop ?? move.to;
      turn.board = turn.board.withTile(move.from, null).withTile(to, source);
      turn.events.add(TileMoved(tileId: source.id, from: move.from, to: to));
      turn.combo = 0;
    } else {
      turn.combo = snap.combo + 1;
      turn.merge(move.from, move.to, turn.combo);
    }
    turn.settle(this);

    final rng = SeededRandom.fromState(snap.rngState);
    // Only slides (and hops) spawn; merges clear space.
    if (!isWon(turn.board, level, made: turn.made) &&
        (target == null || hop != null) &&
        level.spawns) {
      final spawn = _spawn(
        turn.board,
        rng,
        turn.nextId,
        level,
        turn.bag,
        state.assist,
      );
      if (spawn != null) {
        final (b, e, bag) = spawn;
        turn
          ..board = b
          ..bag = bag
          ..nextId = turn.nextId + 1;
        turn.events.add(e);
        if (level.gravity) {
          turn.events.add(const CascadeStep());
          turn.settle(this);
        }
      }
    }

    var timeLeft = state.timeLeftMs;
    var bonus = 0;
    if (level.hasClock && turn.combo >= 2 && timeLeft != null) {
      bonus = comboTimeBonusMs;
      timeLeft += bonus;
    }

    return MoveAccepted(
      _advance(
        state,
        snap,
        turn.snapshot(snap.moves + 1, rng.state),
        timeLeftMs: timeLeft,
      ),
      turn.events,
      scoreGained: turn.gained,
      combo: turn.combo,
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
    final turn = _Turn(snap, state.level);
    final charge = snap.blastCharge;
    _mergePairs(turn, pairs);
    turn
      ..charge = charge
      ..combo = 0;
    turn.settle(this);
    final next = _advance(
      state,
      snap,
      turn.snapshot(snap.moves + 1, snap.rngState),
      timeLeftMs: state.timeLeftMs,
    ).copyWith(quickMergesUsed: state.quickMergesUsed + 1);
    return MoveAccepted(next, turn.events, scoreGained: turn.gained);
  }

  /// Merges [pairs], each landing on the tile closer to the board's biggest
  /// tile, ordered outwards from it so the animation reads as a wave. Each
  /// merge scores at the base rate.
  void _mergePairs(_Turn turn, List<(Position, Position)> pairs) {
    final anchor = _biggestTile(turn.board);
    int dist(Position p) =>
        (p.row - anchor.row).abs() + (p.col - anchor.col).abs();
    pairs.sort((a, b) {
      final da = dist(a.$1) + dist(a.$2);
      final db = dist(b.$1) + dist(b.$2);
      return da != db ? da.compareTo(db) : _cmp(a.$1, b.$1);
    });
    for (final (a, b) in pairs) {
      final da = dist(a);
      final db = dist(b);
      final keep = da < db || (da == db && _cmp(a, b) <= 0) ? a : b;
      turn.merge(keep == a ? b : a, keep, 1);
    }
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
    final level = state.level;
    final turn = _Turn(snap, level);
    _mergePairs(turn, quickMergePairs(snap.board));
    if (level.allowsRemoval && !isWon(turn.board, level, made: turn.made)) {
      final values = [for (final (_, t) in turn.board.tiles) t.value];
      if (values.isNotEmpty) {
        final low = values.reduce((a, b) => a < b ? a : b);
        // Only shatter when something bigger survives.
        if (values.any((v) => v > low)) {
          for (final (p, t) in turn.board.tiles.toList()) {
            if (t.value != low) continue;
            turn.board = turn.board.withTile(p, null);
            turn.events.add(TileRemoved(tileId: t.id, at: p));
          }
        }
      }
    }
    if (turn.events.isEmpty) return const MoveRejected(MoveRejection.noPairs);
    turn
      ..charge = 0
      ..combo = 0;
    turn.settle(this);
    turn.charge = 0;
    final next = _advance(
      state,
      snap,
      turn.snapshot(snap.moves + 1, snap.rngState),
      timeLeftMs: state.timeLeftMs,
    );
    return MoveAccepted(next, turn.events, scoreGained: turn.gained);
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
    final turn = _Turn(snap, state.level)
      ..board = snap.board.withTile(at, null);
    turn.events.add(TileRemoved(tileId: tile.id, at: at));
    turn.settle(this);
    final next = _advance(
      state,
      snap,
      turn.snapshot(snap.moves, snap.rngState),
      timeLeftMs: state.timeLeftMs,
    );
    return MoveAccepted(next, turn.events, scoreGained: turn.gained);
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

  /// Whether [board] completes [level]; [made] counts goal tiles made.
  bool isWon(Board board, LevelConfig level, {int made = 0}) {
    if (level.mode == GameMode.bigBlock) return board.tiles.length == 1;
    return switch (level.goalKind) {
      GoalKind.reach => board.maxValue >= level.goal,
      GoalKind.clearIce => board.iceCount == 0,
      GoalKind.makeTiles => made >= level.goalCount,
    };
  }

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

  bool hasLegalMove(Board board, {bool gravity = false}) =>
      legalMoves(board, gravity: gravity).isNotEmpty;

  /// Every legal move on [board]. Each unordered merge pair appears in both
  /// directions because the target cell matters for strategy.
  List<Move> legalMoves(Board board, {bool gravity = false}) {
    final moves = <Move>[];
    for (final (p, _) in board.tiles) {
      for (final n in board.neighbours(p)) {
        final m = Move(p, n);
        if (validate(board, m, gravity: gravity) == null) moves.add(m);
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
    if (isWon(board, s.level, made: s.current.made)) return GameStatus.won;
    if (s.level.hasClock && (s.timeLeftMs ?? 1) <= 0) return GameStatus.lost;
    if (s.movesLeft == 0) return GameStatus.lost;
    return hasLegalMove(board, gravity: s.level.gravity)
        ? GameStatus.playing
        : GameStatus.lost;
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

  /// Spawns the bag's next value in a random empty cell. With [assist] it
  /// prefers a cell next to an equal tile, so a merge is ready. Refills the
  /// bag when it runs out, so the NEXT preview is always known.
  (Board, TileSpawned, List<int>)? _spawn(
    Board board,
    SeededRandom rng,
    int id,
    LevelConfig level,
    List<int> bag,
    bool assist,
  ) {
    final empties = board.emptyPositions;
    if (empties.isEmpty) return null;
    var b = bag.isEmpty ? newBag(rng, level, assist) : bag;
    final value = level.spawnBase * b.first;
    b = b.sublist(1);
    if (b.isEmpty) b = newBag(rng, level, assist);
    var pool = empties;
    if (assist) {
      final helpful = [
        for (final p in empties)
          if (board.neighbours(p).any((n) => board.tileAt(n)?.value == value))
            p,
      ];
      if (helpful.isNotEmpty) pool = helpful;
    }
    final at = pool[rng.nextInt(pool.length)];
    return (
      board.withTile(at, Tile(id: id, value: value)),
      TileSpawned(tileId: id, at: at, value: value),
      b,
    );
  }
}
