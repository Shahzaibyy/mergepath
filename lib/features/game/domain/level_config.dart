import 'board.dart';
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

/// The twist a catalogue level adds (see [LevelCatalog.schedule]).
enum LevelFeature {
  classic,
  rocks,
  cascade,
  spike,
  ice,
  make,
  moves,
  rocksAndIce,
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
    'easy-10': 1,
    'medium-3': 1,
    'medium-10': 19,
    'medium-5': 2,
    'medium-11': 1,
    'medium-12': 18,
    'hard-5': 2,
    'hard-10': 1,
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

  /// Moves the hint solver needs on each special level, measured with
  /// tool/simulate.dart (no move limit). Par for stars on those levels and
  /// the base for their move limits.
  static const Map<String, int> solverMoves = {
    'easy-3': 13,
    'easy-4': 12,
    'easy-5': 28,
    'easy-6': 10,
    'easy-7': 57,
    'easy-8': 62,
    'easy-9': 12,
    'easy-10': 57,
    'easy-12': 55,
    'medium-3': 31,
    'medium-4': 28,
    'medium-5': 133,
    'medium-6': 41,
    'medium-7': 109,
    'medium-8': 223,
    'medium-9': 32,
    'medium-10': 114,
    'medium-12': 71,
    'hard-3': 48,
    'hard-4': 22,
    'hard-5': 112,
    'hard-6': 47,
    'hard-7': 196,
    'hard-8': 191,
    'hard-9': 85,
    'hard-10': 121,
    'hard-12': 127,
  };

  /// Par for [level]: the typical move count to complete it.
  static int parFor(LevelConfig level) =>
      solverMoves[level.id] ??
      medianMoves[level.difficulty]?[level.doublings] ??
      (level.doublings <= 0 ? 1 : 2 << level.doublings);

  static int goalFor(int number) => firstGoal << (number - 1);

  /// What each level number adds, the same for every difficulty. The curve
  /// is a sawtooth: new ideas arrive one at a time, levels 5 and 10 are
  /// Hard Levels (rocks plus a tight move budget), and each is followed by
  /// a gentler level so a hard win is rewarded with a breather.
  static const List<LevelFeature> schedule = [
    LevelFeature.classic, // 1
    LevelFeature.classic, // 2
    LevelFeature.rocks, // 3: geometry
    LevelFeature.cascade, // 4: gravity and chain reactions
    LevelFeature.spike, // 5: Hard Level
    LevelFeature.ice, // 6: a new goal
    LevelFeature.make, // 7: another goal
    LevelFeature.moves, // 8: a move budget
    LevelFeature.rocksAndIce, // 9
    LevelFeature.spike, // 10: Hard Level
    LevelFeature.classic, // 11: breather
    LevelFeature.rocks, // 12: finale
  ];

  /// Rocks per board size: a corner stone, a diagonal pair, four pillars.
  static Map<int, int> rocksFor(int n) => switch (n) {
    3 => const {0: Wall.rock},
    4 => const {5: Wall.rock, 10: Wall.rock},
    _ => const {6: Wall.rock, 8: Wall.rock, 16: Wall.rock, 18: Wall.rock},
  };

  /// Ice per board size: three hits each, four on Hard, and more blocks on
  /// bigger boards.
  static Map<int, int> iceFor(int n) => switch (n) {
    3 => const {1: 3, 7: 3},
    4 => const {1: 3, 7: 3, 8: 3, 14: 3},
    _ => const {2: 4, 10: 4, 12: 4, 14: 4, 22: 4},
  };

  /// Ice that shares the board with rocks: from 4x4 up it is one hit less
  /// (and no centre block on 5x5), or the open space gets too small.
  static Map<int, int> iceWithRocksFor(int n) => n < 4
      ? iceFor(n)
      : {
          for (final e in iceFor(n).entries)
            if (e.key != 12) e.key: e.value - 1,
        };

  /// Hand tuning from the measured win rates.
  static const Map<String, int> doublingAdjust = {
    'medium-5': 1,
    'medium-10': -1,
    'medium-12': -1,
  };

  /// Per-level move budget slack, from the measured win rates.
  static const Map<String, double> moveSlack = {
    'medium-5': 1.5,
    'medium-10': 1.3,
  };

  /// Move budget: solver moves with 35% slack, 25% on a Hard Level.
  static int moveLimitFor(String id, int par, {required bool spike}) {
    final base = solverMoves[id] ?? par;
    return (base * (moveSlack[id] ?? (spike ? 1.25 : 1.35))).ceil();
  }

  static LevelConfig level(Difficulty difficulty, int number) {
    final clamped = number.clamp(1, levelsPerDifficulty);
    final g = goalFor(clamped);
    var k = doublingsFor[difficulty]![clamped - 1];
    final feature = schedule[clamped - 1];
    final n = difficulty.boardSize;
    // Cascades merge on their own and fall into place, so long chains are
    // quick; keep their depth moderate.
    if (feature == LevelFeature.cascade && k > 5) k = 5;
    // Rocks take board space, and space is what deep chains need: one
    // doubling less.
    if (feature == LevelFeature.rocks || feature == LevelFeature.spike) k--;
    // The breather after a Hard Level, and per-level fixes from the
    // measured win rates (tool/difficulty_report.dart).
    if (clamped == 11) k--;
    k += doublingAdjust['${difficulty.name}-$clamped'] ?? 0;
    final id = '${difficulty.name}-$clamped';
    final base = g >> k;
    final plain = LevelConfig(
      difficulty: difficulty,
      number: clamped,
      goal: g,
      spawnBase: base,
    );
    final par = parFor(plain);
    return LevelConfig(
      difficulty: difficulty,
      number: clamped,
      // Making two tiles of half the goal is about the work of one goal.
      goal: feature == LevelFeature.make ? g ~/ 2 : g,
      goalCount: feature == LevelFeature.make ? 2 : 1,
      goalKind: switch (feature) {
        LevelFeature.ice || LevelFeature.rocksAndIce => GoalKind.clearIce,
        LevelFeature.make => GoalKind.makeTiles,
        _ => GoalKind.reach,
      },
      spawnBase: base,
      quickMerges: quickMergesFor[difficulty]!,
      seedSalt: seedSalts[id] ?? 0,
      walls: switch (feature) {
        LevelFeature.rocks || LevelFeature.spike => rocksFor(n),
        LevelFeature.ice => iceFor(n),
        LevelFeature.rocksAndIce => {...rocksFor(n), ...iceWithRocksFor(n)},
        _ => const {},
      },
      gravity: feature == LevelFeature.cascade,
      spike: feature == LevelFeature.spike,
      moveLimit: switch (feature) {
        LevelFeature.moves => moveLimitFor(id, par, spike: false),
        LevelFeature.spike => moveLimitFor(id, par, spike: true),
        _ => 0,
      },
    );
  }

  static List<LevelConfig> levelsFor(Difficulty difficulty) => [
    for (var i = 1; i <= levelsPerDifficulty; i++) level(difficulty, i),
  ];

  static bool hasNext(LevelConfig config) =>
      config.mode == GameMode.classic && config.number < levelsPerDifficulty;
}
