import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/game_theme_config.dart';
import '../../core/theme/theme_registry.dart';
import '../../core/widgets/widgets.dart';
import '../levels/progress_cubit.dart';
import '../settings/application/settings_cubit.dart';
import '../store/application/entitlement_cubit.dart';
import '../store/pro_upgrade_dialog.dart';

/// Theme picker (not in the mockups): previews each skin with live tiles.
/// Skins unlock with stars or Pro.
class ThemePickerScreen extends StatelessWidget {
  const ThemePickerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final selected = context.watch<SettingsCubit>().state.themeId;
    final stars = context.watch<ProgressCubit>().state.totalStars;
    final isPro = context.watch<EntitlementCubit>().state.isPro;
    return Scaffold(
      body: GameBackground(
        child: SafeArea(
          child: Column(
            children: [
              const ScreenHeader(title: 'Themes'),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    for (final theme in ThemeRegistry.all)
                      _ThemeCard(
                        theme: theme,
                        selected: theme.id == selected,
                        unlocked: ThemeRegistry.isUnlocked(
                          theme,
                          totalStars: stars,
                          isPro: isPro,
                        ),
                        stars: stars,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({
    required this.theme,
    required this.selected,
    required this.unlocked,
    required this.stars,
  });

  final GameThemeConfig theme;
  final bool selected;
  final bool unlocked;
  final int stars;

  @override
  Widget build(BuildContext context) {
    final active = GameThemeScope.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: GestureDetector(
        onTap: () {
          if (unlocked) {
            context.read<SettingsCubit>().selectTheme(theme.id);
          } else {
            showProUpgrade(context);
          }
        },
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [theme.backgroundTop, theme.backgroundBottom],
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: selected ? active.success : Colors.transparent,
              width: 3,
            ),
            boxShadow: const [
              BoxShadow(color: Color(0x1A000000), blurRadius: 10),
            ],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: theme.boardColor,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        MiniTile(value: 2, size: 34, theme: theme),
                        const SizedBox(width: 4),
                        MiniTile(value: 8, size: 34, theme: theme),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        MiniTile(value: 32, size: 34, theme: theme),
                        const SizedBox(width: 4),
                        MiniTile(value: 64, size: 34, theme: theme),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      theme.name,
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 17,
                        color: theme.textPrimary,
                      ),
                    ),
                    Text(
                      theme.tagline,
                      style: TextStyle(color: theme.textSecondary),
                    ),
                    const SizedBox(height: 6),
                    if (selected)
                      Text(
                        'SELECTED',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          color: theme.success,
                        ),
                      )
                    else if (!unlocked)
                      Row(
                        children: [
                          Icon(
                            Icons.lock_rounded,
                            size: 16,
                            color: theme.textSecondary,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              '$stars/${theme.unlockStars} ★ or Pro',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: theme.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
