import 'package:flutter_test/flutter_test.dart';
import 'package:merge_path/features/game/domain/domain.dart';

const engine = GameEngine();

GameState stateOf(
  Board board, {
  LevelConfig? level,
  List<int> bag = const [1, 1, 1],
}) => GameState(
  level: level ?? LevelCatalog.level(Difficulty.medium, 1),
  status: GameStatus.playing,
  current: BoardSnapshot(
    board: board,
    score: 0,
    moves: 0,
    rngState: 7,
    nextTileId: 100,
    bag: bag,
  ),
);

MoveAccepted play(GameState s, Position from, Position to) =>
    engine.apply(s, Move(from, to)) as MoveAccepted;

LevelConfig custom({
  GoalKind kind = GoalKind.reach,
  int goal = 64,
  int count = 1,
  bool gravity = false,
  int moveLimit = 0,
}) => LevelConfig(
  difficulty: Difficulty.medium,
  number: 1,
  goal: goal,
  goalKind: kind,
  goalCount: count,
  gravity: gravity,
  moveLimit: moveLimit,
);

void main() {
  group('Spawn bag and NEXT preview', () {
    test('every bag holds the same mix of doubles', () {
      for (final d in Difficulty.values) {
        final level = LevelCatalog.level(d, 1);
        for (var seed = 1; seed < 20; seed++) {
          final bag = GameEngine.newBag(SeededRandom(seed), level, false);
          expect(bag, hasLength(GameEngine.bagSize));
          expect(
            bag.where((m) => m == 2).length,
            (GameEngine.bagSize * d.fourSpawnChance).round(),
          );
        }
      }
    });

    test('the NEXT preview is exactly what spawns', () {
      var s = engine.newGame(LevelCatalog.level(Difficulty.medium, 2));
      for (var i = 0; i < 40 && s.status == GameStatus.playing; i++) {
        final next = s.nextSpawn!;
        final slide = engine
            .legalMoves(s.board)
            .where((m) => s.board.tileAt(m.to) == null)
            .firstOrNull;
        if (slide == null) break;
        final r = engine.apply(s, slide) as MoveAccepted;
        final spawned = r.events.whereType<TileSpawned>().single;
        expect(spawned.value, next);
        s = r.state;
      }
    });

    test('assist: no doubles off a move budget, spawns beside a match', () {
      final level = LevelCatalog.level(Difficulty.hard, 1).withMoveLimit(0);
      expect(
        GameEngine.newBag(SeededRandom(3), level, true).every((m) => m == 1),
        isTrue,
      );
      final budget = level.withMoveLimit(50);
      expect(
        GameEngine.newBag(SeededRandom(3), budget, true).contains(2),
        isTrue,
      );
      final board = Board.fromValues([
        [2, 0, 0, 0, 0],
        [0, 0, 0, 0, 0],
        [0, 0, 0, 0, 0],
        [0, 0, 0, 0, 0],
        [0, 0, 0, 0, 4],
      ]);
      final s = stateOf(board, level: level).copyWith(assist: true);
      final r = play(s, const Position(4, 4), const Position(3, 4));
      final spawn = r.events.whereType<TileSpawned>().single;
      // A spawned 2 lands next to the existing 2.
      expect(board.neighbours(spawn.at).contains(const Position(0, 0)), isTrue);
    });
  });

  group('Rocks and ice', () {
    test('nothing moves into a rock or ice, spawns avoid them', () {
      final board = Board.fromValues(
        [
          [2, 0, 0],
          [0, 0, 0],
          [0, 0, 0],
        ],
        walls: {const Position(0, 1): Wall.rock, const Position(1, 0): 2},
      );
      expect(
        engine.validate(board, const Move(Position(0, 0), Position(0, 1))),
        MoveRejection.blocked,
      );
      expect(
        engine.validate(board, const Move(Position(0, 0), Position(1, 0))),
        MoveRejection.blocked,
      );
      // Boxed in by walls: no legal move at all.
      expect(engine.hasLegalMove(board), isFalse);
      expect(board.emptyPositions, hasLength(6));
    });

    test('merges beside ice chip it; at zero the cell opens', () {
      final board = Board.fromValues(
        [
          [4, 4, 0],
          [0, 0, 0],
          [0, 0, 0],
        ],
        walls: {const Position(1, 1): 2},
      );
      final level = custom(kind: GoalKind.clearIce);
      var r = play(
        stateOf(board, level: level),
        const Position(0, 0),
        const Position(0, 1),
      );
      expect(r.state.board.wallAt(const Position(1, 1)), 1);
      expect(r.events.whereType<IceCracked>().single.hitsLeft, 1);
      expect(r.state.status, GameStatus.playing);
      // Another merge landing beside it breaks it and wins the level.
      final again = Board.fromValues(
        [
          [0, 8, 8],
          [0, 0, 0],
          [0, 0, 0],
        ],
        walls: {const Position(1, 1): 1},
      );
      r = play(
        stateOf(again, level: level),
        const Position(0, 2),
        const Position(0, 1),
      );
      expect(r.state.board.wallAt(const Position(1, 1)), Wall.open);
      expect(r.state.status, GameStatus.won);
    });

    test('walls survive a save and reload', () {
      final board = Board.fromValues(
        [
          [2, 0],
          [0, 0],
        ],
        walls: {const Position(1, 1): Wall.rock, const Position(0, 1): 3},
      );
      final back = Board.fromJson(board.toJson());
      expect(back.wallAt(const Position(1, 1)), Wall.rock);
      expect(back.wallAt(const Position(0, 1)), 3);
    });
  });

  group('Goals', () {
    test('make N tiles counts each one made', () {
      final level = custom(kind: GoalKind.makeTiles, goal: 8, count: 2);
      final board = Board.fromValues([
        [4, 4, 0, 0],
        [4, 4, 0, 0],
        [0, 0, 0, 0],
        [0, 0, 0, 0],
      ]);
      var r = play(
        stateOf(board, level: level),
        const Position(0, 0),
        const Position(0, 1),
      );
      expect(r.state.current.made, 1);
      expect(r.state.status, GameStatus.playing);
      r = play(r.state, const Position(1, 0), const Position(1, 1));
      expect(r.state.current.made, 2);
      expect(r.state.status, GameStatus.won);
    });

    test('a move budget loses when it runs out', () {
      final level = custom(moveLimit: 1);
      final board = Board.fromValues([
        [2, 0, 0, 0],
        [0, 0, 0, 4],
        [0, 0, 0, 0],
        [0, 0, 0, 0],
      ]);
      final r = play(
        stateOf(board, level: level),
        const Position(0, 0),
        const Position(0, 1),
      );
      expect(r.state.status, GameStatus.lost);
      expect(r.state.lossReason, LossReason.outOfMoves);
    });
  });

  group('Gravity cascades', () {
    final level = custom(gravity: true, goal: 1024);

    test('only sideways moves; tiles fall and chain-merge', () {
      // A 4 slides right, falls onto the 4 below and merges into 8, which
      // then lands beside the other 8 and merges again: a x2 chain.
      final board = Board.fromValues([
        [0, 0, 0, 0],
        [4, 0, 0, 0],
        [16, 0, 0, 0],
        [32, 4, 8, 0],
      ]);
      final s = stateOf(board, level: level, bag: const [1]);
      expect(
        engine.validate(
          board,
          const Move(Position(1, 0), Position(0, 0)),
          gravity: true,
        ),
        MoveRejection.sidewaysOnly,
      );
      final r = play(s, const Position(1, 0), const Position(1, 1));
      final merges = r.events.whereType<TilesMerged>().toList();
      expect(merges.map((m) => m.newValue), containsAllInOrder([8, 16]));
      expect(r.combo, greaterThanOrEqualTo(2));
      expect(r.events.whereType<CascadeStep>(), isNotEmpty);
      // At rest no two touching tiles are equal.
      expect(engine.quickMergePairs(r.state.board), isEmpty);
      // And nothing floats.
      for (final (p, _) in r.state.board.tiles) {
        final below = Position(p.row + 1, p.col);
        if (r.state.board.contains(below)) {
          expect(r.state.board.tileAt(below), isNotNull, reason: '$p');
        }
      }
    });

    test('pushed into a taller stack, a tile hops on top', () {
      final board = Board.fromValues([
        [0, 0, 0],
        [0, 8, 0],
        [2, 4, 0],
      ]);
      final s = stateOf(
        board,
        level: const LevelConfig(
          difficulty: Difficulty.easy,
          number: 1,
          goal: 1024,
          gravity: true,
        ),
        bag: const [1],
      );
      final r = play(s, const Position(2, 0), const Position(2, 1));
      final hop = r.events.whereType<TileMoved>().first;
      expect(hop.to, const Position(0, 1));
    });
  });

  group('Difficulty model', () {
    test('the solver wins every catalogue level', () {
      const model = DifficultyModel();
      for (final d in Difficulty.values) {
        for (final level in LevelCatalog.levelsFor(d)) {
          expect(model.play(level).won, isTrue, reason: level.id);
        }
      }
    });

    test('move budgets leave the solver room', () {
      for (final d in Difficulty.values) {
        for (final l in LevelCatalog.levelsFor(d)) {
          if (!l.hasMoveLimit) continue;
          expect(
            LevelCatalog.solverMovesFor(l.id),
            lessThanOrEqualTo(l.moveLimit),
            reason: l.id,
          );
        }
      }
    });

    test('Hard Levels are 5 and 10 of every world, then a breather', () {
      for (final d in Difficulty.values) {
        final ls = LevelCatalog.levelsFor(d);
        expect(
          [
            for (final l in ls)
              if (l.spike) l.number,
          ],
          [
            for (var w = 0; w < 5; w++) ...[w * 12 + 5, w * 12 + 10],
          ],
        );
        // The breather after each world's second Hard Level has no rocks.
        expect(ls[10].walls, isEmpty);
      }
    });
  });
}
