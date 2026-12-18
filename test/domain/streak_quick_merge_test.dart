import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:merge_path/features/game/domain/domain.dart';

const engine = GameEngine();

GameState stateFrom(
  List<List<int>> rows, {
  LevelConfig? level,
  int quickMerges = 2,
}) {
  final board = Board.fromValues(rows);
  return GameState(
    level:
        level ??
        LevelConfig(
          difficulty: Difficulty.medium,
          number: 1,
          goal: 2048,
          quickMerges: quickMerges,
          gridSize: rows.length,
        ),
    status: GameStatus.playing,
    current: BoardSnapshot(
      board: board,
      score: 0,
      moves: 0,
      rngState: 1,
      nextTileId: 100,
    ),
  );
}

int sum(Board b) => b.tiles.fold(0, (s, e) => s + e.$2.value);

/// Size of a maximum matching by brute force over edge subsets (tiny boards).
int bruteForceMaxPairs(Board b) {
  final edges = <(Position, Position)>[];
  for (final (p, t) in b.tiles) {
    for (final d in const [Direction.right, Direction.down]) {
      final n = p + d;
      if (b.contains(n) && b.tileAt(n)?.value == t.value) edges.add((p, n));
    }
  }
  var best = 0;
  void go(int i, Set<Position> used, int count) {
    if (count + (edges.length - i) <= best) return;
    if (i == edges.length) {
      if (count > best) best = count;
      return;
    }
    final (a, c) = edges[i];
    if (!used.contains(a) && !used.contains(c)) {
      go(i + 1, {...used, a, c}, count + 1);
    }
    go(i + 1, used, count);
  }

  go(0, {}, 0);
  return best;
}

void main() {
  group('Quick Merge', () {
    test('a row 2-2-2-2 merges both pairs, not just the middle one', () {
      final s = stateFrom([
        [2, 2, 2, 2],
        [0, 0, 0, 0],
        [0, 0, 0, 0],
        [0, 0, 0, 0],
      ]);
      final r = engine.quickMerge(s) as MoveAccepted;
      expect(r.mergeCount, 2);
      final values = r.state.board.tiles.map((e) => e.$2.value).toList();
      expect(values, [4, 4]);
    });

    test('pairs are disjoint and maximum (matches brute force)', () {
      final rng = SeededRandom(2026);
      for (var i = 0; i < 400; i++) {
        final n = 3 + rng.nextInt(2);
        final rows = [
          for (var r = 0; r < n; r++)
            [
              for (var c = 0; c < n; c++)
                const [0, 2, 2, 4, 4, 8][rng.nextInt(6)],
            ],
        ];
        final b = Board.fromValues(rows);
        final pairs = engine.quickMergePairs(b);
        final cells = <Position>{};
        for (final (a, c) in pairs) {
          expect(a.isAdjacentTo(c), isTrue);
          expect(b.tileAt(a)!.value, b.tileAt(c)!.value);
          expect(cells.add(a) && cells.add(c), isTrue, reason: 'disjoint\n$b');
        }
        expect(pairs.length, bruteForceMaxPairs(b), reason: '$b');
      }
    });

    test('keeps the board total, removes one tile per pair, never spawns', () {
      final s = stateFrom([
        [8, 8, 4, 0],
        [2, 2, 4, 0],
        [16, 0, 0, 0],
        [16, 0, 2, 2],
      ]);
      final r = engine.quickMerge(s) as MoveAccepted;
      expect(sum(r.state.board), sum(s.board));
      expect(r.state.board.tiles.length, s.board.tiles.length - r.mergeCount);
      expect(r.events.whereType<TileSpawned>(), isEmpty);
      expect(r.state.moves, 1);
      expect(r.state.combo, 0);
      expect(
        r.scoreGained,
        r.events.whereType<TilesMerged>().fold<int>(0, (s, e) => s + e.points),
      );
      expect(r.state.score, r.scoreGained);
    });

    test('merged tiles land towards the biggest tile', () {
      final s = stateFrom([
        [64, 4, 4],
        [0, 0, 0],
        [0, 0, 0],
      ]);
      final r = engine.quickMerge(s) as MoveAccepted;
      expect(r.state.board.toValues()[0], [64, 8, 0]);
    });

    test(
      'one Undo reverses the whole Quick Merge; the use is not refunded',
      () {
        final s = stateFrom([
          [2, 2, 4, 4],
          [8, 8, 0, 0],
          [0, 0, 0, 0],
          [0, 0, 0, 0],
        ]);
        final merged = (engine.quickMerge(s) as MoveAccepted).state;
        expect(merged.quickMergesUsed, 1);
        expect(merged.history, hasLength(1));
        final back = engine.undo(merged)!;
        expect(back.board.toValues(), s.board.toValues());
        expect(back.score, 0);
        expect(back.moves, 0);
        expect(back.quickMergesUsed, 1);
        expect(back.quickMergesLeft, 1);
      },
    );

    test('is rejected without pairs or without uses left', () {
      final none = stateFrom([
        [2, 4],
        [8, 16],
      ]);
      expect(
        (engine.quickMerge(none) as MoveRejected).reason,
        MoveRejection.noPairs,
      );
      final spent = stateFrom([
        [2, 2],
        [0, 0],
      ], quickMerges: 0);
      expect(
        (engine.quickMerge(spent) as MoveRejected).reason,
        MoveRejection.noQuickMerges,
      );
    });

    test('reaching the goal with a Quick Merge wins', () {
      final s = stateFrom(
        [
          [16, 16],
          [0, 0],
        ],
        level: const LevelConfig(
          difficulty: Difficulty.easy,
          number: 1,
          goal: 32,
          gridSize: 2,
        ),
      );
      expect(
        (engine.quickMerge(s) as MoveAccepted).state.status,
        GameStatus.won,
      );
    });
  });

  group('One Big Block', () {
    test('every board sums to 1024 in powers of two, with room to move', () {
      for (var n = 1; n <= 30; n++) {
        final level = StreakLevels.bigBlock(n);
        final s = engine.newGame(level);
        expect(s.board.size, 5);
        expect(sum(s.board), 1024, reason: 'seed $n');
        expect(s.board.tiles.length, StreakLevels.bigBlockTiles);
        for (final (_, t) in s.board.tiles) {
          expect(t.value & (t.value - 1), 0);
          expect(t.value, greaterThanOrEqualTo(4));
        }
        expect(s.board.emptyPositions, isNotEmpty);
      }
    });

    test('the planner solves every board well within its move limit', () {
      const solver = HintSolver();
      for (var n = 1; n <= 12; n++) {
        final level = StreakLevels.bigBlock(n);
        var s = engine.newGame(level);
        final plan = solver.planBigBlock(s.board)!;
        expect(plan.length, lessThan(level.moveLimit));
        // At least one merge per tile removed.
        expect(
          plan.length,
          greaterThanOrEqualTo(StreakLevels.bigBlockTiles - 1),
        );
        for (final m in plan) {
          s = (engine.apply(s, m) as MoveAccepted).state;
          expect(sum(s.board), 1024); // merges conserve the total
        }
        expect(s.status, GameStatus.won);
        expect(s.board.tiles.single.$2.value, 1024);
      }
    });

    test('slides never spawn and running out of moves loses', () {
      final level = StreakLevels.bigBlock(1);
      var s = engine.newGame(level);
      // Shuffle one tile back and forth until the limit runs out.
      final (p, _) = s.board.tiles.firstWhere(
        (e) => s.board.neighbours(e.$1).any((n) => s.board.tileAt(n) == null),
      );
      final to = s.board
          .neighbours(p)
          .firstWhere((n) => s.board.tileAt(n) == null);
      var forward = true;
      while (s.status == GameStatus.playing) {
        final r = engine.apply(
          s,
          forward ? Move(p, to) : Move(to, p),
        ) as MoveAccepted;
        expect(r.events.whereType<TileSpawned>(), isEmpty);
        s = r.state;
        forward = !forward;
      }
      expect(s.status, GameStatus.lost);
      expect(s.lossReason, LossReason.outOfMoves);
      expect(s.movesLeft, 0);

      final more = engine.extend(s, moves: 6)!;
      expect(more.status, GameStatus.playing);
      expect(more.movesLeft, 6);
      expect(more.continues, 1);
    });

    test('splitting is the inverse of merging', () {
      for (var seed = 1; seed < 200; seed++) {
        final v = GameEngine.splitIntoTiles(1024, 14, SeededRandom(seed));
        expect(v.fold(0, (a, b) => a + b), 1024);
        // Pair up from the smallest value: always possible down to one.
        final counts = <int, int>{};
        for (final x in v) {
          counts[x] = (counts[x] ?? 0) + 1;
        }
        for (var x = 4; x < 1024; x *= 2) {
          final c = counts[x] ?? 0;
          expect(c.isEven, isTrue, reason: 'seed $seed value $x');
          counts[x * 2] = (counts[x * 2] ?? 0) + c ~/ 2;
        }
        expect(counts[1024], 1);
      }
    });
  });

  group('Time Attack', () {
    final level = StreakLevels.timeAttack(1);

    test('is a Hard 4x4 race to 512 with a clock', () {
      final s = engine.newGame(level);
      expect(level.difficulty, Difficulty.hard);
      expect(s.board.size, 4);
      expect(level.goal, 512);
      expect(s.timeLeftMs, StreakLevels.timeAttackSeconds * 1000);
    });

    test('the clock running out loses, and undo cannot buy time back', () {
      var s = engine.newGame(level);
      s = (engine.apply(
        s,
        engine.legalMoves(s.board).first,
      ) as MoveAccepted).state;
      s = engine.elapse(s, 60000);
      expect(s.status, GameStatus.playing);
      expect(s.timeLeftMs, StreakLevels.timeAttackSeconds * 1000 - 60000);
      s = engine.elapse(s, 1 << 30);
      expect(s.status, GameStatus.lost);
      expect(s.lossReason, LossReason.timeUp);
      expect(s.timeLeftMs, 0);
      expect(engine.undo(s), isNull);

      final more = engine.extend(s, seconds: 30)!;
      expect(more.status, GameStatus.playing);
      expect(more.timeLeftMs, 30000);
    });

    test('undo restores the board but not the time', () {
      var s = engine.newGame(level);
      s = (engine.apply(
        s,
        engine.legalMoves(s.board).first,
      ) as MoveAccepted).state;
      s = engine.elapse(s, 5000);
      final back = engine.undo(s)!;
      expect(back.moves, 0);
      expect(back.timeLeftMs, s.timeLeftMs);
    });

    test('back-to-back merges add a second each', () {
      final s = stateFrom([
        [8, 8, 16, 0],
        [0, 0, 0, 0],
        [0, 0, 0, 0],
        [0, 0, 0, 0],
      ], level: level).copyWith(timeLeftMs: 10000);
      final a = engine.apply(
        s,
        const Move(Position(0, 0), Position(0, 1)),
      ) as MoveAccepted;
      expect(a.timeBonusMs, 0);
      final b = engine.apply(
        a.state,
        const Move(Position(0, 1), Position(0, 2)),
      ) as MoveAccepted;
      expect(b.combo, 2);
      expect(b.timeBonusMs, GameEngine.comboTimeBonusMs);
      expect(b.state.timeLeftMs, 11000);
    });
  });

  group('Scaled levels', () {
    test('spawns are the level base or its double', () {
      final level = LevelCatalog.level(Difficulty.hard, 9);
      var s = engine.newGame(level);
      final seen = <int>{};
      for (var i = 0; i < 60 && s.status == GameStatus.playing; i++) {
        final slide = engine
            .legalMoves(s.board)
            .where((m) => s.board.tileAt(m.to) == null)
            .firstOrNull;
        if (slide == null) break;
        final r = engine.apply(s, slide) as MoveAccepted;
        seen.addAll(r.events.whereType<TileSpawned>().map((e) => e.value));
        s = r.state;
      }
      expect(seen.difference({level.spawnBase, level.spawnBase * 2}), isEmpty);
    });

    test('points follow the tier, not the inflated number', () {
      // A 2->4 merge on a base-2 level and a 64->128 merge on a base-64
      // level are the same play and score the same.
      expect(
        GameEngine.pointsFor(4, 1),
        GameEngine.pointsFor(128, 1, base: 64),
      );
    });
  });

  group('Saved data', () {
    test('pre-update session JSON decodes and is safely discarded', () {
      final old = {'d': 'easy', 'n': 3, 'g': 32};
      final l = LevelConfig.fromJson(old);
      expect(l.mode, GameMode.classic);
      expect(l == LevelCatalog.level(Difficulty.easy, 3), isFalse);
    });

    test('streak level state survives a JSON round trip', () {
      var s = engine.newGame(StreakLevels.timeAttack(2));
      s = engine.elapse(s, 1234);
      s = (engine.quickMerge(s) as MoveAccepted).state;
      final copy = GameState.fromJson(
        jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>,
      );
      expect(copy.level, s.level);
      expect(copy.timeLeftMs, s.timeLeftMs);
      expect(copy.quickMergesUsed, 1);
    });
  });
}
