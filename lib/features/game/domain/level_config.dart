import 'board.dart';
import 'difficulty.dart';

export 'level_catalog.dart';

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

/// The headline twist of a catalogue level (see [LevelCatalog.twistFor]).
/// Drives the one-time explainer card and the line under the board.
enum LevelFeature {
  classic,
  rocks,
  cascade,
  spike,
  ice,
  make,
  moves,
  rocksAndIce,

  /// A bigger board than the difficulty's own.
  bigBoard,

  /// A smaller board than the difficulty's own.
  smallBoard,

  /// The level opens with a crowded board.
  crowded,

  /// Cascade with rocks or ice in the way.
  cascadeMix,

  /// Make three or four goal tiles.
  makeMany,
}

/// What a level asks for.
enum GoalKind {
  /// Make a tile of [LevelConfig.goal].
  reach,

  /// Break all the ice: merges next to ice chip it.
  clearIce,

  /// Make [LevelConfig.goalCount] tiles of [LevelConfig.goal] (each merge
  /// that creates one counts, even if it is merged again later).
  makeTiles;

  static GoalKind fromName(String? name) =>
      GoalKind.values.firstWhere((k) => k.name == name, orElse: () => reach);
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
    this.goalKind = GoalKind.reach,
    this.goalCount = 1,
    this.walls = const {},
    this.gravity = false,
    this.spike = false,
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

  final GoalKind goalKind;

  /// Tiles to make for [GoalKind.makeTiles].
  final int goalCount;

  /// Starting rocks and ice: cell index (row * size + col) -> [Wall] code.
  final Map<int, int> walls;

  /// Cascade level: tiles fall down, and touching equal tiles merge on
  /// their own in chain reactions. Players slide tiles sideways.
  final bool gravity;

  /// A "Hard Level" peak in the sawtooth difficulty curve.
  final bool spike;

  /// Shifts the seed (see [LevelCatalog.seedSalts]). Not saved or compared:
  /// only the opening board depends on it, and sessions store the board.
  final int seedSalt;

  /// The same level with a different move budget (simulation tools).
  LevelConfig withMoveLimit(int limit) => LevelConfig(
    difficulty: difficulty,
    number: number,
    goal: goal,
    mode: mode,
    spawnBase: spawnBase,
    gridSize: gridSize,
    timeLimitSeconds: timeLimitSeconds,
    moveLimit: limit,
    quickMerges: quickMerges,
    startTiles: startTiles,
    seedSalt: seedSalt,
    goalKind: goalKind,
    goalCount: goalCount,
    walls: walls,
    gravity: gravity,
    spike: spike,
  );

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
    if (goalKind != GoalKind.reach) 'k': goalKind.name,
    if (goalCount != 1) 'gc': goalCount,
    if (walls.isNotEmpty)
      'w': {for (final e in walls.entries) '${e.key}': e.value},
    if (gravity) 'gr': true,
    if (spike) 'sp': true,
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
    goalKind: GoalKind.fromName(json['k'] as String?),
    goalCount: json['gc'] as int? ?? 1,
    walls: {
      for (final e in ((json['w'] as Map?) ?? const {}).entries)
        int.parse(e.key as String): e.value as int,
    },
    gravity: json['gr'] as bool? ?? false,
    spike: json['sp'] as bool? ?? false,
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
      other.startTiles == startTiles &&
      other.goalKind == goalKind &&
      other.goalCount == goalCount &&
      other.gravity == gravity &&
      other.spike == spike &&
      _sameWalls(other.walls, walls);

  static bool _sameWalls(Map<int, int> a, Map<int, int> b) =>
      a.length == b.length && a.entries.every((e) => b[e.key] == e.value);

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
    goalKind,
    goalCount,
    gravity,
    spike,
    Object.hashAllUnordered([
      for (final e in walls.entries) e.key * 31 + e.value,
    ]),
  );

  @override
  String toString() => 'Level($id goal $goal base $spawnBase)';
}
