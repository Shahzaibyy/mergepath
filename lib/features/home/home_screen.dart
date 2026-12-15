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
                        StatChip(
                          label: 'Best',
                          value: formatNumber(progress.bestScoreOverall),
                          icon: Icons.star_rounded,
                        ),
                        if (progress.dayStreak > 1) ...[
                          const SizedBox(width: 8),
                          StatChip(
                            label: 'Streak',
                            value: '🔥${progress.dayStreak}',
                          ),
                        ],
                        const Spacer(),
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
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        MiniTile(value: 4, size: 60, angle: -0.08),
                        SizedBox(width: 10),
                        MiniTile(value: 8, size: 64),
                        SizedBox(width: 10),
                        MiniTile(value: 16, size: 60, angle: 0.08),
                      ],
                    ),
                    const Spacer(flex: 2),
                    PillTabs<Difficulty>(
                      values: Difficulty.values,
                      selected: d,
                      labelOf: (d) => d.label,
                      colorOf: (d) => t.accentFor(d.index),
                      onChanged: context.read<ProgressCubit>().selectDifficulty,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${d.boardSize}x${d.boardSize} board • '
                      '${progress.starsIn(d)}/${LevelCatalog.levelsPerDifficulty * 3} stars',
                      style: TextStyle(
                        color: t.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 20),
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
                    const Spacer(),
                    Text(
                      '🪙 ${tokensLabel(progress.tokens)}',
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
