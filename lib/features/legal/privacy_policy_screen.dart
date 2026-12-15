import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';

/// Privacy Policy, bundled in the app so it is readable offline. Keep it in
/// sync with the Play Console Data safety form (AdMob collects device ids).
/// Replace the text with your own policy before publishing.
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  static const _sections = [
    (
      'What we collect',
      'Kingtile has no accounts and no servers of its own. We do not collect your name, '
          'email or contacts.',
    ),
    (
      'What stays on your device',
      'Settings, level progress, stars, local scores and your current board. '
          'They are stored only on this device and are deleted when you uninstall the app.',
    ),
    (
      'Ads',
      'The game shows ads from Google AdMob: banners on menu screens, an occasional '
          'full-screen ad between levels, and optional rewarded ads for extra Undo, Hint '
          'or an early theme unlock. AdMob may use your device\'s advertising ID, IP '
          'address and app interactions to show and measure ads. In the EEA and UK you are '
          'asked for consent first. See policies.google.com/technologies/ads.',
    ),
    (
      'Children',
      'Ads are limited to content rated PG. The game itself collects no personal data.',
    ),
    (
      'Your choices',
      'In the EEA, UK and Switzerland you can change your ad consent any time in '
          'Settings > Ad privacy choices. You can reset your advertising ID in '
          'Android Settings > Privacy > Ads.',
    ),
    (
      'Full policy and contact',
      'Read the full policy at shahzaibyy.github.io/mergepath/privacy and contact us '
          'through github.com/Shahzaibyy/mergepath/issues.',
    ),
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
