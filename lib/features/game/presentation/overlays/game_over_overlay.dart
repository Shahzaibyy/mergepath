import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/app_services.dart';
import '../../../../app/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../application/game_cubit.dart';
import '../../domain/domain.dart';
import '../game_screen.dart';
import 'pause_overlay.dart';

/// 09 - No Moves Left: score vs best, Undo & Continue (free use, token or
/// a rewarded ad), Try Again, Back to Home.
class GameOverOverlay extends StatelessWidget {
  const GameOverOverlay({super.key, required this.state});
  final GameViewState state;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    final cubit = context.read<GameCubit>();
    final result = state.result!;
    final isRecord = result.rank == 1;
    final reason = state.game.lossReason ?? LossReason.noMoves;
    final canUndo =
        state.game.canUndo &&
        reason != LossReason.timeUp &&
        !(state.canContinue && reason == LossReason.outOfMoves);
    return OverlayScrim(
      child: ModalCard(
        title: switch (reason) {
          LossReason.timeUp => "Time's Up!",
          LossReason.outOfMoves => 'Out of Moves!',
          LossReason.noMoves => 'No Moves Left!',
        },
        icon: switch (reason) {
          LossReason.timeUp => Icons.timer_off_rounded,
          LossReason.outOfMoves => Icons.hourglass_empty_rounded,
          LossReason.noMoves => Icons.block_rounded,
        },
        color: t.danger,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: t.slotColor.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _Score(label: 'Score', value: state.game.score),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        // Streak levels aren't on the leaderboard: show how
                        // far this run got instead of a best score.
                        child: state.game.level.mode.isStreak
                            ? _Score(
                                label:
                                    state.game.level.mode == GameMode.bigBlock
                                    ? 'Blocks left'
                                    : 'Biggest tile',
                                text: state.game.level.mode == GameMode.bigBlock
                                    ? '${state.game.board.tiles.length}'
                                    : formatTileValue(
                                        state.game.board.maxValue,
                                      ),
                              )
                            : _Score(label: 'Best', value: result.best),
                      ),
                    ],
                  ),
                  if (isRecord) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: t.warning,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text(
                        'NEW RECORD!',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (result.streakLost > 0) ...[
              const SizedBox(height: 12),
              StreakPips(
                count: result.streakLost,
                total: StreakLevels.winsNeeded,
                size: 18,
              ),
              const SizedBox(height: 4),
              Text(
                state.canContinue || canUndo
                    ? 'Your ${result.streakLost}-win streak is at risk. '
                          'Keep playing to save it!'
                    : 'Your ${result.streakLost}-win streak ended.',
                textAlign: TextAlign.center,
                style: TextStyle(color: t.warning, fontWeight: FontWeight.w800),
              ),
            ],
            const SizedBox(height: 16),
            if (state.canContinue) ...[
              ChunkyButton(
                label: reason == LossReason.timeUp
                    ? '+${GameCubit.continueSeconds}s & Continue'
                    : '+${GameCubit.continueMoves} Moves',
                icon: reason == LossReason.timeUp
                    ? Icons.more_time_rounded
                    : Icons.add_circle_rounded,
                color: t.success,
                badge: state.continueQuote.badge,
                onPressed: () async {
                  final r = await cubit.continueAfterLoss();
                  if (context.mounted) {
                    showAssistOutcome(context, r, what: 'continue');
                  }
                },
              ),
              const SizedBox(height: 10),
            ],
            if (canUndo) ...[
              ChunkyButton(
                label: 'Undo & Continue',
                icon: Icons.undo_rounded,
                color: t.success,
                badge: state.undoQuote.badge,
                onPressed: () async {
                  final r = await cubit.undo();
                  if (context.mounted) {
                    showAssistOutcome(context, r, what: 'undo');
                  }
                },
              ),
              const SizedBox(height: 10),
            ],
            ChunkyButton(
              label: 'Try Again',
              icon: Icons.refresh_rounded,
              color: t.warning,
              onPressed: () async {
                await context.read<AppServices>().ads.maybeShowInterstitial();
                await cubit.restart();
              },
            ),
            const SizedBox(height: 6),
            TextButton.icon(
              icon: Icon(Icons.home_rounded, color: t.textSecondary),
              label: Text(
                'Back to Home',
                style: TextStyle(
                  color: t.textSecondary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              onPressed: () =>
                  Navigator.of(context)
                      .popUntil(ModalRoute.withName(Routes.home)),
            ),
          ],
        ),
      ),
    );
  }
}

class _Score extends StatelessWidget {
  const _Score({required this.label, this.value = 0, this.text});
  final String label;
  final int value;
  final String? text;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Text(
            label.toUpperCase(),
            style: TextStyle(
              fontSize: 11,
              color: t.textSecondary,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            text ?? formatNumber(value),
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: t.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
