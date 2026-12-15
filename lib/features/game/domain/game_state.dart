import 'board.dart';
import 'level_config.dart';

enum GameStatus { playing, won, lost }

/// The part of the game that undo restores: everything that a move changes.
class BoardSnapshot {
  const BoardSnapshot({
    required this.board,
    required this.score,
    required this.moves,
    required this.rngState,
    required this.nextTileId,
    this.combo = 0,
  });

  final Board board;
  final int score;
  final int moves;
  final int rngState;
  final int nextTileId;

  /// Merges in a row without a slide in between (0 after a slide).
  final int combo;

  Map<String, dynamic> toJson() => {
    'board': board.toJson(),
    'score': score,
    'moves': moves,
    'rng': rngState,
    'nextId': nextTileId,
    'combo': combo,
  };

  static BoardSnapshot fromJson(Map<String, dynamic> json) => BoardSnapshot(
    board: Board.fromJson(json['board'] as Map<String, dynamic>),
    score: json['score'] as int,
    moves: json['moves'] as int,
    rngState: json['rng'] as int,
    nextTileId: json['nextId'] as int,
    combo: json['combo'] as int? ?? 0,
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
  });

  final LevelConfig level;
  final BoardSnapshot current;
  final GameStatus status;

  /// Previous snapshots, oldest first (bounded by the engine).
  final List<BoardSnapshot> history;
  final int undosUsed;
  final int hintsUsed;

  Board get board => current.board;
  int get score => current.score;
  int get moves => current.moves;
  int get combo => current.combo;
  bool get canUndo => history.isNotEmpty;
  int get assistsUsed => undosUsed + hintsUsed;

  GameState copyWith({
    BoardSnapshot? current,
    GameStatus? status,
    List<BoardSnapshot>? history,
    int? undosUsed,
    int? hintsUsed,
  }) => GameState(
    level: level,
    current: current ?? this.current,
    status: status ?? this.status,
    history: history ?? this.history,
    undosUsed: undosUsed ?? this.undosUsed,
    hintsUsed: hintsUsed ?? this.hintsUsed,
  );

  Map<String, dynamic> toJson() => {
    'level': level.toJson(),
    'current': current.toJson(),
    'status': status.name,
    'history': [for (final h in history) h.toJson()],
    'undos': undosUsed,
    'hints': hintsUsed,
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
  );
}
