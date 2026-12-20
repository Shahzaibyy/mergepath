import 'package:material_ui/material_ui.dart';

import '../features/game/domain/domain.dart';
import '../features/game/presentation/game_screen.dart';
import '../features/home/home_screen.dart';
import '../features/home/splash_screen.dart';
import '../features/leaderboard/leaderboard_screen.dart';
import '../features/legal/privacy_policy_screen.dart';
import '../features/levels/level_map_screen.dart';
import '../features/rescue/rescue_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/shop/shop_screen.dart';
import '../features/themes/theme_picker_screen.dart';

abstract final class Routes {
  static const splash = '/';
  static const home = '/home';
  static const levels = '/levels';
  static const game = '/game';
  static const leaderboard = '/leaderboard';
  static const settings = '/settings';
  static const themes = '/themes';
  static const privacy = '/privacy';
  static const rescue = '/rescue';
  static const shop = '/shop';

  static Route<dynamic> generate(RouteSettings s) {
    final Widget page = switch (s.name) {
      splash => const SplashScreen(),
      home => const HomeScreen(),
      levels => LevelMapScreen(
        initial: s.arguments is Difficulty ? s.arguments! as Difficulty : null,
      ),
      game => GameScreen(level: s.arguments! as LevelConfig),
      leaderboard => LeaderboardScreen(
        initial: s.arguments is Difficulty ? s.arguments! as Difficulty : null,
      ),
      settings => const SettingsScreen(),
      themes => const ThemePickerScreen(),
      privacy => const PrivacyPolicyScreen(),
      rescue => const RescueScreen(),
      shop => const ShopScreen(),
      _ => const HomeScreen(),
    };
    if (s.name == splash || s.name == home) {
      return PageRouteBuilder(
        settings: s,
        pageBuilder: (_, _, _) => page,
        transitionsBuilder: (_, a, _, c) =>
            FadeTransition(opacity: a, child: c),
      );
    }
    return MaterialPageRoute(settings: s, builder: (_) => page);
  }
}
