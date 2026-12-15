import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';

Future<void> showRateUs(BuildContext context) =>
    showGameModal<void>(context, const RateUsDialog());

/// Rate Us (not in the mockups). Offline-safe: it never opens a URL by
/// itself. Wire `in_app_review` here later if you want the OS review sheet;
/// that call uses the store app, not your own backend.
class RateUsDialog extends StatefulWidget {
  const RateUsDialog({super.key});

  @override
  State<RateUsDialog> createState() => _RateUsDialogState();
}

class _RateUsDialogState extends State<RateUsDialog> {
  int _stars = 0;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return ModalCard(
      title: 'Rate Us',
      color: t.success,
      onClose: () => Navigator.pop(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Enjoying Merge Path?',
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 18,
              color: t.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  tooltip: '$i stars',
                  onPressed: () => setState(() => _stars = i),
                  icon: Icon(
                    Icons.star_rounded,
                    size: 36,
                    color: i <= _stars ? const Color(0xFFFFC93C) : t.slotColor,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          ChunkyButton(
            label: _stars == 0 ? 'Maybe later' : 'Submit',
            color: _stars == 0 ? t.textSecondary : t.success,
            onPressed: () {
              Navigator.pop(context);
              if (_stars > 0) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      _stars >= 4
                          ? 'Thank you! Please leave a review on the store.'
                          : 'Thanks for the feedback!',
                    ),
                  ),
                );
              }
            },
          ),
        ],
      ),
    );
  }
}
