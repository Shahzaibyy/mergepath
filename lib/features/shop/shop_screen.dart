import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_services.dart';
import '../../app/routes.dart';
import '../../core/ads/ad_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/game_theme_config.dart';
import '../../core/theme/theme_registry.dart';
import '../../core/widgets/widgets.dart';
import '../economy/economy.dart';
import '../levels/progress_cubit.dart';
import '../levels/progress_repository.dart';
import '../settings/application/settings_cubit.dart';

/// Shop: free coins for an ad, Hammers, and the premium dragon skins.
/// Everything costs coins earned in play; there are no real-money items.
class ShopScreen extends StatelessWidget {
  const ShopScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return ScaffoldMessenger(
      child: Scaffold(
        body: GameBackground(
          child: SafeArea(
            child: BlocBuilder<ProgressCubit, PlayerProgress>(
              builder: (context, p) {
                final cubit = context.read<ProgressCubit>();
                return Column(
                  children: [
                    const ScreenHeader(title: 'Shop'),
                    CoinChip(coins: p.coins),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          const _Section('Free coins'),
                          _ShopCard(
                            image: 'glossy_gift_box',
                            fallback: '🎁',
                            title: 'Watch an ad',
                            subtitle:
                                '+${Economy.adCoins} coins • '
                                '${cubit.adCoinsLeft} left today',
                            button: '▶ AD',
                            color: t.success,
                            onBuy: cubit.adCoinsLeft > 0
                                ? () => _freeCoins(context)
                                : null,
                          ),
                          const _Section('Boosters'),
                          _ShopCard(
                            image: 'glossy_hammer',
                            fallback: '🔨',
                            title: 'Hammer',
                            subtitle: 'Smash any tile. You have ${p.hammers}.',
                            price: Economy.hammerCost,
                            color: t.info,
                            onBuy: p.coins >= Economy.hammerCost
                                ? () => cubit.buyHammers(1, Economy.hammerCost)
                                : null,
                          ),
                          _ShopCard(
                            image: 'glossy_hammer',
                            fallback: '🔨',
                            title: '${Economy.hammerPackSize} Hammers',
                            subtitle: 'Save 30 coins',
                            price: Economy.hammerPackCost,
                            color: t.info,
                            onBuy: p.coins >= Economy.hammerPackCost
                                ? () => cubit.buyHammers(
                                    Economy.hammerPackSize,
                                    Economy.hammerPackCost,
                                  )
                                : null,
                          ),
                          const _Section('Dragon skins'),
                          for (final theme in ThemeRegistry.premium)
                            _SkinCard(
                              theme: theme,
                              owned: p.unlockedThemes.contains(theme.id),
                              coins: p.coins,
                            ),
                          const SizedBox(height: 8),
                          TextButton.icon(
                            onPressed: () =>
                                Navigator.pushNamed(context, Routes.themes),
                            icon: const Icon(Icons.palette_rounded),
                            label: const Text('All themes'),
                          ),
                          Text(
                            'Coins come from winning levels, the tile burst, '
                            'daily rewards, missions and rescue chests.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: t.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _freeCoins(BuildContext context) async {
    final ads = context.read<AppServices>().ads;
    final cubit = context.read<ProgressCubit>();
    final messenger = ScaffoldMessenger.of(context);
    final r = await ads.showRewarded();
    if (r == RewardOutcome.earned) {
      await cubit.grantAdCoins();
      return;
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          r == RewardOutcome.skipped
              ? 'Watch the whole ad to get the coins.'
              : 'No ad available right now. Try again later.',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontWeight: FontWeight.w900,
          color: t.textSecondary,
          letterSpacing: 1,
        ),
      ),
    );
  }
}

class _ShopCard extends StatelessWidget {
  const _ShopCard({
    required this.image,
    required this.fallback,
    required this.title,
    required this.subtitle,
    required this.color,
    this.price,
    this.button,
    this.onBuy,
  });
  final String image;
  final String fallback;
  final String title;
  final String subtitle;
  final Color color;
  final int? price;
  final String? button;
  final VoidCallback? onBuy;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 8)],
      ),
      child: Row(
        children: [
          GameImage(image, size: 64, fallback: fallback),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                    color: t.textPrimary,
                  ),
                ),
                Text(subtitle, style: TextStyle(color: t.textSecondary)),
              ],
            ),
          ),
          SizedBox(
            width: 92,
            child: ChunkyButton(
              label: button ?? formatNumber(price ?? 0),
              leading: price != null ? const CoinIcon(size: 22) : null,
              color: color,
              height: 44,
              onPressed: onBuy,
            ),
          ),
        ],
      ),
    );
  }
}

class _SkinCard extends StatelessWidget {
  const _SkinCard({
    required this.theme,
    required this.owned,
    required this.coins,
  });
  final GameThemeConfig theme;
  final bool owned;
  final int coins;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsCubit>();
    final selected = settings.state.themeId == theme.id;
    final enough = coins >= theme.coinPrice;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [theme.backgroundTop, theme.backgroundBottom],
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              for (final v in const [2, 16, 128, 1024])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: MiniTile(value: v, size: 52, theme: theme),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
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
                  ],
                ),
              ),
              SizedBox(
                width: 112,
                child: owned
                    ? ChunkyButton(
                        label: selected ? 'In use' : 'Use',
                        color: theme.success,
                        height: 44,
                        onPressed: selected
                            ? null
                            : () => settings.selectTheme(theme.id),
                      )
                    : ChunkyButton(
                        label: formatNumber(theme.coinPrice),
                        leading: const CoinIcon(size: 22),
                        color: const Color(0xFFE0A93B),
                        height: 44,
                        onPressed: enough
                            ? () async {
                                final p = context.read<ProgressCubit>();
                                if (await p.buyTheme(
                                  theme.id,
                                  theme.coinPrice,
                                )) {
                                  await settings.selectTheme(theme.id);
                                }
                              }
                            : null,
                      ),
              ),
            ],
          ),
          if (!owned && !enough)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: coins / theme.coinPrice,
                  minHeight: 8,
                  backgroundColor: Colors.white24,
                  color: const Color(0xFFE0A93B),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
