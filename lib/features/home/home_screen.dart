import 'dart:math' as math;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/ads/banner_slot.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';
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
        final streak = progress.state.dayStreak;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              streak > 1
                  ? '🔥 $streak-day streak! +${tokensLabel(bonus)}'
                  : 'Daily bonus: +${tokensLabel(bonus)}. Come back tomorrow!',
            ),
          ),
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
                                StatChip(
                                  label: 'Best',
                                  value: formatNumber(
                                    progress.bestScoreOverall,
                                  ),
                                  icon: Icons.star_rounded,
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
                      '🪙 ${tokensLabel(progress.tokens)}'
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
