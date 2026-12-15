import 'difficulty.dart';

/// Static definition of a level. Levels are deterministic: the same level
/// always starts from the same board because the seed is derived from it.
class LevelConfig {
  const LevelConfig({
    required this.difficulty,
    required this.number,
    required this.goal,
  });

  final Difficulty difficulty;

  /// 1-based level number within its difficulty.
  final int number;

  /// Tile value that completes the level.
  final int goal;

  int get boardSize => difficulty.boardSize;

  int get seed => (difficulty.index + 1) * 100003 + number * 7919;

  String get id => '${difficulty.name}-$number';

  Map<String, dynamic> toJson() => {
    'd': difficulty.name,
    'n': number,
    'g': goal,
  };

  static LevelConfig fromJson(Map<String, dynamic> json) => LevelConfig(
    difficulty: Difficulty.fromName(json['d'] as String?),
    number: json['n'] as int,
    goal: json['g'] as int,
  );

  @override
  bool operator ==(Object other) =>
      other is LevelConfig &&
      other.difficulty == difficulty &&
      other.number == number &&
      other.goal == goal;

  @override
  int get hashCode => Object.hash(difficulty, number, goal);
}

/// The level catalogue: 12 levels per difficulty, matching the 3-column,
/// 4-row grid on the Select Level screen.
abstract final class LevelCatalog {
  static const int levelsPerDifficulty = 12;

  static const Map<Difficulty, List<int>> _goals = {
    Difficulty.easy: [16, 16, 32, 32, 32, 64, 64, 64, 64, 128, 128, 128],
    Difficulty.medium: [32, 32, 32, 64, 64, 64, 128, 128, 128, 128, 256, 256],
    Difficulty.hard: [64, 64, 64, 128, 128, 128, 128, 256, 256, 256, 256, 256],
  };

  static LevelConfig level(Difficulty difficulty, int number) {
    final goals = _goals[difficulty]!;
    final clamped = number.clamp(1, goals.length);
    return LevelConfig(
      difficulty: difficulty,
      number: clamped,
      goal: goals[clamped - 1],
    );
  }

  static List<LevelConfig> levelsFor(Difficulty difficulty) => [
    for (var i = 1; i <= levelsPerDifficulty; i++) level(difficulty, i),
  ];

  static bool hasNext(LevelConfig config) =>
      config.number < levelsPerDifficulty;
}
