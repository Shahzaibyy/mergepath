import 'package:flame/game.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:merge_path/app/app.dart';
import 'package:merge_path/app/app_services.dart';
import 'package:merge_path/app/routes.dart';
import 'package:merge_path/core/ads/ad_service.dart';
import 'package:merge_path/core/persistence/key_value_store.dart';
import 'package:merge_path/core/services/audio_service.dart';
import 'package:merge_path/core/services/haptics_service.dart';
import 'package:merge_path/features/game/application/game_cubit.dart';
import 'package:merge_path/features/game/domain/domain.dart';
import 'package:merge_path/features/game/presentation/flame/merge_path_game.dart';
import 'package:merge_path/features/game/presentation/game_screen.dart';
import 'package:merge_path/features/levels/progress_repository.dart';
import 'package:merge_path/features/settings/data/settings_repository.dart';

/// Captures the raw Play Store screenshots on a device:
///
///   branding/capture_store_shots.sh
///
/// It runs this test and grabs each frame with adb screencap into
/// build/store_shots/.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<AppServices> seeded({String theme = 'pastel_gummy'}) async {
    final s = AppServices(
      store: InMemoryKeyValueStore(),
      audio: SilentAudioService(),
      haptics: NoopHapticsService(),
      ads: FakeAdService(),
    );
    await s.settings.save(
      AppSettings(themeId: theme, seenTutorial: true, seenQuickMergeTip: true),
    );
    final now = DateTime.now();
    String id(Difficulty d, int n) => '${d.name}-$n';
    await s.progress.save(
      PlayerProgress(
        stars: {
          for (var n = 1; n <= 12; n++) id(Difficulty.easy, n): 3,
          for (final (n, st) in [
            (1, 3),
            (2, 3),
            (3, 2),
            (4, 3),
            (5, 3),
            (6, 2),
            (7, 3),
            (8, 3),
          ])
            id(Difficulty.medium, n): st,
          for (var n = 1; n <= 4; n++) id(Difficulty.hard, n): 3,
        },
        coins: 340,
        lastDifficulty: Difficulty.medium,
        lastPlayedDay:
            '${now.year}-${now.month.toString().padLeft(2, '0')}-'
            '${now.day.toString().padLeft(2, '0')}',
        dayStreak: 5,
        winStreak: 4,
      ),
    );
    return s;
  }

  Future<void> session(
    AppServices s,
    LevelConfig level,
    List<List<int>> rows, {
    int score = 0,
    int moves = 0,
    int combo = 0,
  }) {
    final snap = BoardSnapshot(
      board: Board.fromValues(rows),
      score: score,
      moves: moves,
      rngState: level.seed,
      nextTileId: 500,
      combo: combo,
    );
    return s.sessions.save(
      GameState(
        level: level,
        current: snap,
        status: GameStatus.playing,
        history: [snap],
      ),
    );
  }

  Future<void> frames(WidgetTester t, int ms) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await t.pump(const Duration(milliseconds: 16));
    }
  }

  Future<GameCubit> openGame(
    WidgetTester t,
    AppServices s,
    LevelConfig level,
  ) async {
    await t.pumpWidget(MergePathApp(services: s, initialRoute: Routes.levels));
    await frames(t, 600);
    t
        .state<NavigatorState>(find.byType(Navigator).first)
        .pushNamed(Routes.game, arguments: level);
    final title = find.text(levelTitle(level));
    for (var i = 0; i < 100 && title.evaluate().isEmpty; i++) {
      await frames(t, 100);
    }
    await frames(t, 1200);
    return t.element(title).read<GameCubit>();
  }

  // Freezes the game and asks the host (watching the log) to run
  // `adb screencap`. Flutter's own takeScreenshot hangs on some emulators.
  Future<void> shoot(WidgetTester t, String name) async {
    final g = find.byType(GameWidget<MergePathGame>);
    final game = g.evaluate().isEmpty
        ? null
        : t.widget<GameWidget<MergePathGame>>(g).game;
    game?.pauseEngine();
    await t.pump();
    // ignore: avoid_print
    print('STORE_SHOT:$name');
    await frames(t, 3500);
    game?.resumeEngine();
  }

  testWidgets('01 hero merge', (t) async {
    final s = await seeded();
    final level = LevelCatalog.level(Difficulty.hard, 5);
    await session(
      s,
      level,
      [
        [2, 0, 4, 8, 16],
        [0, 2, 8, 32, 64],
        [4, 0, 16, 32, 64],
        [2, 8, 4, 16, 128],
        [0, 2, 0, 4, 8],
      ],
      score: 3420,
      moves: 86,
    );
    final c = await openGame(t, s, level);
    await c.move(const Move(Position(1, 4), Position(2, 4)));
    await frames(t, 170);
    await shoot(t, '01_hero_a');
    await frames(t, 120);
    await shoot(t, '01_hero_b');
  });

  testWidgets('02 combo', (t) async {
    final s = await seeded();
    final level = LevelCatalog.level(Difficulty.medium, 5);
    await session(
      s,
      level,
      [
        [2, 4, 8, 2],
        [4, 16, 16, 8],
        [2, 32, 64, 4],
        [0, 2, 8, 2],
      ],
      score: 1860,
      moves: 54,
      combo: 2,
    );
    final c = await openGame(t, s, level);
    await c.move(const Move(Position(1, 1), Position(1, 2)));
    await frames(t, 200);
    await shoot(t, '02_combo_a');
    await frames(t, 150);
    await shoot(t, '02_combo_b');
  });

  testWidgets('03 levels', (t) async {
    final s = await seeded();
    await t.pumpWidget(MergePathApp(services: s, initialRoute: Routes.levels));
    await frames(t, 1500);
    await shoot(t, '03_levels');
  });

  testWidgets('04 hint', (t) async {
    final s = await seeded();
    final level = LevelCatalog.level(Difficulty.medium, 4);
    await session(
      s,
      level,
      [
        [8, 2, 0, 4],
        [2, 32, 4, 2],
        [16, 64, 32, 8],
        [4, 8, 2, 0],
      ],
      score: 1240,
      moves: 41,
    );
    final c = await openGame(t, s, level);
    await c.hint();
    await frames(t, 650);
    await shoot(t, '04_hint');
  });

  testWidgets('05 themes', (t) async {
    final s = await seeded();
    await t.pumpWidget(MergePathApp(services: s, initialRoute: Routes.themes));
    await frames(t, 1500);
    await shoot(t, '05_themes');
  });

  for (final (name, route) in [
    ('08_home', Routes.home),
    ('09_shop', Routes.shop),
    ('10_rescue', Routes.rescue),
  ]) {
    testWidgets(name, (t) async {
      final s = await seeded();
      await t.pumpWidget(MergePathApp(services: s, initialRoute: route));
      await frames(t, 2500);
      await shoot(t, name);
    });
  }

  testWidgets('06 dark theme', (t) async {
    final s = await seeded(theme: 'dark_casual');
    final level = LevelCatalog.level(Difficulty.hard, 5);
    await session(
      s,
      level,
      [
        [4, 2, 8, 0, 2],
        [16, 32, 64, 4, 0],
        [8, 16, 64, 128, 2],
        [2, 4, 8, 32, 8],
        [0, 2, 0, 4, 16],
      ],
      score: 2980,
      moves: 77,
    );
    final c = await openGame(t, s, level);
    await c.move(const Move(Position(1, 2), Position(2, 2)));
    await frames(t, 170);
    await shoot(t, '06_dark');
  });

  testWidgets('07 level complete', (t) async {
    final s = await seeded();
    final level = LevelCatalog.level(Difficulty.medium, 3);
    await session(
      s,
      level,
      [
        [2, 8, 4, 2],
        [4, 64, 64, 8],
        [16, 32, 8, 4],
        [2, 4, 16, 2],
      ],
      score: 2310,
      moves: 63,
    );
    final c = await openGame(t, s, level);
    await c.move(const Move(Position(1, 1), Position(1, 2)));
    await frames(t, 1400);
    await shoot(t, '07_win');
  });
}
