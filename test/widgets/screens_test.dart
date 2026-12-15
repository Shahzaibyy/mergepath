import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:merge_path/app/app.dart';
import 'package:merge_path/app/app_services.dart';
import 'package:merge_path/app/routes.dart';
import 'package:merge_path/features/settings/data/settings_repository.dart';

Future<AppServices> _services({bool seenTutorial = true}) async {
  final s = AppServices.test();
  await s.settings.save(AppSettings(seenTutorial: seenTutorial));
  return s;
}

/// Pixel 7-ish portrait phone.
void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('home shows logo, difficulty pills and play', (tester) async {
    _phone(tester);
    await tester.pumpWidget(
      MergePathApp(services: await _services(), initialRoute: Routes.home),
    );
    await tester.pumpAndSettle();
    expect(find.text('MERGE'), findsOneWidget);
    expect(find.text('EASY'), findsOneWidget);
    expect(find.text('MEDIUM'), findsOneWidget);
    expect(find.text('HARD'), findsOneWidget);
    expect(find.text('PLAY'), findsOneWidget);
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

  testWidgets('level select locks levels after the current one', (
    tester,
  ) async {
    _phone(tester);
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MergePathApp(services: await _services(), initialRoute: Routes.levels),
    );
    await tester.pumpAndSettle();
    expect(find.text('SELECT LEVEL'), findsOneWidget);
    expect(find.bySemanticsLabel('Level 1'), findsOneWidget);
    expect(find.bySemanticsLabel('Level 2, locked'), findsOneWidget);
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

  testWidgets('Go Pro purchase works offline via the stub store', (
    tester,
  ) async {
    _phone(tester);
    final services = await _services();
    await tester.pumpWidget(
      MergePathApp(services: services, initialRoute: Routes.settings),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove Ads / Go Pro'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(r'BUY'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(services.entitlements.load(), contains('merge_path_pro'));
    expect(find.text('YOU ARE PRO'), findsOneWidget);
  });

  testWidgets('gameplay screen loads the Flame board, pauses and resumes', (
    tester,
  ) async {
    _phone(tester);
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
    expect(find.text('LEVEL 1 • GOAL 32'), findsOneWidget);
    expect(find.text('UNDO'), findsOneWidget);
    expect(find.text('HINT'), findsOneWidget);
    expect(find.text('x3'), findsNWidgets(2)); // free uses replace "(AD)"

    await tester.tap(find.byTooltip('Pause'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('PAUSED'), findsOneWidget);
    await tester.tap(find.text('RESUME'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('PAUSED'), findsNothing);
  });
}
