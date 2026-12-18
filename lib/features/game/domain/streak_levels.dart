import 'difficulty.dart';
import 'game_engine.dart';
import 'hint_solver.dart';
import 'level_config.dart';

/// Special levels unlocked by winning [winsNeeded] levels in a row. They
/// alternate: Time Attack, then One Big Block, then Time Attack again, each
/// with a fresh seed.
abstract final class StreakLevels {
  /// Consecutive wins that unlock the next streak level.
  static const winsNeeded = 5;

  /// Tokens for clearing a streak level.
  static const rewardTokens = 3;

  /// Mode of the [index]-th streak level (0-based: streak levels won so far).
  static GameMode modeFor(int index) =>
      index.isEven ? GameMode.timeAttack : GameMode.bigBlock;

  static LevelConfig forIndex(int index) =>
      modeFor(index) == GameMode.timeAttack
      ? timeAttack(index + 1)
      : bigBlock(index + 1);

  /// Time Attack: Hard spawns on a 4x4 board, reach 512 before the clock.
  ///
  /// Spawns are 8s and 16s, so 512 is 6 doublings away, the same depth as a
  /// mid Medium level (about 150 moves). The limit is tuned with
  /// tool/simulate.dart so a steady pace of ~1 move per second wins with a
  /// little time to spare; combos add +1s each.
  static LevelConfig timeAttack(int number) => LevelConfig(
    difficulty: Difficulty.hard,
    number: number,
    goal: 512,
    mode: GameMode.timeAttack,
    spawnBase: 8,
    gridSize: 4,
    startTiles: 5,
    timeLimitSeconds: timeAttackSeconds,
    quickMerges: 3,
  );

  static const timeAttackSeconds = 180;

  /// Tiles on a One Big Block board.
  static const bigBlockTiles = 14;

  static final Map<int, LevelConfig> _bigBlockCache = {};

  /// One Big Block: a 5x5 board of tiles summing to 1024, no spawns. Merge
  /// it down to one tile within the move limit.
  ///
  /// The limit comes from actually solving the board: the Big Block solver's
  /// move count plus 50% slack (the beam search is near-optimal; people
  /// aren't). At least `tiles - 1` merges are always
  /// needed, since each merge removes exactly one tile.
  static LevelConfig bigBlock(int number) =>
      _bigBlockCache.putIfAbsent(number, () {
        final base = LevelConfig(
          difficulty: Difficulty.hard,
          number: number,
          goal: 1024,
          mode: GameMode.bigBlock,
          spawnBase: 4,
          gridSize: 5,
          startTiles: bigBlockTiles,
          quickMerges: 2,
        );
        final solved = solverMoves(base);
        final limit = (solved * 1.5).ceil();
        return LevelConfig(
          difficulty: base.difficulty,
          number: number,
          goal: base.goal,
          mode: base.mode,
          spawnBase: base.spawnBase,
          gridSize: base.gridSize,
          startTiles: base.startTiles,
          quickMerges: base.quickMerges,
          moveLimit: limit < bigBlockTiles + 4 ? bigBlockTiles + 4 : limit,
        );
      });

  /// Moves the Big Block planner needs for [level] (no move limit).
  static int solverMoves(LevelConfig level) {
    const engine = GameEngine();
    const solver = HintSolver();
    final plan = solver.planBigBlock(engine.newGame(level).board);
    return plan?.length ?? 60;
  }
}
