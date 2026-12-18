// Balance check: lets the hint solver play every level and reports the
// result and move count. Run: dart run tool/simulate.dart
//
// Moves grow with goal / spawnBase (merges keep the board total; only
// spawns add to it), which is why the catalogue scales spawns with the
// level instead of keeping 2s while the goal doubles.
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
        s = (engine.apply(s, solver.suggestFor(s)!) as MoveAccepted).state;
      }
      final won = s.status == GameStatus.won;
      row.add(
        'L${level.number} k${level.doublings}:'
        '${won ? 'W' : 'L'}/${s.moves}',
      );
    }
    print('${d.label.padRight(6)} ${row.join('  ')}');
  }

  // Time attack: solver moves vs. a steady 1 move per second.
  final moves = <int>[];
  var wins = 0;
  for (var n = 1; n <= 40; n += 2) {
    final level = StreakLevels.timeAttack(n);
    var s = engine.newGame(level);
    while (s.status == GameStatus.playing && s.moves < 3000) {
      final r = engine.apply(s, solver.suggestFor(s)!) as MoveAccepted;
      s = engine.elapse(r.state, 1000);
    }
    if (s.status == GameStatus.won) wins++;
    moves.add(s.moves);
  }
  moves.sort();
  print(
    'Time attack @1 move/s: won $wins/${moves.length}, moves '
    'p10 ${moves[moves.length ~/ 10]} median ${moves[moves.length ~/ 2]} '
    'p90 ${moves[moves.length * 9 ~/ 10]} '
    '(limit ${StreakLevels.timeAttackSeconds}s + 1s per combo merge)',
  );

  final bb = <String>[];
  for (var n = 2; n <= 40; n += 2) {
    final level = StreakLevels.bigBlock(n);
    bb.add('${StreakLevels.solverMoves(level)}/${level.moveLimit}');
  }
  print('Big Block planner moves / limit: ${bb.join(' ')}');
}
