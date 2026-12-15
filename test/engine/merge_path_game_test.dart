import 'dart:async';
import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:merge_path/core/theme/theme_registry.dart';
import 'package:merge_path/features/game/application/game_cubit.dart';
import 'package:merge_path/features/game/domain/domain.dart';
import 'package:merge_path/features/game/presentation/flame/merge_path_game.dart';
import 'package:merge_path/features/game/presentation/flame/tile_component.dart';

void main() {
  final commands = StreamController<BoardCommand>.broadcast();
  final requested = <Move>[];
  var ready = false;

  MergePathGame create() => MergePathGame(
    theme: ThemeRegistry.pastelGummy,
    gridSize: 4,
    commands: commands.stream,
    onMoveRequested: requested.add,
    onReady: () => ready = true,
  );

  List<TileComponent> tilesOf(MergePathGame g) =>
      g.board.children.whereType<TileComponent>().toList();

  testWithGame<MergePathGame>('syncs tiles from a board', create, (game) async {
    expect(ready, isTrue);
    commands.add(
      SyncBoard(
        Board.fromValues([
          [2, 2, 0, 0],
          [0, 4, 0, 0],
          [0, 0, 0, 0],
          [0, 0, 0, 8],
        ]),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    await game.ready();
    expect(tilesOf(game), hasLength(4));
    expect(tilesOf(game).map((t) => t.value), containsAll([2, 2, 4, 8]));
  });

  testWithGame<MergePathGame>(
    'animates a merge and removes the consumed tile',
    create,
    (game) async {
      commands.add(
        SyncBoard(
          Board.fromValues([
            [2, 2, 0, 0],
            [0, 0, 0, 0],
            [0, 0, 0, 0],
            [0, 0, 0, 0],
          ]),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      await game.ready();
      commands.add(
        const AnimateEvents([
          TilesMerged(
            consumedId: 1,
            survivorId: 2,
            from: Position(0, 0),
            at: Position(0, 1),
            newValue: 4,
          ),
        ]),
      );
      await Future<void>.delayed(Duration.zero);
      game.update(0.5); // run the slide + pop effects to completion
      game.update(0.5);
      await game.ready();
      final tiles = tilesOf(game);
      expect(tiles, hasLength(1));
      expect(tiles.single.value, 4);
      expect(
        tiles.single.position,
        game.board.cellCenter(const Position(0, 1)),
      );
    },
  );

  testWithGame<MergePathGame>('theme can be swapped live', create, (
    game,
  ) async {
    game.theme = ThemeRegistry.darkCasual;
    game.update(0.016);
    expect(game.theme.id, 'dark_casual');
    expect(game.board.size, Vector2.all(4 * 100 + 5 * 12));
  });

  // ---- Drag physics --------------------------------------------------------

  Future<TileComponent> boardWith(
    MergePathGame game,
    List<List<int>> rows,
    Position at,
  ) async {
    commands.add(SyncBoard(Board.fromValues(rows)));
    await Future<void>.delayed(Duration.zero);
    await game.ready();
    requested.clear();
    return tilesOf(game).firstWhere((t) => t.cell == at);
  }

  void settle(MergePathGame game, [double seconds = 1]) {
    for (var t = 0.0; t < seconds; t += 1 / 60) {
      game.update(1 / 60);
    }
  }

  const rows = [
    [2, 0, 0, 0],
    [0, 0, 0, 0],
    [0, 0, 0, 0],
    [0, 0, 0, 4],
  ];

  testWithGame<MergePathGame>(
    'bug repro: a slow drag released halfway goes back home exactly',
    create,
    (game) async {
      final tile = await boardWith(game, rows, const Position(0, 0));
      final stride = game.board.cellStride;
      expect(tile.beginDrag(), isTrue);
      // Slowly to just under half a cell, then let go with no velocity.
      for (var i = 0; i < 20; i++) {
        tile.dragBy(Vector2(stride * 0.45 / 20, 0));
        game.update(1 / 60);
      }
      expect(tile.position.x, greaterThan(tile.home.x + stride * 0.3));
      tile.endDrag(Vector2.zero());
      settle(game);
      expect(requested, isEmpty);
      expect(tile.position, tile.home);
      expect(tile.cell, const Position(0, 0));
      expect(tile.isMoving, isFalse);
    },
  );

  testWithGame<MergePathGame>('a drag past halfway commits the move', create, (
    game,
  ) async {
    final tile = await boardWith(game, rows, const Position(0, 0));
    final stride = game.board.cellStride;
    tile.beginDrag();
    tile.dragBy(Vector2(stride * 0.6, 0));
    tile.endDrag(Vector2.zero());
    expect(requested, [const Move(Position(0, 0), Position(0, 1))]);
  });

  testWithGame<MergePathGame>(
    'a quick short flick commits thanks to its momentum',
    create,
    (game) async {
      final tile = await boardWith(game, rows, const Position(0, 0));
      final stride = game.board.cellStride;
      tile.beginDrag();
      tile.dragBy(Vector2(0, stride * 0.25));
      tile.endDrag(Vector2(0, stride * 6)); // 6 cells per second
      expect(requested, [const Move(Position(0, 0), Position(1, 0))]);
    },
  );

  testWithGame<MergePathGame>(
    'a drag past halfway that is flung back does not commit',
    create,
    (game) async {
      final tile = await boardWith(game, rows, const Position(0, 0));
      final stride = game.board.cellStride;
      tile.beginDrag();
      tile.dragBy(Vector2(stride * 0.55, 0));
      tile.endDrag(Vector2(-stride * 8, 0));
      settle(game);
      expect(requested, isEmpty);
      expect(tile.position, tile.home);
    },
  );

  testWithGame<MergePathGame>(
    'dragging into a wall rubber-bands and never leaves the board',
    create,
    (game) async {
      final tile = await boardWith(game, rows, const Position(0, 0));
      final stride = game.board.cellStride;
      tile.beginDrag();
      tile.dragBy(Vector2(-stride * 3, 0));
      expect(tile.home.x - tile.position.x, lessThan(stride * 0.22));
      tile.endDrag(Vector2(-stride * 5, 0));
      settle(game);
      expect(requested, isEmpty);
      expect(tile.position, tile.home);
    },
  );

  testWithGame<MergePathGame>(
    'only one tile can be dragged at a time',
    create,
    (game) async {
      final a = await boardWith(game, rows, const Position(0, 0));
      final b = tilesOf(game).firstWhere((t) => t.cell == const Position(3, 3));
      expect(a.beginDrag(), isTrue);
      expect(b.beginDrag(), isFalse);
      a.endDrag(Vector2.zero());
      expect(b.beginDrag(), isTrue);
    },
  );

  testWithGame<MergePathGame>(
    'undo in the middle of a merge leaves no ghost tile behind',
    create,
    (game) async {
      await boardWith(game, [
        [2, 2, 0, 0],
        [0, 0, 0, 0],
        [0, 0, 0, 0],
        [0, 0, 0, 0],
      ], const Position(0, 0));
      commands.add(
        const AnimateEvents([
          TilesMerged(
            consumedId: 1,
            survivorId: 2,
            from: Position(0, 0),
            at: Position(0, 1),
            newValue: 4,
          ),
        ]),
      );
      await Future<void>.delayed(Duration.zero);
      game.update(1 / 60); // merge in flight
      commands.add(
        SyncBoard(
          Board.fromValues([
            [2, 2, 0, 0],
            [0, 0, 0, 0],
            [0, 0, 0, 0],
            [0, 0, 0, 0],
          ]),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      settle(game);
      await game.ready();
      final tiles = tilesOf(game);
      expect(tiles, hasLength(2));
      expect(tiles.map((t) => t.value), [2, 2]);
    },
  );

  testWithGame<MergePathGame>(
    'a tile grabbed while it is still sliding cannot end up off the grid',
    create,
    (game) async {
      final tile = await boardWith(game, rows, const Position(0, 0));
      final stride = game.board.cellStride;
      commands.add(
        const AnimateEvents([
          TileMoved(tileId: 1, from: Position(0, 0), to: Position(0, 1)),
        ]),
      );
      await Future<void>.delayed(Duration.zero);
      game.update(1 / 60); // halfway through the slide
      expect(tile.cell, const Position(0, 1));
      expect(tile.beginDrag(), isTrue);
      tile.dragBy(Vector2(0, stride * 0.1));
      tile.endDrag(Vector2.zero());
      settle(game);
      expect(requested, isEmpty);
      expect(tile.position, game.board.cellCenter(const Position(0, 1)));
    },
  );

  testWithGame<MergePathGame>(
    'random play with fast drags always comes to rest on the grid',
    create,
    (game) async {
      const engine = GameEngine();
      var state = engine.newGame(LevelCatalog.level(Difficulty.medium, 9));
      commands.add(SyncBoard(state.board));
      await Future<void>.delayed(Duration.zero);
      await game.ready();
      final rng = math.Random(7);
      for (
        var step = 0;
        step < 150 && state.status == GameStatus.playing;
        step++
      ) {
        final moves = engine.legalMoves(state.board);
        final m = moves[rng.nextInt(moves.length)];
        final r = engine.apply(state, m) as MoveAccepted;
        state = r.state;
        commands.add(AnimateEvents(r.events));
        await Future<void>.delayed(Duration.zero);
        // Sometimes don't even wait for the animation to finish.
        settle(game, rng.nextBool() ? 0.05 : 0.4);
        await game.ready();
      }
      settle(game, 1.5);
      await game.ready();
      final tiles = tilesOf(game);
      expect(tiles.length, state.board.tiles.length);
      final seen = <Position>{};
      for (final t in tiles) {
        expect(seen.add(t.cell), isTrue, reason: 'two tiles share ${t.cell}');
        expect(t.position, game.board.cellCenter(t.cell));
        expect(state.board.tileAt(t.cell)?.value, t.value);
      }
    },
  );
}
