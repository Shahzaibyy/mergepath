import 'dart:math' as math;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/ads/banner_slot.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';
import '../economy/daily_dialogs.dart';
import '../game/domain/domain.dart';
import '../levels/progress_cubit.dart';
import '../levels/progress_repository.dart';
import '../settings/application/settings_cubit.dart';
import '../settings/how_to_play_dialog.dart';
import 'difficulty_dropdown.dart';

/// 02 - Home: best score chip, leaderboard / theme / settings buttons,
/// logo with tiles, difficulty pills and a big PLAY button.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final settings = context.read<SettingsCubit>();
      final progress = context.read<ProgressCubit>();
      if (!settings.state.seenTutorial && mounted) {
        await showHowToPlay(context);
        await settings.markTutorialSeen();
      }
      final bonus = await progress.checkInToday();
      if (bonus > 0 && mounted) {
        await showDailyReward(
          context,
          dayStreak: progress.state.dayStreak,
          coins: bonus,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return Scaffold(
      body: GameBackground(
        child: SafeArea(
          child: BlocBuilder<ProgressCubit, PlayerProgress>(
            builder: (context, progress) {
              final d = progress.lastDifficulty;
              return Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Row(
                      children: [
                        // Chips shrink to fit on narrow phones; the
                        // buttons keep their full tap size.
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Row(
                              children: [
                                CoinChip(
                                  coins: progress.coins,
                                  onTap: () =>
                                      Navigator.pushNamed(context, Routes.shop),
                                ),
                                const SizedBox(width: 8),
                                StatChip(
                                  label: 'Wins',
                                  value:
                                      '🔥${progress.winStreak}/'
                                      '${StreakLevels.winsNeeded}',
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        RoundIconButton(
                          icon: Icons.emoji_events_rounded,
                          color: t.warning,
                          tooltip: 'Leaderboard',
                          onPressed: () => Navigator.pushNamed(
                            context,
                            Routes.leaderboard,
                            arguments: d,
                          ),
                        ),
                        const SizedBox(width: 8),
                        RoundIconButton(
                          icon: Icons.palette_rounded,
                          color: t.danger,
                          tooltip: 'Themes',
                          onPressed: () =>
                              Navigator.pushNamed(context, Routes.themes),
                        ),
                        const SizedBox(width: 8),
                        RoundIconButton(
                          icon: Icons.settings_rounded,
                          color: t.info,
                          tooltip: 'Settings',
                          onPressed: () =>
                              Navigator.pushNamed(context, Routes.settings),
                        ),
                      ],
                    ),
                    const Spacer(flex: 2),
                    const GameLogo(),
                    const SizedBox(height: 20),
                    const _FloatingTiles(),
                    const Spacer(flex: 2),
                    DifficultyDropdown(
                      selected: d,
                      progress: progress,
                      onChanged: context.read<ProgressCubit>().selectDifficulty,
                    ),
                    const SizedBox(height: 16),
                    ChunkyButton(
                      label: 'Play',
                      icon: Icons.play_arrow_rounded,
                      color: t.success,
                      height: 68,
                      onPressed: () => Navigator.pushNamed(
                        context,
                        Routes.levels,
                        arguments: d,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _HomeTile(
                            label: 'Rescue',
                            emoji: '🏡',
                            image: 'glossy_treasure_chest',
                            color: t.info,
                            dot: progress.rescueReady,
                            onTap: () =>
                                Navigator.pushNamed(context, Routes.rescue),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _HomeTile(
                            label: 'Shop',
                            image: 'glossy_shop_cart',
                            emoji: '🛒',
                            color: t.danger,
                            onTap: () =>
                                Navigator.pushNamed(context, Routes.shop),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _HomeTile(
                            label: 'Missions',
                            emoji: '🎯',
                            color: t.warning,
                            dot:
                                context
                                    .read<ProgressCubit>()
                                    .missionsToday
                                    .claimable >
                                0,
                            onTap: () => showMissions(context),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      progress.streakUnlocked
                          ? '🔥 Streak level unlocked! Open the map to play it.'
                          : 'Next: Level ${progress.currentLevel(d).number} • '
                                'Goal ${formatTileValue(progress.currentLevel(d).goal)}',
                      style: TextStyle(
                        color: progress.streakUnlocked
                            ? t.warning
                            : t.textSecondary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      'Best ${formatNumber(progress.bestScoreOverall)}'
                      '${progress.dayStreak > 1 ? '  •  Daily 🔥${progress.dayStreak}' : ''}',
                      style: TextStyle(
                        color: t.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const BannerSlot(),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Square shortcut under Play, with a red dot when something is waiting.
class _HomeTile extends StatelessWidget {
  const _HomeTile({
    required this.label,
    required this.emoji,
    required this.color,
    required this.onTap,
    this.image,
    this.dot = false,
  });
  final String label;
  final String emoji;
  final String? image;
  final Color color;
  final bool dot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              height: 76,
              width: double.infinity,
              decoration: BoxDecoration(
                color: t.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: color.withValues(alpha: 0.5),
                  width: 2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: 0.25),
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (image != null)
                    GameImage(image!, size: 36, fallback: emoji)
                  else
                    Text(emoji, style: const TextStyle(fontSize: 28)),
                  const SizedBox(height: 2),
                  Text(
                    label.toUpperCase(),
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 12,
                      color: t.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
            if (dot)
              Positioned(
                right: -4,
                top: -4,
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: t.danger,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The three logo tiles bob on offset sine waves, `y = A·sin(ωt + φ)` with
/// a different phase each, so they never move in lockstep. Off when the
/// system asks for reduced motion.
class _FloatingTiles extends StatefulWidget {
  const _FloatingTiles();

  @override
  State<_FloatingTiles> createState() => _FloatingTilesState();
}

class _FloatingTilesState extends State<_FloatingTiles>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        double bob(double phase) =>
            5 * math.sin(_c.value * 2 * math.pi + phase);
        Widget tile(int v, double size, double angle, double phase) =>
            Transform.translate(
              offset: Offset(0, bob(phase)),
              child: MiniTile(value: v, size: size, angle: angle),
            );
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            tile(4, 60, -0.08, 0),
            const SizedBox(width: 10),
            tile(8, 64, 0, 2.1),
            const SizedBox(width: 10),
            tile(16, 60, 0.08, 4.2),
          ],
        );
      },
    );
  }
}
