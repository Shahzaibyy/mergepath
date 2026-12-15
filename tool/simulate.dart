// Balance check: lets the hint solver play every level and reports the
// win rate. Run: dart run tool/simulate.dart
// ignore_for_file: avoid_print
import 'package:merge_path/features/game/domain/domain.dart';

void main() {
  const engine = GameEngine();
  const solver = HintSolver();
  for (final d in Difficulty.values) {
    final row = <String>[];
    for (final level in LevelCatalog.levelsFor(d)) {
      var s = engine.newGame(level);
      while (s.status == GameStatus.playing && s.moves < 5000) {
        final m = solver.suggest(s.board, goal: level.goal)!;
        s = (engine.apply(s, m) as MoveAccepted).state;
      }
      row.add(
        'L${level.number}:${level.goal}=${s.status == GameStatus.won ? 'W' : 'L(${s.board.maxValue})'}/${s.moves}',
      );
    }
    print('${d.label.padRight(6)} ${row.join('  ')}');
  }
}
