import 'difficulty.dart';

/// How a level is won or lost.
enum GameMode {
  /// Reach the goal tile. Lost when no move is left.
  classic,

  /// Streak level: reach the goal before the clock runs out.
  timeAttack,

  /// Streak level: no spawns; merge a board that sums to the goal down to a
  /// single tile within a move limit.
  bigBlock;

  bool get isStreak => this != classic;

  static GameMode fromName(String? name) =>
      GameMode.values.firstWhere((m) => m.name == name, orElse: () => classic);
}

/// Static definition of a level. Levels are deterministic: the same level
/// always starts from the same board because the seed is derived from it.
class LevelConfig {
  const LevelConfig({
    required this.difficulty,
    required this.number,
    required this.goal,
    this.mode = GameMode.classic,
    this.spawnBase = 2,
    this.gridSize,
    this.timeLimitSeconds = 0,
    this.moveLimit = 0,
    this.quickMerges = 2,
    this.startTiles,
    this.seedSalt = 0,
  });

  final Difficulty difficulty;

  /// 1-based level number within its difficulty (or streak level index).
  final int number;

  /// Tile value that completes the level.
  final int goal;

  final GameMode mode;

  /// Smallest spawned value; spawns are [spawnBase] or `2 * spawnBase`.
  ///
  /// The rules are scale-invariant: multiplying every value by 2 gives the
  /// same game. So the work a level asks for depends only on the ratio
  /// `goal / spawnBase` (the number of doublings), not on the goal itself.
  final int spawnBase;

  /// Board side; defaults to the difficulty's size.
  final int? gridSize;

  /// Countdown for [GameMode.timeAttack] (0 = no clock).
  final int timeLimitSeconds;

  /// Moves allowed for [GameMode.bigBlock] (0 = unlimited).
  final int moveLimit;

  /// Quick Merge uses granted for this level.
  final int quickMerges;

  /// Tiles on the opening board; defaults to the difficulty's count.
  final int? startTiles;

  /// Shifts the seed (see [LevelCatalog.seedSalts]). Not saved or compared:
  /// only the opening board depends on it, and sessions store the board.
  final int seedSalt;

  int get boardSize => gridSize ?? difficulty.boardSize;

  int get openingTiles => startTiles ?? difficulty.startTiles;

  /// Doublings from a spawned tile to the goal: log2(goal / spawnBase).
  int get doublings {
    var r = goal ~/ spawnBase;
    var k = 0;
    while (r > 1) {
      r >>= 1;
      k++;
    }
    return k;
  }

  bool get hasClock => mode == GameMode.timeAttack && timeLimitSeconds > 0;
  bool get hasMoveLimit => moveLimit > 0;
  bool get spawns => mode != GameMode.bigBlock;

  /// Hammer and the Blast's shatter remove value from the board, which
  /// would make a One Big Block board unwinnable (its tiles must sum to
  /// the goal). There the Blast only merges.
  bool get allowsRemoval => mode != GameMode.bigBlock;

  int get seed =>
      (difficulty.index + 1) * 100003 +
      number * 7919 +
      mode.index * 1000003 +
      seedSalt * 15485863;

  /// Stable key for stars and best scores. Classic ids ('easy-3') are the
  /// same as before streak levels existed, so saved progress carries over.
  String get id => switch (mode) {
    GameMode.classic => '${difficulty.name}-$number',
    _ => 'streak-${mode.name}-$number',
  };

  Map<String, dynamic> toJson() => {
    'd': difficulty.name,
    'n': number,
    'g': goal,
    if (mode != GameMode.classic) 'm': mode.name,
    if (spawnBase != 2) 'b': spawnBase,
    'gs': ?gridSize,
    if (timeLimitSeconds != 0) 't': timeLimitSeconds,
    if (moveLimit != 0) 'ml': moveLimit,
    'q': quickMerges,
    'st': ?startTiles,
  };

  /// Reads both current and pre-streak JSON (missing fields get defaults,
  /// so an old saved session decodes to a config that no longer matches
  /// the catalogue and is safely discarded).
  static LevelConfig fromJson(Map<String, dynamic> json) => LevelConfig(
    difficulty: Difficulty.fromName(json['d'] as String?),
    number: json['n'] as int,
    goal: json['g'] as int,
    mode: GameMode.fromName(json['m'] as String?),
    spawnBase: json['b'] as int? ?? 2,
    gridSize: json['gs'] as int?,
    timeLimitSeconds: json['t'] as int? ?? 0,
    moveLimit: json['ml'] as int? ?? 0,
    quickMerges: json['q'] as int? ?? 0,
    startTiles: json['st'] as int?,
  );

  @override
  bool operator ==(Object other) =>
      other is LevelConfig &&
      other.difficulty == difficulty &&
      other.number == number &&
      other.goal == goal &&
      other.mode == mode &&
      other.spawnBase == spawnBase &&
      other.gridSize == gridSize &&
      other.timeLimitSeconds == timeLimitSeconds &&
      other.moveLimit == moveLimit &&
      other.quickMerges == quickMerges &&
      other.startTiles == startTiles;

  @override
  int get hashCode => Object.hash(
    difficulty,
    number,
    goal,
    mode,
    spawnBase,
    gridSize,
    timeLimitSeconds,
    moveLimit,
    quickMerges,
    startTiles,
  );

  @override
  String toString() => 'Level($id goal $goal base $spawnBase)';
}

/// The level catalogue: 12 levels per difficulty.
///
/// Targets double every level: 32, 64, 128 ... 65536. Reaching a goal takes
/// roughly `goal / spawnBase` moves, because merges keep the board's total
/// constant and only spawns add to it. A pure doubling ladder with 2s would
/// therefore make level 12 about 2,000x longer than level 1. Instead the
/// spawn value grows with the level, and [doublingsFor] sets the real
/// difficulty: how many doublings the board must stack. Those curves are
/// capped by what each board size can hold (see tool/simulate.dart).
abstract final class LevelCatalog {
  static const int levelsPerDifficulty = 12;
  static const int firstGoal = 32;

  /// log2(goal / spawnBase) per level. Easy 3x3 tops out at 6 doublings,
  /// Medium 4x4 at 7, Hard 5x5 at 6: its roomy board makes each doubling
  /// cost more moves (about 210 at depth 6, 410 at depth 7), so Hard's edge
  /// is the board and its 25% double spawns, not sheer length.
  static const Map<Difficulty, List<int>> doublingsFor = {
    Difficulty.easy: [3, 4, 4, 4, 5, 5, 5, 5, 5, 6, 6, 6],
    Difficulty.medium: [4, 4, 5, 5, 5, 6, 6, 6, 6, 7, 7, 7],
    Difficulty.hard: [4, 5, 5, 6, 6, 6, 6, 6, 6, 6, 6, 6],
  };

  /// Quick Merge uses per classic level.
  static const Map<Difficulty, int> quickMergesFor = {
    Difficulty.easy: 2,
    Difficulty.medium: 2,
    Difficulty.hard: 3,
  };

  /// Seed shifts for levels whose default opening the hint solver could not
  /// win. With these, every level has a proven winning line (checked by
  /// test/application/full_playthrough_test.dart).
  static const Map<String, int> seedSalts = {
    'easy-4': 3,
    'medium-11': 1,
    'hard-12': 6,
  };

  /// Median moves the hint solver needs, by difficulty and doublings,
  /// over 40 openings each (tool/simulate.dart prints these). Used as
  /// par for stars.
  static const Map<Difficulty, Map<int, int>> medianMoves = {
    Difficulty.easy: {3: 14, 4: 30, 5: 63, 6: 122},
    Difficulty.medium: {4: 41, 5: 89, 6: 147, 7: 271},
    Difficulty.hard: {4: 40, 5: 97, 6: 214},
  };

  /// Par for [level]: the typical move count to reach its goal.
  static int parFor(LevelConfig level) =>
      medianMoves[level.difficulty]?[level.doublings] ??
      (level.doublings <= 0 ? 1 : 2 << level.doublings);

  static int goalFor(int number) => firstGoal << (number - 1);

  static LevelConfig level(Difficulty difficulty, int number) {
    final clamped = number.clamp(1, levelsPerDifficulty);
    final goal = goalFor(clamped);
    final k = doublingsFor[difficulty]![clamped - 1];
    return LevelConfig(
      difficulty: difficulty,
      number: clamped,
      goal: goal,
      spawnBase: goal >> k,
      quickMerges: quickMergesFor[difficulty]!,
      seedSalt: seedSalts['${difficulty.name}-$clamped'] ?? 0,
    );
  }

  static List<LevelConfig> levelsFor(Difficulty difficulty) => [
    for (var i = 1; i <= levelsPerDifficulty; i++) level(difficulty, i),
  ];

  static bool hasNext(LevelConfig config) =>
      config.mode == GameMode.classic && config.number < levelsPerDifficulty;
}
