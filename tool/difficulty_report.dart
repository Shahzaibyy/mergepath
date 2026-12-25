// Difficulty report: solver moves (par), move budget and the win rate of a
// noisy "human-like" player for every catalogue level.
//   dart run tool/difficulty_report.dart [easy|medium|hard] [runs]
// Regenerate the solver table first: dart run tool/level_table.dart
// ignore_for_file: avoid_print
import 'package:merge_path/features/game/domain/domain.dart';

void main(List<String> args) {
  const model = DifficultyModel();
  final only = args.isEmpty ? null : Difficulty.fromName(args.first);
  final runs = args.length > 1 ? int.parse(args[1]) : 40;
  for (final d in Difficulty.values) {
    if (only != null && d != only) continue;
    for (final level in LevelCatalog.levelsFor(d)) {
      final feature = LevelCatalog.twistFor(level.number).feature;
      final rate = model.winRate(level, runs: runs);
      print(
        '${level.id.padRight(10)} ${feature.name.padRight(11)} '
        'par ${LevelCatalog.parFor(level).toString().padLeft(4)} '
        'limit ${level.moveLimit.toString().padLeft(4)}  '
        'win ${(rate * 100).round().toString().padLeft(3)}%',
      );
    }
  }
}
