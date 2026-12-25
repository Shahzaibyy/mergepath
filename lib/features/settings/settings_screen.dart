import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_services.dart';
import '../../app/routes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';
import 'application/settings_cubit.dart';
import 'data/settings_repository.dart';
import 'how_to_play_dialog.dart';
import 'rate_us_dialog.dart';

/// 12 - Settings: sound, music, haptics toggles; How to Play, Themes,
/// Rate Us, Privacy Policy.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static const version = '1.1.0';

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return Scaffold(
      body: GameBackground(
        child: SafeArea(
          child: BlocBuilder<SettingsCubit, AppSettings>(
            builder: (context, s) {
              final c = context.read<SettingsCubit>();
              return ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  const ScreenHeader(title: 'Settings'),
                  _Group(
                    children: [
                      _SwitchRow(
                        icon: Icons.volume_up_rounded,
                        color: t.success,
                        label: 'Sound Effects',
                        value: s.soundEffects,
                        onChanged: c.setSoundEffects,
                      ),
                      _SwitchRow(
                        icon: Icons.record_voice_over_rounded,
                        color: const Color(0xFFE0153A),
                        label: 'Voice Callouts',
                        value: s.voice,
                        onChanged: c.setVoice,
                      ),
                      _SwitchRow(
                        icon: Icons.music_note_rounded,
                        color: t.info,
                        label: 'Background Music',
                        value: s.music,
                        onChanged: c.setMusic,
                      ),
                      _SwitchRow(
                        icon: Icons.vibration_rounded,
                        color: t.warning,
                        label: 'Vibration / Haptics',
                        value: s.haptics,
                        onChanged: c.setHaptics,
                      ),
                    ],
                  ),
                  _Group(
                    children: [
                      _LinkRow(
                        icon: Icons.help_rounded,
                        color: t.info,
                        label: 'How to Play',
                        onTap: () => showHowToPlay(context),
                      ),
                      _LinkRow(
                        icon: Icons.palette_rounded,
                        color: t.danger,
                        label: 'Themes',
                        onTap: () =>
                            Navigator.pushNamed(context, Routes.themes),
                      ),
                      _LinkRow(
                        icon: Icons.star_rounded,
                        color: t.success,
                        label: 'Rate Us',
                        onTap: () => showRateUs(context),
                      ),
                      const _AdPrivacyRow(),
                      _LinkRow(
                        icon: Icons.shield_rounded,
                        color: t.textSecondary,
                        label: 'Privacy Policy',
                        onTap: () =>
                            Navigator.pushNamed(context, Routes.privacy),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Kingtile • Version $version',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: t.textSecondary, fontSize: 12),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Material(
        color: t.surface,
        elevation: 2,
        shadowColor: const Color(0x33000000),
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) Divider(height: 1, indent: 64, color: t.slotColor),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.icon, required this.color});
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 36,
    height: 36,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Icon(icon, color: Colors.white, size: 20),
  );
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final Color color;
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return SwitchListTile(
      secondary: _Badge(icon: icon, color: color),
      title: Text(
        label,
        style: TextStyle(fontWeight: FontWeight.w700, color: t.textPrimary),
      ),
      value: value,
      onChanged: onChanged,
    );
  }
}

/// "Ad privacy choices": only where Google's consent rules require it.
class _AdPrivacyRow extends StatefulWidget {
  const _AdPrivacyRow();

  @override
  State<_AdPrivacyRow> createState() => _AdPrivacyRowState();
}

class _AdPrivacyRowState extends State<_AdPrivacyRow> {
  late final Future<bool> _required = context
      .read<AppServices>()
      .ads
      .privacyOptionsRequired();

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return FutureBuilder<bool>(
      future: _required,
      builder: (context, snap) => snap.data != true
          ? const SizedBox.shrink()
          : _LinkRow(
              icon: Icons.privacy_tip_rounded,
              color: t.info,
              label: 'Ad privacy choices',
              onTap: () => context.read<AppServices>().ads.showPrivacyOptions(),
            ),
    );
  }
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return ListTile(
      leading: _Badge(icon: icon, color: color),
      title: Text(
        label,
        style: TextStyle(fontWeight: FontWeight.w700, color: t.textPrimary),
      ),
      trailing: Icon(Icons.chevron_right_rounded, color: t.textSecondary),
      onTap: onTap,
    );
  }
}
