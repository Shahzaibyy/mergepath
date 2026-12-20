import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';

Future<void> showHowToPlay(BuildContext context) =>
    showGameModal<void>(context, const HowToPlayDialog());

/// 13 - How to Play: three illustrated steps and GOT IT!
class HowToPlayDialog extends StatelessWidget {
  const HowToPlayDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return ModalCard(
      title: 'How to Play',
      color: t.info,
      onClose: () => Navigator.pop(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const _Step(
            index: 1,
            title: 'Drag to Merge',
            body: 'Drag a tile onto a matching neighbour: 4 + 4 = 8! Sliding into an empty cell adds a new tile.',
            demo: [4, 4],
          ),
          const _Step(
            index: 2,
            title: 'Reach the Goal',
            body:
                'Each level has a goal tile. Wins pay coins: spend them to '
                'rescue animals and villagers in the Rescue Adventure!',
            demo: [32, 64],
          ),
          const _Step(
            index: 3,
            title: 'Stuck? Get Help',
            body:
                'Merges charge the Blast: when full, tap it to burst the '
                'board. Hammer smashes a tile. Undo and Hint: 3 free per '
                'level, then coins or a short ad.',
            icon: Icons.lightbulb_rounded,
          ),
          const SizedBox(height: 16),
          ChunkyButton(
            label: 'Got it!',
            color: t.success,
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.index,
    required this.title,
    required this.body,
    this.demo,
    this.icon,
  });

  final int index;
  final String title;
  final String body;
  final List<int>? demo;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          SizedBox(
            width: 64,
            child: demo != null
                ? Stack(
                    clipBehavior: Clip.none,
                    children: [
                      MiniTile(value: demo![0], size: 38),
                      Positioned(
                        left: 22,
                        top: 10,
                        child: MiniTile(value: demo![1], size: 38),
                      ),
                    ],
                  )
                : Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: t.warning,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(icon, color: Colors.white),
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$index. $title',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    color: t.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  body,
                  style: TextStyle(fontSize: 12, color: t.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
