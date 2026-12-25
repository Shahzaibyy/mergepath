import 'package:flame/components.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:merge_path/app/app_services.dart';
import 'package:merge_path/core/theme/theme_registry.dart';
import 'package:merge_path/features/economy/economy.dart';
import 'package:merge_path/features/game/application/game_cubit.dart';
import 'package:merge_path/features/game/domain/domain.dart';
import 'package:merge_path/features/game/presentation/flame/merge_path_game.dart';
import 'package:merge_path/features/game/presentation/flame/tile_component.dart';
import 'package:merge_path/features/levels/progress_cubit.dart';

/// Plays world 1 (levels 1-12) of every difficulty plus one level of each
/// new twist from worlds 2-5, start to finish through the real GameCubit,
/// with the Flame board attached and animating, using undo and hint along
/// the way. (Every one of the 180 levels is proven winnable within its
/// budget by the pure-domain test in mechanics_test.dart.)
/// Medium and Hard late levels run 300-400 moves, which is where players
/// saw crashes.
void main() {
  final levels = [
    for (final d in Difficulty.values) ...[
      ...LevelCatalog.levelsFor(d).take(12),
      for (final n in [14, 16, 18, 19, 32, 41]) LevelCatalog.level(d, n),
    ],
    StreakLevels.timeAttack(1),
    StreakLevels.bigBlock(2),
  ];
  for (final level in levels) {
    {
      final d = level.difficulty;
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
          valueScale: level.spawnBase ~/ 2,
          commands: cubit.commands,
          onMoveRequested: cubit.move,
          onReady: cubit.attach,
          onMergeLanded: cubit.mergeLanded,
        );
      }

      testWithGame<MergePathGame>(
        '${level.mode.isStreak ? level.mode.name : d.label} level '
        '${level.number} (goal ${level.goal}) plays to the end',
        create,
        (game) async {
          const solver = HintSolver();
          var moves = 0;
          while (cubit.state.game.status == GameStatus.playing &&
              moves < 2000) {
            final g = cubit.state.game;
            final m = solver.suggestFor(g)!;
            await cubit.move(m);
            moves++;
            // Exercise undo and hint now and then (free, token or ad).
            if (moves % 37 == 0) await cubit.undo();
            if (moves % 53 == 0) await cubit.hint();
            if (moves % 71 == 0) await cubit.quickMerge();
            await Future<void>.delayed(Duration.zero);
            // Streak levels: half a second of clock per move.
            cubit.advanceClock(500);
            game.update(moves.isEven ? 1 / 60 : 0.3);
            await game.ready();
          }
          // Long enough for the longest cascade and the board's resync.
          for (var i = 0; i < 240; i++) {
            game.update(1 / 60);
          }
          await game.ready();

          // Every level has a proven winning line (see seedSalts). Undo
          // and hint along the way change the spawns, so a loss here can
          // only come from them; still, all 36 should end in a win.
          final status = cubit.state.game.status;
          expect(status, isNot(GameStatus.playing));
          expect(cubit.state.result, isNotNull);

          // The board on screen matches the rules' board exactly, except
          // that a win bursts up to [Economy.burstCoinCap] leftover tiles
          // into coins.
          final board = cubit.state.game.board;
          final tiles = game.board.children.whereType<TileComponent>().toList();
          final burst = status == GameStatus.won
              ? (board.tiles.length - 1).clamp(0, Economy.burstCoinCap)
              : 0;
          expect(
            tiles.length,
            board.tiles.length - burst,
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
