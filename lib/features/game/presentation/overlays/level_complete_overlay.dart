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
    return OverlayScrim(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.6, end: 1),
        duration: const Duration(milliseconds: 420),
        curve: Curves.elasticOut,
        builder: (_, s, child) => Transform.scale(scale: s, child: child),
        child: ModalCard(
          title: 'Level Complete!',
          color: t.success,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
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
                    MiniTile(value: level.goal, size: 76),
                    const SizedBox(height: 8),
                    Text(
                      'GOAL REACHED!',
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
                  ],
                ),
              ),
              const SizedBox(height: 16),
              ChunkyButton(
                label: hasNext ? 'Next Level' : 'All Levels',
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
                      arguments: level.difficulty,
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
