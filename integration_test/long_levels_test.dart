import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:merge_path/app/app.dart';
import 'package:merge_path/app/app_services.dart';
import 'package:merge_path/app/routes.dart';
import 'package:merge_path/core/widgets/widgets.dart';
import 'package:merge_path/features/game/application/game_cubit.dart';
import 'package:merge_path/features/game/domain/domain.dart';

/// On a real device or emulator: plays the longest levels to the end with
/// the production services (native audio pools, vibration, AdMob).
/// These 300-400 move levels are where the old build crashed.
///
///   `flutter test integration_test -d DEVICE_ID`
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  for (final level in [
    LevelCatalog.level(Difficulty.medium, 12),
    LevelCatalog.level(Difficulty.hard, 12),
  ]) {
    testWidgets('${level.difficulty.label} ${level.number} plays to the end', (
      tester,
    ) async {
      final services = await AppServices.production();
      await services.audio.preload();
      await services.sessions.clear(level);
      await tester.pumpWidget(
        MergePathApp(services: services, initialRoute: Routes.home),
      );
      await tester.pump(const Duration(seconds: 1));
      tester
          .state<NavigatorState>(find.byType(Navigator).first)
          .pushNamed(Routes.game, arguments: level);
      await tester.pump(const Duration(seconds: 1));

      // Cold start compiles shaders; wait for the game screen to appear.
      final title = find.text(
        'LEVEL ${level.number} • GOAL ${formatTileValue(level.goal)}',
      );
      for (var i = 0; i < 100 && title.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final ctx = tester.element(title);
      final cubit = ctx.read<GameCubit>();
      const solver = HintSolver();
      var moves = 0;
      while (cubit.state.game.status == GameStatus.playing && moves < 1500) {
        final g = cubit.state.game;
        await cubit.move(solver.suggestFor(g)!);
        moves++;
        // Real frames so springs, particles, sounds and buzzes all run.
        await tester.pump(const Duration(milliseconds: 16));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pump(const Duration(seconds: 1));
      // ignore: avoid_print
      print(
        '${level.id}: ${cubit.state.game.status.name} after $moves moves, '
        'score ${cubit.state.game.score}',
      );
      expect(cubit.state.game.status, isNot(GameStatus.playing));
      expect(tester.takeException(), isNull);
    });
  }
}
