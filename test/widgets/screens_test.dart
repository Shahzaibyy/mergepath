import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:merge_path/app/app.dart';
import 'package:merge_path/app/app_services.dart';
import 'package:merge_path/app/routes.dart';
import 'package:merge_path/core/widgets/widgets.dart';
import 'package:merge_path/features/economy/economy.dart';
import 'package:merge_path/features/levels/progress_repository.dart';
import 'package:merge_path/features/settings/data/settings_repository.dart';

/// Lets the daily-bonus snackbar time out so it can't hide buttons.
Future<void> _dismissSnackBars(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

/// Already checked in today, so the daily reward popup stays away unless a
/// test wants it.
Future<AppServices> _services({
  bool seenTutorial = true,
  bool checkedIn = true,
}) async {
  final s = AppServices.test();
  await s.settings.save(AppSettings(seenTutorial: seenTutorial));
  if (checkedIn) {
    await s.progress.save(
      PlayerProgress(lastPlayedDay: dayKey(DateTime.now())),
    );
  }
  return s;
}

/// Pixel 7-ish portrait phone. Reduced motion stops the idle loops (bobbing
/// logo tiles, breathing map node) so pumpAndSettle can settle.
void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

void main() {
  testWidgets('home shows logo, difficulty dropdown and play', (tester) async {
    _phone(tester);
    final services = await _services();
    await tester.pumpWidget(
      MergePathApp(services: services, initialRoute: Routes.home),
    );
    await tester.pumpAndSettle();
    await _dismissSnackBars(tester);
    expect(find.text('KING'), findsOneWidget);
    expect(find.text('PLAY'), findsOneWidget);
    // Collapsed: only the current difficulty (Medium by default).
    expect(find.text('MEDIUM'), findsOneWidget);
    expect(find.text('HARD'), findsNothing);
    expect(find.textContaining('Next: Level 1'), findsOneWidget);

    // Open the dropdown and pick Hard: it persists and the map opens on it.
    await tester.tap(find.bySemanticsLabel('Difficulty: Medium'));
    await tester.pumpAndSettle();
    expect(find.text('EASY'), findsOneWidget);
    expect(find.text('HARD'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Hard'));
    await tester.pumpAndSettle();
    expect(find.text('MEDIUM'), findsNothing);
    expect(services.progress.load().lastDifficulty.name, 'hard');

    await tester.tap(find.text('PLAY'));
    await tester.pumpAndSettle();
    expect(find.text('LEVEL MAP'), findsOneWidget);
  });

  testWidgets('first launch shows How to Play', (tester) async {
    _phone(tester);
    await tester.pumpWidget(
      MergePathApp(
        services: await _services(seenTutorial: false),
        initialRoute: Routes.home,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('HOW TO PLAY'), findsOneWidget);
    await tester.ensureVisible(find.text('GOT IT!'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('GOT IT!'));
    await tester.pumpAndSettle();
    expect(find.text('HOW TO PLAY'), findsNothing);
  });

  testWidgets('settings toggles persist locally', (tester) async {
    _phone(tester);
    final services = await _services();
    await tester.pumpWidget(
      MergePathApp(services: services, initialRoute: Routes.settings),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sound Effects'), findsOneWidget);
    await tester.tap(find.text('Vibration / Haptics'));
    await tester.pumpAndSettle();
    expect(services.settings.load().haptics, isFalse);
    expect(services.haptics.enabled, isFalse);
  });

  testWidgets('level map locks levels after the current one', (tester) async {
    _phone(tester);
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MergePathApp(services: await _services(), initialRoute: Routes.levels),
    );
    await tester.pumpAndSettle();
    expect(find.text('LEVEL MAP'), findsOneWidget);
    expect(find.bySemanticsLabel('Level 1'), findsOneWidget);
    expect(find.bySemanticsLabel('Level 2, locked'), findsOneWidget);
    expect(find.textContaining('PLAY • '), findsOneWidget);
    expect(find.text('WORLD 2 • STONE KEEP'), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        RegExp(r'Streak level: Time Attack, locked, 0 of 5'),
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('a full win streak unlocks the streak level on the map', (
    tester,
  ) async {
    _phone(tester);
    final handle = tester.ensureSemantics();
    final services = await _services();
    await services.progress.save(
      const PlayerProgress(winStreak: 5, stars: {'medium-1': 3}),
    );
    await tester.pumpWidget(
      MergePathApp(services: services, initialRoute: Routes.levels),
    );
    await tester.pumpAndSettle();
    expect(find.text('STREAK LEVEL UNLOCKED'), findsOneWidget);
    await tester.tap(
      find.bySemanticsLabel(RegExp('Streak level: Time Attack, unlocked')),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('TIME ATTACK • 512'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Time left 3:00')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('leaderboard empty state', (tester) async {
    _phone(tester);
    await tester.pumpWidget(
      MergePathApp(
        services: await _services(),
        initialRoute: Routes.leaderboard,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('No Medium runs yet'), findsOneWidget);
  });

  testWidgets('theme picker switches the skin', (tester) async {
    _phone(tester);
    final services = await _services();
    await tester.pumpWidget(
      MergePathApp(services: services, initialRoute: Routes.themes),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark Casual'));
    await tester.pumpAndSettle();
    expect(services.settings.load().themeId, 'dark_casual');
  });

  // Bug: the locked-theme snackbar (it has a WATCH AD action, which makes a
  // SnackBar persist by default) stayed up across screens and covered the
  // game's UNDO / HINT buttons.
  testWidgets('locked theme snackbar times out on its own', (tester) async {
    _phone(tester);
    await tester.pumpWidget(
      MergePathApp(services: await _services(), initialRoute: Routes.themes),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Frosted Crystal'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('WATCH AD'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pumpAndSettle();
    expect(find.text('WATCH AD'), findsNothing);
  });

  testWidgets('locked theme snackbar does not follow the player into a game', (
    tester,
  ) async {
    _phone(tester);
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MergePathApp(services: await _services(), initialRoute: Routes.home),
    );
    await tester.pumpAndSettle();
    await _dismissSnackBars(tester);
    await tester.tap(find.byTooltip('Themes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Frosted Crystal'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('WATCH AD'), findsOneWidget);

    // Back to Home, on to the map and into level 1 straight away.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('WATCH AD'), findsNothing);
    await tester.tap(find.text('PLAY'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Level 1'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('UNDO'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    handle.dispose();
  });

  testWidgets('any leftover snackbar clears when the screen changes', (
    tester,
  ) async {
    _phone(tester);
    await tester.pumpWidget(
      MergePathApp(services: await _services(), initialRoute: Routes.home),
    );
    await tester.pumpAndSettle();
    ScaffoldMessenger.of(tester.element(find.text('PLAY')))
        .showSnackBar(const SnackBar(content: Text('hello')));
    await tester.pump();
    expect(find.byType(SnackBar), findsOneWidget);
    await tester.tap(find.text('PLAY'));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('first visit of the day shows the daily reward calendar', (
    tester,
  ) async {
    _phone(tester);
    final services = await _services(checkedIn: false);
    await tester.pumpWidget(
      MergePathApp(services: services, initialRoute: Routes.home),
    );
    await tester.pumpAndSettle();
    expect(find.text('DAILY REWARD'), findsOneWidget);
    expect(find.text('+${Economy.dailyCalendar.first}'), findsOneWidget);
    await tester.tap(find.text('COLLECT'));
    await tester.pumpAndSettle();
    expect(find.text('DAILY REWARD'), findsNothing);
    expect(services.progress.load().coins, Economy.dailyCalendar.first);
    // Home links to the rescue story, the shop and the missions.
    expect(find.text('RESCUE'), findsOneWidget);
    expect(find.text('SHOP'), findsOneWidget);
    expect(find.text('MISSIONS'), findsOneWidget);
  });

  testWidgets('rescue screen saves a character for coins', (tester) async {
    _phone(tester);
    final services = await _services();
    await services.progress.save(
      PlayerProgress(lastPlayedDay: dayKey(DateTime.now()), coins: 100),
    );
    await tester.pumpWidget(
      MergePathApp(services: services, initialRoute: Routes.home),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Rescue'));
    await tester.pumpAndSettle();
    expect(find.text('RESCUE ADVENTURE'), findsOneWidget);
    expect(find.text('Kitten'), findsOneWidget);
    final rescue = find.widgetWithText(ChunkyButton, '60');
    await tester.ensureVisible(rescue);
    await tester.pumpAndSettle();
    await tester.tap(rescue);
    await tester.pumpAndSettle();
    expect(find.text('RESCUED!'), findsOneWidget);
    await tester.tap(find.text('YAY!'));
    await tester.pumpAndSettle();
    final p = services.progress.load();
    expect(p.rescued, contains('kitten'));
    expect(p.coins, 40);
  });

  testWidgets('shop sells hammers for coins', (tester) async {
    _phone(tester);
    final services = await _services();
    await services.progress.save(
      PlayerProgress(lastPlayedDay: dayKey(DateTime.now()), coins: 200),
    );
    await tester.pumpWidget(
      MergePathApp(services: services, initialRoute: Routes.shop),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('${Economy.hammerCost}'));
    await tester.pumpAndSettle();
    final p = services.progress.load();
    expect(p.hammers, 1);
    expect(p.coins, 200 - Economy.hammerCost);
    await tester.scrollUntilVisible(find.text('Ember Dragon'), 300);
    expect(find.text('Ember Dragon'), findsOneWidget);
  });

  testWidgets('settings no longer sells a paid upgrade', (tester) async {
    _phone(tester);
    final services = await _services();
    await tester.pumpWidget(
      MergePathApp(services: services, initialRoute: Routes.settings),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Go Pro'), findsNothing);
    expect(find.textContaining('Remove Ads'), findsNothing);
    expect(find.text('How to Play'), findsOneWidget);
  });

  testWidgets('gameplay screen loads the Flame board, pauses and resumes', (
    tester,
  ) async {
    _phone(tester);
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MergePathApp(services: await _services(), initialRoute: Routes.home),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('PLAY'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Level 1'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    // First Medium level: a short, skippable guide to the mode.
    expect(find.text('MEDIUM • 4×4'), findsOneWidget);
    await tester.tap(find.text('Skip'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('MEDIUM • 4×4'), findsNothing);
    expect(find.text('LEVEL 1 • GOAL 32'), findsOneWidget);
    expect(find.textContaining('MOVES USED  0 /'), findsOneWidget);
    expect(find.text('UNDO'), findsOneWidget);
    expect(find.text('HINT'), findsOneWidget);
    expect(find.text('QUICK MERGE'), findsOneWidget);
    expect(find.text('HAMMER'), findsOneWidget);
    expect(find.text('BLAST 0/12'), findsOneWidget);
    expect(find.text('x3'), findsNWidgets(2)); // free uses replace "(AD)"
    expect(find.text('x2'), findsOneWidget); // Quick Merge uses (Medium)
    // First time: the Quick Merge coach mark explains it.
    expect(find.textContaining('New: Quick Merge'), findsOneWidget);
    handle.dispose();
    // Only one Undo on screen: the top bar has no look-alike restart icon.
    expect(find.byTooltip('Restart'), findsNothing);
    expect(find.byIcon(Icons.undo_rounded), findsOneWidget);

    await tester.tap(find.byTooltip('Pause'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('PAUSED'), findsOneWidget);
    await tester.tap(find.text('RESUME'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('PAUSED'), findsNothing);
  });
}
