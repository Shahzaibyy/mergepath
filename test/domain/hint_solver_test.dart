import 'package:flutter_test/flutter_test.dart';
import 'package:merge_path/features/game/domain/domain.dart';

void main() {
  const solver = HintSolver();

  test('prefers the biggest merge', () {
    final board = Board.fromValues([
      [2, 2, 0],
      [16, 16, 0],
      [0, 0, 0],
    ]);
    final m = solver.suggest(board)!;
    expect(board.tileAt(m.from)!.value, 16);
    expect(board.tileAt(m.to)!.value, 16);
  });

  test('takes a goal-reaching merge', () {
    final board = Board.fromValues([
      [8, 8, 4],
      [2, 32, 32],
      [4, 2, 4],
    ]);
    final m = solver.suggest(board, goal: 64)!;
    expect(board.tileAt(m.to)!.value, 32);
  });

  test('returns null when stuck', () {
    final board = Board.fromValues([
      [2, 4, 2],
      [4, 2, 4],
      [2, 4, 2],
    ]);
    expect(solver.suggest(board), isNull);
  });

  test('always suggests a legal move', () {
    const engine = GameEngine();
    for (final d in Difficulty.values) {
      final s = engine.newGame(LevelCatalog.level(d, 5));
      final m = solver.suggest(s.board, goal: s.level.goal)!;
      expect(engine.validate(s.board, m), isNull);
    }
  });
}
