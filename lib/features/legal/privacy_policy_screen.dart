import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';

/// Privacy Policy, bundled in the app so it is readable offline.
/// Replace the text with your own policy before publishing.
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  static const _sections = [
    (
      'What we collect',
      'Nothing. Merge Path has no accounts, no analytics, no ads and no servers.',
    ),
    (
      'What stays on your device',
      'Settings, level progress, stars, local scores and your current board. '
          'They are stored only on this device and are deleted when you uninstall the app.',
    ),
    (
      'Network',
      'The game makes no network requests. Purchases, if enabled, are handled by your '
          'device\'s app store.',
    ),
    (
      'Children',
      'The game is suitable for all ages and collects no personal data.',
    ),
    ('Contact', 'Add your support email here before publishing.'),
  ];

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return Scaffold(
      body: GameBackground(
        child: SafeArea(
          child: Column(
            children: [
              const ScreenHeader(title: 'Privacy Policy'),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    for (final (title, body) in _sections)
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: t.surface,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                color: t.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              body,
                              style: TextStyle(
                                color: t.textSecondary,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
