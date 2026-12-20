import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:merge_path/features/game/domain/domain.dart';

GameState stateFrom(List<List<int>> rows, {int goal = 64, int seed = 42}) {
  final board = Board.fromValues(rows);
  final level = LevelConfig(
    difficulty: rows.length == 3
        ? Difficulty.easy
        : (rows.length == 4 ? Difficulty.medium : Difficulty.hard),
    number: 1,
    goal: goal,
  );
  return GameState(
    level: level,
    status: GameStatus.playing,
    current: BoardSnapshot(
      board: board,
      score: 0,
      moves: 0,
      rngState: seed,
      nextTileId: 100,
    ),
  );
}

void main() {
  const engine = GameEngine();

  group('combo', () {
    test('back-to-back merges multiply points; a slide resets', () {
      var s = stateFrom([
        [2, 2, 4],
        [0, 0, 0],
        [0, 0, 0],
      ]);
      final first = engine.apply(
        s,
        const Move(Position(0, 0), Position(0, 1)),
      ) as MoveAccepted;
      expect(first.combo, 1);
      expect(first.scoreGained, 4);
      s = first.state;
      final second = engine.apply(
        s,
        const Move(Position(0, 1), Position(0, 2)),
      ) as MoveAccepted;
      expect(second.combo, 2);
      expect(second.scoreGained, 10); // 8 * 1.25
      expect(second.state.score, 14);
      final slide = engine.apply(
        second.state,
        const Move(Position(0, 2), Position(1, 2)),
      ) as MoveAccepted;
      expect(slide.combo, 0);
      expect(slide.state.combo, 0);
      // Undo restores the streak too.
      expect(engine.undo(slide.state)!.combo, 2);
    });

    test('multiplier caps at 2x', () {
      expect(GameEngine.pointsFor(64, 1), 64);
      expect(GameEngine.pointsFor(64, 3), 96);
      expect(GameEngine.pointsFor(64, 5), 128);
      expect(GameEngine.pointsFor(64, 50), 128);
    });
  });

  group('newGame', () {
    test('is deterministic per level', () {
      final level = LevelCatalog.level(Difficulty.medium, 4);
      final a = engine.newGame(level);
      final b = engine.newGame(level);
      expect(a.board.toValues(), b.board.toValues());
      expect(a.board.size, 4);
      expect(level.goal, 256);
    });

    test('always offers a merge on the first turn', () {
      for (final d in Difficulty.values) {
        for (final level in LevelCatalog.levelsFor(d)) {
          // Cascade levels merge on their own; there the promise is a move.
          final s = engine.newGame(level);
          if (level.gravity) {
            expect(
              engine.legalMoves(s.board, gravity: true),
              isNotEmpty,
              reason: level.id,
            );
            continue;
          }
          final merges = engine
              .legalMoves(s.board)
              .where((m) => s.board.tileAt(m.to) != null);
          expect(merges, isNotEmpty, reason: level.id);
        }
      }
    });
  });

  group('apply', () {
    test('merges equal neighbours into the target cell', () {
      final s = stateFrom([
        [4, 4, 0],
        [0, 0, 0],
        [0, 0, 0],
      ]);
      final r = engine.apply(s, const Move(Position(0, 0), Position(0, 1)));
      expect(r, isA<MoveAccepted>());
      final ok = r as MoveAccepted;
      expect(ok.state.board.tileAt(const Position(0, 1))!.value, 8);
      expect(ok.state.board.tileAt(const Position(0, 0)), isNull);
      expect(ok.state.score, 8);
      expect(ok.state.moves, 1);
      expect(ok.events.single, isA<TilesMerged>());
      // Merges don't spawn: only the merged tile is left.
      expect(ok.state.board.tiles.length, 1);
    });

    test('moves into an adjacent empty cell', () {
      final s = stateFrom([
        [2, 0, 0],
        [0, 0, 0],
        [0, 0, 0],
      ]);
      final r = engine.apply(
        s,
        const Move(Position(0, 0), Position(1, 0)),
      ) as MoveAccepted;
      expect(r.events.first, isA<TileMoved>());
      expect(r.events.last, isA<TileSpawned>());
      expect(r.state.board.tiles.length, 2);
      expect(r.state.score, 0);
    });

    test('rejects mismatched values, diagonals and empty sources', () {
      final s = stateFrom([
        [2, 4, 0],
        [0, 2, 0],
        [0, 0, 0],
      ]);
      MoveRejection reason(Move m) =>
          (engine.apply(s, m) as MoveRejected).reason;
      expect(
        reason(const Move(Position(0, 0), Position(0, 1))),
        MoveRejection.valueMismatch,
      );
      expect(
        reason(const Move(Position(0, 0), Position(1, 1))),
        MoveRejection.notAdjacent,
      );
      expect(
        reason(const Move(Position(2, 2), Position(2, 1))),
        MoveRejection.emptySource,
      );
      expect(
        reason(const Move(Position(0, 0), Position(-1, 0))),
        MoveRejection.outOfBounds,
      );
    });

    test('reaching the goal wins and skips the spawn', () {
      final s = stateFrom([
        [32, 32, 0],
        [0, 0, 0],
        [0, 0, 0],
      ], goal: 64);
      final r = engine.apply(
        s,
        const Move(Position(0, 0), Position(0, 1)),
      ) as MoveAccepted;
      expect(r.state.status, GameStatus.won);
      expect(r.events.whereType<TileSpawned>(), isEmpty);
    });

    test('a full board with no pairs is lost', () {
      final s = stateFrom([
        [2, 4, 8],
        [16, 32, 64],
        [128, 4, 0],
      ], goal: 1024);
      // Slide the bottom 4 right; the spawn fills the last hole.
      final r = engine.apply(
        s,
        const Move(Position(2, 1), Position(2, 2)),
      ) as MoveAccepted;
      expect(r.state.board.isFull, isTrue);
      expect(
        r.state.status == GameStatus.lost,
        !engine.hasLegalMove(r.state.board),
      );
      final stuck = Board.fromValues([
        [2, 4, 2],
        [4, 2, 4],
        [2, 4, 2],
      ]);
      expect(engine.hasLegalMove(stuck), isFalse);
    });

    test('same state and move always give the same result', () {
      final s = engine.newGame(LevelCatalog.level(Difficulty.hard, 3));
      final m = engine.legalMoves(s.board).first;
      final a = engine.apply(s, m) as MoveAccepted;
      final b = engine.apply(s, m) as MoveAccepted;
      expect(a.state.board.toValues(), b.state.board.toValues());
    });
  });

  group('undo', () {
    test('restores the exact previous snapshot', () {
      final s0 = engine.newGame(LevelCatalog.level(Difficulty.easy, 1));
      final m = engine.legalMoves(s0.board).first;
      final s1 = (engine.apply(s0, m) as MoveAccepted).state;
      final back = engine.undo(s1)!;
      expect(back.board.toValues(), s0.board.toValues());
      expect(back.current.rngState, s0.current.rngState);
      expect(back.undosUsed, 1);
      expect(engine.undo(back), isNull);
    });

    test('history is bounded', () {
      const small = GameEngine(historyCapacity: 3);
      var s = stateFrom([
        [2, 0, 0, 0],
        [0, 0, 0, 0],
        [0, 0, 0, 0],
        [0, 0, 0, 0],
      ], goal: 4096);
      for (var i = 0; i < 6; i++) {
        final m = small.legalMoves(s.board).first;
        s = (small.apply(s, m) as MoveAccepted).state;
      }
      expect(s.history.length, 3);
    });
  });

  test('the solver can clear the first level of every difficulty', () {
    const solver = HintSolver();
    for (final d in Difficulty.values) {
      var s = engine.newGame(LevelCatalog.level(d, 1));
      while (s.status == GameStatus.playing && s.moves < 2000) {
        final m = solver.suggest(s.board, goal: s.level.goal)!;
        s = (engine.apply(s, m) as MoveAccepted).state;
      }
      expect(s.status, GameStatus.won, reason: d.name);
    }
  });

  test('every catalogue level has a proven winning line', () {
    const solver = HintSolver();
    for (final d in Difficulty.values) {
      for (final level in LevelCatalog.levelsFor(d)) {
        var s = engine.newGame(level);
        while (s.status == GameStatus.playing && s.moves < 5000) {
          s = (engine.apply(s, solver.suggestFor(s)!) as MoveAccepted).state;
        }
        expect(s.status, GameStatus.won, reason: level.id);
      }
    }
  });

  test('GameState survives a JSON round trip', () {
    final s0 = engine.newGame(LevelCatalog.level(Difficulty.medium, 2));
    final s1 = (engine.apply(
      s0,
      engine.legalMoves(s0.board).first,
    ) as MoveAccepted).state;
    final copy = GameState.fromJson(
      jsonDecode(jsonEncode(s1.toJson())) as Map<String, dynamic>,
    );
    expect(copy.board.toValues(), s1.board.toValues());
    expect(copy.history.length, s1.history.length);
    expect(copy.level, s1.level);
    expect(copy.current.rngState, s1.current.rngState);
  });
}
