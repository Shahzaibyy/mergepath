import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/app_services.dart';
import '../../../../app/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../application/game_cubit.dart';
import '../../domain/domain.dart';
import 'pause_overlay.dart';

/// 08 - Level Complete: stars, goal tile, score, Next / Replay / Home.
class LevelCompleteOverlay extends StatelessWidget {
  const LevelCompleteOverlay({super.key, required this.state});
  final GameViewState state;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    final level = state.game.level;
    final result = state.result!;
    final hasNext = LevelCatalog.hasNext(level);
    final streak = level.mode.isStreak;
    final scale = level.spawnBase ~/ 2;
    return OverlayScrim(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.6, end: 1),
        duration: const Duration(milliseconds: 420),
        curve: Curves.elasticOut,
        builder: (_, s, child) => Transform.scale(scale: s, child: child),
        child: ModalCard(
          title: streak ? 'Streak Cleared!' : 'Level Complete!',
          color: streak ? t.warning : t.success,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (streak)
                const Icon(
                  Icons.workspace_premium_rounded,
                  size: 64,
                  color: Color(0xFFFFC93C),
                )
              else
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < 3; i++)
                      Padding(
                        padding: EdgeInsets.only(bottom: i == 1 ? 12 : 0),
                        child: Icon(
                          Icons.star_rounded,
                          size: i == 1 ? 56 : 44,
                          color: i < result.stars
                              ? const Color(0xFFFFC93C)
                              : t.slotColor,
                        ),
                      ),
                  ],
                ),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: t.slotColor.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  children: [
                    MiniTile(value: level.goal, size: 76, scale: scale),
                    const SizedBox(height: 8),
                    Text(
                      switch (level.mode) {
                        GameMode.bigBlock => 'ONE BIG BLOCK!',
                        GameMode.timeAttack => 'BEAT THE CLOCK!',
                        GameMode.classic => 'GOAL REACHED!',
                      },
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        color: t.textPrimary,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 8),
                    StatChip(
                      label: 'Score',
                      value: formatNumber(state.game.score),
                    ),
                    if (!streak) ...[
                      const SizedBox(height: 6),
                      Text(
                        '${state.game.moves} moves • par '
                        '${LevelCatalog.parFor(level)}'
                        '${result.stars < 3 ? ' for ★★★' : ''}',
                        style: TextStyle(
                          color: t.textSecondary,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ],
                    if (result.tokensEarned > 0) ...[
                      const SizedBox(height: 8),
                      Text(
                        '+${tokensLabel(result.tokensEarned)}',
                        style: TextStyle(
                          color: t.warning,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                    if (!streak) ...[
                      const SizedBox(height: 12),
                      StreakPips(
                        count: result.winStreak,
                        total: StreakLevels.winsNeeded,
                        size: 20,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        result.winStreak >= StreakLevels.winsNeeded
                            ? 'Streak level unlocked!'
                            : 'Win streak ${result.winStreak}/'
                                  '${StreakLevels.winsNeeded}',
                        style: TextStyle(
                          color: result.winStreak >= StreakLevels.winsNeeded
                              ? t.warning
                              : t.textSecondary,
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              ChunkyButton(
                label: hasNext ? 'Next Level' : 'Level Map',
                icon: Icons.arrow_forward_rounded,
                color: t.success,
                onPressed: () async {
                  final nav = Navigator.of(context);
                  await context.read<AppServices>().ads.maybeShowInterstitial();
                  if (hasNext) {
                    nav.pushReplacementNamed(
                      Routes.game,
                      arguments: LevelCatalog.level(
                        level.difficulty,
                        level.number + 1,
                      ),
                    );
                  } else {
                    nav.pushReplacementNamed(
                      Routes.levels,
                      arguments: streak ? null : level.difficulty,
                    );
                  }
                },
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: ChunkyButton(
                      label: 'Replay',
                      icon: Icons.replay_rounded,
                      color: t.warning,
                      height: 48,
                      onPressed: () async {
                        final cubit = context.read<GameCubit>();
                        await context
                            .read<AppServices>()
                            .ads
                            .maybeShowInterstitial();
                        await cubit.restart();
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ChunkyButton(
                      label: 'Home',
                      icon: Icons.home_rounded,
                      color: t.info,
                      height: 48,
                      onPressed: () =>
                          Navigator.of(context)
                              .popUntil(ModalRoute.withName(Routes.home)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
