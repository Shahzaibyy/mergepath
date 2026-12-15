import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../settings/application/settings_cubit.dart';
import '../../../settings/data/settings_repository.dart';
import '../../application/game_cubit.dart';

/// 07 - Paused: sound/music toggles, Resume, Restart, Home.
class PauseOverlay extends StatelessWidget {
  const PauseOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    final cubit = context.read<GameCubit>();
    return OverlayScrim(
      child: ModalCard(
        title: 'Paused',
        color: t.info,
        child: BlocBuilder<SettingsCubit, AppSettings>(
          builder: (context, s) {
            final settings = context.read<SettingsCubit>();
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _ToggleTile(
                        icon: s.soundEffects
                            ? Icons.volume_up_rounded
                            : Icons.volume_off_rounded,
                        label: 'Sounds',
                        color: t.success,
                        on: s.soundEffects,
                        onTap: () => settings.setSoundEffects(!s.soundEffects),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _ToggleTile(
                        icon: s.music
                            ? Icons.music_note_rounded
                            : Icons.music_off_rounded,
                        label: 'Music',
                        color: t.info,
                        on: s.music,
                        onTap: () => settings.setMusic(!s.music),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                ChunkyButton(
                  label: 'Resume',
                  icon: Icons.play_arrow_rounded,
                  color: t.success,
                  onPressed: () => cubit.setPaused(false),
                ),
                const SizedBox(height: 10),
                ChunkyButton(
                  label: 'Restart',
                  icon: Icons.refresh_rounded,
                  color: t.warning,
                  onPressed: cubit.restart,
                ),
                const SizedBox(height: 10),
                ChunkyButton(
                  label: 'Home',
                  icon: Icons.home_rounded,
                  color: t.danger,
                  onPressed: () {
                    cubit.setPaused(false);
                    Navigator.of(context)
                        .popUntil(ModalRoute.withName(Routes.home));
                  },
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ToggleTile extends StatelessWidget {
  const _ToggleTile({
    required this.icon,
    required this.label,
    required this.color,
    required this.on,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = on ? color : Colors.grey;
    return Semantics(
      toggled: on,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 76,
          decoration: BoxDecoration(
            color: c,
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: Color.lerp(c, Colors.black, 0.25)!,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: Colors.white, size: 28),
              Text(
                label.toUpperCase(),
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dimmed full-screen backdrop shared by the in-game overlays.
class OverlayScrim extends StatelessWidget {
  const OverlayScrim({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Positioned.fill(
    child: ColoredBox(
      color: Colors.white.withValues(alpha: 0.55),
      child: SafeArea(child: child),
    ),
  );
}
