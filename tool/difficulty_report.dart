// Difficulty report: solver moves (par) for every catalogue level and the
// win rate of a noisy "human-like" player. Run:
//   dart run tool/difficulty_report.dart          (report)
//   dart run tool/difficulty_report.dart --table  (solverMoves table)
// ignore_for_file: avoid_print
import 'package:merge_path/features/game/domain/domain.dart';

void main(List<String> args) {
  const model = DifficultyModel();
  final table = args.contains('--table');
  final runs = table ? 0 : 60;
  final out = <String>[];
  for (final d in Difficulty.values) {
    for (final level in LevelCatalog.levelsFor(d)) {
      final feature = LevelCatalog.schedule[level.number - 1];
      final moves = model.solverMoves(level);
      if (table) {
        if (feature != LevelFeature.classic && moves != null) {
          out.add("    '${level.id}': $moves,");
        }
        continue;
      }
      final rate = model.winRate(level, runs: runs);
      final assisted = model.winRate(level, runs: runs, assist: true);
      print(
        '${level.id.padRight(10)} ${feature.name.padRight(11)} '
        'solver ${moves == null ? 'LOSS' : '$moves'.padLeft(4)} '
        'limit ${level.moveLimit.toString().padLeft(4)}  '
        'win ${(rate * 100).round().toString().padLeft(3)}%  '
        'assisted ${(assisted * 100).round().toString().padLeft(3)}%',
      );
    }
  }
  if (table) print(out.join('\n'));
}
