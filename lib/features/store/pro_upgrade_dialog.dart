import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';
import 'application/entitlement_cubit.dart';

Future<void> showProUpgrade(BuildContext context) =>
    showGameModal<void>(context, const ProUpgradeDialog());

/// 14 - Remove Ads / Upgrade. The game ships with no ads at all, so this
/// sells "Pro": unlimited Undo / Hint and every theme, one-time purchase.
class ProUpgradeDialog extends StatelessWidget {
  const ProUpgradeDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return BlocBuilder<EntitlementCubit, EntitlementState>(
      builder: (context, s) {
        final cubit = context.read<EntitlementCubit>();
        return ModalCard(
          title: s.isPro ? 'You are Pro' : 'Go Pro',
          icon: Icons.workspace_premium_rounded,
          color: t.warning,
          onClose: () => Navigator.pop(context),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.workspace_premium_rounded, size: 64, color: t.warning),
              const SizedBox(height: 8),
              for (final (icon, text) in const [
                (Icons.all_inclusive_rounded, 'Unlimited Undo & Hint'),
                (Icons.palette_rounded, 'All 5 themes unlocked'),
                (Icons.block_rounded, 'No ads, ever (there are none!)'),
                (Icons.verified_rounded, 'One-time purchase, forever'),
              ])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: t.slotColor.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Icon(icon, color: t.success, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            text,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: t.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 14),
              if (s.isPro)
                ChunkyButton(
                  label: 'Awesome!',
                  color: t.success,
                  onPressed: () => Navigator.pop(context),
                )
              else ...[
                ChunkyButton(
                  label: s.busy ? 'Please wait…' : 'Buy • ${s.price ?? ''}',
                  color: t.success,
                  onPressed: s.busy ? null : cubit.buyPro,
                ),
                TextButton(
                  onPressed: s.busy ? null : cubit.restore,
                  child: Text(
                    'Restore Purchase',
                    style: TextStyle(color: t.textSecondary),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
