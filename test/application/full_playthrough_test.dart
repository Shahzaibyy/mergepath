import 'package:flame/components.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:merge_path/app/app_services.dart';
import 'package:merge_path/core/theme/theme_registry.dart';
import 'package:merge_path/features/game/application/game_cubit.dart';
import 'package:merge_path/features/game/domain/domain.dart';
import 'package:merge_path/features/game/presentation/flame/merge_path_game.dart';
import 'package:merge_path/features/game/presentation/flame/tile_component.dart';
import 'package:merge_path/features/levels/progress_cubit.dart';

/// Plays all 36 levels start to finish through the real GameCubit, with the
/// Flame board attached and animating, using undo and hint along the way.
/// Medium and Hard late levels run 300-400 moves, which is where players
/// saw crashes.
void main() {
  for (final d in Difficulty.values) {
    for (final level in LevelCatalog.levelsFor(d)) {
      late GameCubit cubit;
      late ProgressCubit progress;

      MergePathGame create() {
        final services = AppServices.test();
        progress = ProgressCubit(services.progress);
        cubit = GameCubit(
          level: level,
          sessions: services.sessions,
          scores: services.scores,
          progress: progress,
          ads: services.ads,
          audio: services.audio,
          haptics: services.haptics,
        );
        return MergePathGame(
          theme: ThemeRegistry.pastelGummy,
          gridSize: level.boardSize,
          goal: level.goal,
          commands: cubit.commands,
          onMoveRequested: cubit.move,
          onReady: cubit.attach,
          onMergeLanded: cubit.mergeLanded,
        );
      }

      testWithGame<MergePathGame>(
        '${d.label} level ${level.number} (goal ${level.goal}) plays to the end',
        create,
        (game) async {
          const solver = HintSolver();
          var moves = 0;
          while (cubit.state.game.status == GameStatus.playing &&
              moves < 2000) {
            final g = cubit.state.game;
            final m = solver.suggest(g.board, goal: g.level.goal)!;
            await cubit.move(m);
            moves++;
            // Exercise undo and hint now and then (free, token or ad).
            if (moves % 37 == 0) await cubit.undo();
            if (moves % 53 == 0) await cubit.hint();
            await Future<void>.delayed(Duration.zero);
            game.update(moves.isEven ? 1 / 60 : 0.3);
            await game.ready();
          }
          for (var i = 0; i < 90; i++) {
            game.update(1 / 60);
          }
          await game.ready();

          final status = cubit.state.game.status;
          expect(status, isNot(GameStatus.playing));
          expect(cubit.state.result, isNotNull);

          // The board on screen matches the rules' board exactly.
          final board = cubit.state.game.board;
          final tiles = game.board.children.whereType<TileComponent>().toList();
          expect(
            tiles.length,
            board.tiles.length,
            reason: 'screen vs rules:\n$board',
          );
          for (final t in tiles) {
            expect(board.tileAt(t.cell)?.value, t.value);
            expect(t.position, game.board.cellCenter(t.cell));
            expect(t.scale, Vector2.all(1));
          }
          await cubit.close();
          await progress.close();
        },
      );
    }
  }
}
