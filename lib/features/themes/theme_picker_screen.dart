import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_services.dart';
import '../../core/ads/ad_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/game_theme_config.dart';
import '../../core/theme/theme_registry.dart';
import '../../core/widgets/widgets.dart';
import '../levels/progress_cubit.dart';
import '../settings/application/settings_cubit.dart';

/// Theme picker (not in the mockups): previews each skin with live tiles.
/// Skins unlock with stars, or right away by watching a rewarded ad.
class ThemePickerScreen extends StatelessWidget {
  const ThemePickerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // An unknown saved id (a removed theme) shows as the fallback skin.
    final selected = ThemeRegistry.byId(
      context.watch<SettingsCubit>().state.themeId,
    ).id;
    final progress = context.watch<ProgressCubit>().state;
    final stars = progress.totalStars;
    // A messenger of its own: the unlock snackbar lives and dies with this
    // screen instead of following the player into the game.
    return ScaffoldMessenger(
      child: Scaffold(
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
                            adUnlocked: progress.unlockedThemes,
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
      ),
    );
  }
}

class _ThemeCard extends StatelessWidget {
  Future<void> _offerAdUnlock(BuildContext context) async {
    final need = theme.unlockStars - stars;
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Earn $need more ★ to unlock ${theme.name}, or watch an ad.',
        ),
        // An action makes SnackBar persist by default; this one must time
        // out like any other message.
        persist: false,
        duration: const Duration(seconds: 4),
        behavior: SnackBarBehavior.floating,
        action: SnackBarAction(
          label: 'WATCH AD',
          onPressed: () async {
            final ads = context.read<AppServices>().ads;
            final progress = context.read<ProgressCubit>();
            final settings = context.read<SettingsCubit>();
            final r = await ads.showRewarded();
            if (r == RewardOutcome.earned) {
              await progress.unlockThemeWithAd(theme.id);
              await settings.selectTheme(theme.id);
            } else {
              messenger.showSnackBar(
                SnackBar(
                  content: Text(
                    r == RewardOutcome.skipped
                        ? 'Watch the whole ad to unlock the theme.'
                        : 'No ad available right now. Try again later.',
                  ),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            }
          },
        ),
      ),
    );
  }

  Future<void> _offerPurchase(BuildContext context) async {
    final progress = context.read<ProgressCubit>();
    final settings = context.read<SettingsCubit>();
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    final coins = progress.state.coins;
    if (coins < theme.coinPrice) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'You need ${formatNumber(theme.coinPrice - coins)} more coins for '
            '${theme.name}. Win levels, finish missions and rescues to earn '
            'them!',
          ),
          persist: false,
          duration: const Duration(seconds: 4),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final ok = await showGameModal<bool>(
      context,
      ModalCard(
        title: 'Unlock Skin',
        color: const Color(0xFFE0A93B),
        icon: Icons.workspace_premium_rounded,
        child: Builder(
          builder: (context) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final v in const [4, 32, 256])
                    Padding(
                      padding: const EdgeInsets.all(4),
                      child: MiniTile(value: v, size: 56, theme: theme),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                theme.name,
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                ),
              ),
              const SizedBox(height: 16),
              ChunkyButton(
                label: 'Buy ${formatNumber(theme.coinPrice)}',
                icon: Icons.shopping_bag_rounded,
                color: const Color(0xFF3CCB6E),
                onPressed: () => Navigator.of(context).pop(true),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Not now'),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true) return;
    if (await progress.buyTheme(theme.id, theme.coinPrice)) {
      await settings.selectTheme(theme.id);
    }
  }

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
          } else if (theme.isPremium) {
            _offerPurchase(context);
          } else {
            _offerAdUnlock(context);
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
                    else if (!unlocked && theme.isPremium)
                      Row(
                        children: [
                          const CoinIcon(size: 18),
                          const SizedBox(width: 4),
                          Text(
                            formatNumber(theme.coinPrice),
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              color: theme.warning,
                            ),
                          ),
                        ],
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
                              '$stars/${theme.unlockStars} ★ or ▶ AD',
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
