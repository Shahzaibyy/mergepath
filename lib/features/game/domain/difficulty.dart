/// Difficulty tiers shown as the Easy / Medium / Hard pills.
///
/// Each tier maps to a board size read from the mockups:
/// Easy = 3x3 (Level 1 • Goal 16), Medium = 4x4 (Level 4 • Goal 64),
/// Hard = 5x5 (Level 12 • Goal 256).
enum Difficulty {
  easy(boardSize: 3, startTiles: 3, fourSpawnChance: 0.10, label: 'Easy'),
  medium(boardSize: 4, startTiles: 4, fourSpawnChance: 0.15, label: 'Medium'),
  hard(boardSize: 5, startTiles: 6, fourSpawnChance: 0.25, label: 'Hard');

  const Difficulty({
    required this.boardSize,
    required this.startTiles,
    required this.fourSpawnChance,
    required this.label,
  });

  final int boardSize;
  final int startTiles;

  /// Probability that a spawned tile is a 4 instead of a 2.
  final double fourSpawnChance;
  final String label;

  static Difficulty fromName(String? name) => Difficulty.values.firstWhere(
    (d) => d.name == name,
    orElse: () => Difficulty.easy,
  );
}
