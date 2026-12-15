import 'dart:async';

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
}
