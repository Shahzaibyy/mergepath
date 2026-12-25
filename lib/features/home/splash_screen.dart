import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_services.dart';
import '../../app/routes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';

/// 01 - Splash: logo, floating tiles, loading bar, "100% Offline" chip.
/// Preloads audio while the bar fills.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final services = context.read<AppServices>();
    await Future.wait([
      _c.forward(),
      services.audio.preload(),
      services.voice.init(),
      // Consent + SDK start; capped so a slow network never blocks play.
      services.ads.initialize().timeout(
        const Duration(seconds: 6),
        onTimeout: () {},
      ),
    ]);
    await services.audio.resumeMusic();
    if (mounted) Navigator.of(context).pushReplacementNamed(Routes.home);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return Scaffold(
      body: GameBackground(
        child: SafeArea(
          child: Stack(
            children: [
              for (final (ax, ay, v, a) in const [
                (-0.7, -0.45, 4, -0.2),
                (0.7, -0.4, 8, 0.15),
                (-0.68, 0.22, 16, 0.12),
                (0.72, 0.25, 32, -0.18),
              ])
                AnimatedBuilder(
                  animation: _c,
                  builder: (_, child) => Align(
                    alignment: Alignment(ax, ay + 0.03 * (1 - _c.value)),
                    child: Opacity(opacity: _c.value.clamp(0, 1), child: child),
                  ),
                  child: MiniTile(value: v, size: 64, angle: a),
                ),
              const Center(child: GameLogo(fontSize: 40)),
              Align(
                alignment: const Alignment(0, 0.82),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 56),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedBuilder(
                        animation: _c,
                        builder: (_, _) => ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: _c.value,
                            minHeight: 12,
                            backgroundColor: t.surface,
                            color: t.success,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'LOADING...',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: t.textSecondary,
                          letterSpacing: 2,
                        ),
                      ),
                      const SizedBox(height: 16),
                      const _OfflineChip(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OfflineChip extends StatelessWidget {
  const _OfflineChip();

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.circle, size: 8, color: t.success),
          const SizedBox(width: 6),
          Text(
            '100% Offline Ready',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: t.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
