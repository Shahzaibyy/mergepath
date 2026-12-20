import 'board.dart';
import 'level_config.dart';

enum GameStatus { playing, won, lost }

/// Why a level was lost; decides the copy and the continue offer.
enum LossReason { noMoves, timeUp, outOfMoves }

/// The part of the game that undo restores: everything that a move changes.
class BoardSnapshot {
  const BoardSnapshot({
    required this.board,
    required this.score,
    required this.moves,
    required this.rngState,
    required this.nextTileId,
    this.combo = 0,
    this.blastCharge = 0,
    this.bag = const [],
    this.made = 0,
  });

  final Board board;
  final int score;
  final int moves;
  final int rngState;
  final int nextTileId;

  /// Merges in a row without a slide in between (0 after a slide).
  final int combo;

  /// Blast meter charge (see [GameEngine.blastCapacity]). Part of the
  /// snapshot, so undoing a merge also takes back the charge it gave.
  final int blastCharge;

  /// Upcoming spawn multipliers (1 = spawn base, 2 = double), front first.
  /// A shuffled "bag" instead of a coin flip per spawn: every run of the
  /// bag holds the same mix, so there are no long unlucky streaks, and the
  /// front is shown as the NEXT tile.
  final List<int> bag;

  /// Goal tiles made so far ([GoalKind.makeTiles]).
  final int made;

  Map<String, dynamic> toJson() => {
    'board': board.toJson(),
    'score': score,
    'moves': moves,
    'rng': rngState,
    'nextId': nextTileId,
    'combo': combo,
    'blast': blastCharge,
    if (bag.isNotEmpty) 'bag': bag,
    if (made != 0) 'made': made,
  };

  static BoardSnapshot fromJson(Map<String, dynamic> json) => BoardSnapshot(
    board: Board.fromJson(json['board'] as Map<String, dynamic>),
    score: json['score'] as int,
    moves: json['moves'] as int,
    rngState: json['rng'] as int,
    nextTileId: json['nextId'] as int,
    combo: json['combo'] as int? ?? 0,
    blastCharge: json['blast'] as int? ?? 0,
    bag: ((json['bag'] as List?) ?? const []).cast<int>(),
    made: json['made'] as int? ?? 0,
  );
}

/// Full, serialisable state of one level attempt.
class GameState {
  const GameState({
    required this.level,
    required this.current,
    required this.status,
    this.history = const [],
    this.undosUsed = 0,
    this.hintsUsed = 0,
    this.quickMergesUsed = 0,
    this.timeLeftMs,
    this.bonusMoves = 0,
    this.continues = 0,
    this.assist = false,
  });

  final LevelConfig level;
  final BoardSnapshot current;
  final GameStatus status;

  /// Previous snapshots, oldest first (bounded by the engine).
  final List<BoardSnapshot> history;
  final int undosUsed;
  final int hintsUsed;

  /// Quick Merge uses this attempt. Not part of [BoardSnapshot], so undoing
  /// a Quick Merge never refunds it.
  final int quickMergesUsed;

  /// Time attack clock. Like [quickMergesUsed] it is outside the snapshot:
  /// undo restores the board, not the time.
  final int? timeLeftMs;

  /// Extra moves granted by a continue (move-limited levels).
  final int bonusMoves;

  /// Continues taken after a loss this attempt.
  final int continues;

  /// Hidden help after repeated losses on this level: spawns favour cells
  /// next to an equal tile and the bag holds no doubles.
  final bool assist;

  /// Value of the next tile to spawn, or null when nothing spawns.
  int? get nextSpawn => !level.spawns || current.bag.isEmpty
      ? null
      : level.spawnBase * current.bag.first;

  Board get board => current.board;
  int get score => current.score;
  int get moves => current.moves;
  int get combo => current.combo;
  int get blastCharge => current.blastCharge;
  bool get canUndo => history.isNotEmpty;

  int get quickMergesLeft =>
      (level.quickMerges - quickMergesUsed).clamp(0, level.quickMerges);

  /// Moves left on a move-limited level, otherwise null.
  int? get movesLeft => level.hasMoveLimit
      ? (level.moveLimit + bonusMoves - moves).clamp(0, 1 << 30)
      : null;

  LossReason? get lossReason {
    if (status != GameStatus.lost) return null;
    if (level.hasClock && (timeLeftMs ?? 1) <= 0) return LossReason.timeUp;
    if (movesLeft == 0) return LossReason.outOfMoves;
    return LossReason.noMoves;
  }

  GameState copyWith({
    BoardSnapshot? current,
    GameStatus? status,
    List<BoardSnapshot>? history,
    int? undosUsed,
    int? hintsUsed,
    int? quickMergesUsed,
    int? timeLeftMs,
    int? bonusMoves,
    int? continues,
    bool? assist,
  }) => GameState(
    level: level,
    current: current ?? this.current,
    status: status ?? this.status,
    history: history ?? this.history,
    undosUsed: undosUsed ?? this.undosUsed,
    hintsUsed: hintsUsed ?? this.hintsUsed,
    quickMergesUsed: quickMergesUsed ?? this.quickMergesUsed,
    timeLeftMs: timeLeftMs ?? this.timeLeftMs,
    bonusMoves: bonusMoves ?? this.bonusMoves,
    continues: continues ?? this.continues,
    assist: assist ?? this.assist,
  );

  Map<String, dynamic> toJson() => {
    'level': level.toJson(),
    'current': current.toJson(),
    'status': status.name,
    'history': [for (final h in history) h.toJson()],
    'undos': undosUsed,
    'hints': hintsUsed,
    'qm': quickMergesUsed,
    'time': ?timeLeftMs,
    'bonus': bonusMoves,
    'cont': continues,
    if (assist) 'assist': true,
  };

  static GameState fromJson(Map<String, dynamic> json) => GameState(
    level: LevelConfig.fromJson(json['level'] as Map<String, dynamic>),
    current: BoardSnapshot.fromJson(json['current'] as Map<String, dynamic>),
    status: GameStatus.values.byName(json['status'] as String),
    history: [
      for (final h in (json['history'] as List))
        BoardSnapshot.fromJson(h as Map<String, dynamic>),
    ],
    undosUsed: json['undos'] as int? ?? 0,
    hintsUsed: json['hints'] as int? ?? 0,
    quickMergesUsed: json['qm'] as int? ?? 0,
    timeLeftMs: json['time'] as int?,
    bonusMoves: json['bonus'] as int? ?? 0,
    continues: json['cont'] as int? ?? 0,
    assist: json['assist'] as bool? ?? false,
  );
}
