import 'package:material_ui/material_ui.dart';

import 'game_theme_config.dart';

/// Builds the Material theme for Flutter screens from the active skin, so
/// menus and modals match the board.
ThemeData buildAppTheme(GameThemeConfig t) {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: t.success,
        brightness: t.isDark ? Brightness.dark : Brightness.light,
      ).copyWith(
        primary: t.success,
        secondary: t.info,
        tertiary: t.warning,
        error: t.danger,
        surface: t.surface,
        onSurface: t.textPrimary,
      );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: t.fontFamily,
    scaffoldBackgroundColor: t.backgroundTop,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: t.textPrimary,
      displayColor: t.textPrimary,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? t.success
            : t.textSecondary.withValues(alpha: 0.35),
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: t.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
  );
}

/// Gives widgets access to the active skin without passing it around.
class GameThemeScope extends InheritedWidget {
  const GameThemeScope({super.key, required this.theme, required super.child});

  final GameThemeConfig theme;

  static GameThemeConfig of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GameThemeScope>()!.theme;

  @override
  bool updateShouldNotify(GameThemeScope oldWidget) => oldWidget.theme != theme;
}
