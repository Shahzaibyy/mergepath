import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/app_services.dart';
import '../../../../app/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../application/game_cubit.dart';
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
    return OverlayScrim(
      child: ModalCard(
        title: 'No Moves Left!',
        icon: Icons.block_rounded,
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
                        child: _Score(label: 'Best', value: result.best),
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
            const SizedBox(height: 16),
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
  const _Score({required this.label, required this.value});
  final String label;
  final int value;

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
            formatNumber(value),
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
