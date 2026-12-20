import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/app_services.dart';
import '../../../../app/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../levels/progress_cubit.dart';
import '../../../rescue/rescue_world.dart';
import '../../application/game_cubit.dart';
import '../../domain/domain.dart';
import '../game_screen.dart';
import 'pause_overlay.dart';

/// 08 - Level Complete: stars, goal tile, score, Next / Replay / Home.
class LevelCompleteOverlay extends StatelessWidget {
  const LevelCompleteOverlay({super.key, required this.state});
  final GameViewState state;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    final level = state.game.level;
    final result = state.result!;
    final hasNext = LevelCatalog.hasNext(level);
    final streak = level.mode.isStreak;
    final scale = level.spawnBase ~/ 2;
    // Let the leftover tiles finish bursting into coins first.
    return _AfterBurst(
      delay: Duration(milliseconds: 450 + result.burstCoins * 110),
      child: OverlayScrim(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.6, end: 1),
          duration: const Duration(milliseconds: 420),
          curve: Curves.elasticOut,
          builder: (_, s, child) => Transform.scale(scale: s, child: child),
          child: ModalCard(
            title: streak ? 'Streak Cleared!' : 'Level Complete!',
            color: streak ? t.warning : t.success,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (streak)
                  const Icon(
                    Icons.workspace_premium_rounded,
                    size: 64,
                    color: Color(0xFFFFC93C),
                  )
                else
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < 3; i++)
                        Padding(
                          padding: EdgeInsets.only(bottom: i == 1 ? 12 : 0),
                          child: Icon(
                            Icons.star_rounded,
                            size: i == 1 ? 56 : 44,
                            color: i < result.stars
                                ? const Color(0xFFFFC93C)
                                : t.slotColor,
                          ),
                        ),
                    ],
                  ),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: t.slotColor.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    children: [
                      MiniTile(value: level.goal, size: 76, scale: scale),
                      const SizedBox(height: 8),
                      Text(
                        switch (level.mode) {
                          GameMode.bigBlock => 'ONE BIG BLOCK!',
                          GameMode.timeAttack => 'BEAT THE CLOCK!',
                          GameMode.classic => 'GOAL REACHED!',
                        },
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          color: t.textPrimary,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 8),
                      StatChip(
                        label: 'Score',
                        value: formatNumber(state.game.score),
                      ),
                      if (!streak) ...[
                        const SizedBox(height: 6),
                        Text(
                          '${state.game.moves} moves • par '
                          '${LevelCatalog.parFor(level)}'
                          '${result.stars < 3 ? ' for ★★★' : ''}',
                          style: TextStyle(
                            color: t.textSecondary,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ],
                      if (result.coinsEarned > 0) ...[
                        const SizedBox(height: 10),
                        _CoinsEarned(result: result),
                      ],
                      if (!streak) ...[
                        const SizedBox(height: 12),
                        StreakPips(
                          count: result.winStreak,
                          total: StreakLevels.winsNeeded,
                          size: 20,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          result.winStreak >= StreakLevels.winsNeeded
                              ? 'Streak level unlocked!'
                              : 'Win streak ${result.winStreak}/'
                                    '${StreakLevels.winsNeeded}',
                          style: TextStyle(
                            color: result.winStreak >= StreakLevels.winsNeeded
                                ? t.warning
                                : t.textSecondary,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (result.coinsEarned > 0 && !result.doubled) ...[
                  const SizedBox(height: 12),
                  ChunkyButton(
                    label: 'Double coins',
                    icon: Icons.ondemand_video_rounded,
                    color: const Color(0xFFE0A93B),
                    badge: '▶ AD',
                    height: 48,
                    onPressed: () async {
                      final r = await context.read<GameCubit>().doubleCoins();
                      if (context.mounted) {
                        showAssistOutcome(context, r, what: 'coins');
                      }
                    },
                  ),
                ],
                const _RescueNudge(),
                const SizedBox(height: 12),
                ChunkyButton(
                  label: hasNext ? 'Next Level' : 'Level Map',
                  icon: Icons.arrow_forward_rounded,
                  color: t.success,
                  onPressed: () async {
                    final nav = Navigator.of(context);
                    await context
                        .read<AppServices>()
                        .ads
                        .maybeShowInterstitial();
                    if (hasNext) {
                      nav.pushReplacementNamed(
                        Routes.game,
                        arguments: LevelCatalog.level(
                          level.difficulty,
                          level.number + 1,
                        ),
                      );
                    } else {
                      nav.pushReplacementNamed(
                        Routes.levels,
                        arguments: streak ? null : level.difficulty,
                      );
                    }
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: ChunkyButton(
                        label: 'Replay',
                        icon: Icons.replay_rounded,
                        color: t.warning,
                        height: 48,
                        onPressed: () async {
                          final cubit = context.read<GameCubit>();
                          await context
                              .read<AppServices>()
                              .ads
                              .maybeShowInterstitial();
                          await cubit.restart();
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ChunkyButton(
                        label: 'Home',
                        icon: Icons.home_rounded,
                        color: t.info,
                        height: 48,
                        onPressed: () =>
                            Navigator.of(context)
                                .popUntil(ModalRoute.withName(Routes.home)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows [child] after [delay] (skipped when animations are off).
class _AfterBurst extends StatefulWidget {
  const _AfterBurst({required this.delay, required this.child});
  final Duration delay;
  final Widget child;

  @override
  State<_AfterBurst> createState() => _AfterBurstState();
}

class _AfterBurstState extends State<_AfterBurst> {
  bool _show = false;
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_show || _timer != null) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _show = true;
    } else {
      _timer = Timer(widget.delay, () {
        if (mounted) setState(() => _show = true);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _show ? widget.child : const SizedBox.shrink();
}

/// "+45 coins" rolling up from zero, with the burst bonus underneath.
class _CoinsEarned extends StatelessWidget {
  const _CoinsEarned({required this.result});
  final LevelResult result;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    final total = result.coinsEarned * (result.doubled ? 2 : 1);
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CoinIcon(size: 30),
            const SizedBox(width: 6),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: total.toDouble()),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (_, v, _) => Text(
                '+${v.round()}',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  color: t.warning,
                ),
              ),
            ),
            if (result.doubled) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: t.success,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'x2',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ],
        ),
        if (result.burstCoins > 0)
          Text(
            'incl. +${result.burstCoins} tile burst bonus',
            style: TextStyle(
              color: t.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
      ],
    );
  }
}

/// Points the player at the next character to save, so every win feeds
/// the rescue story: "Kitten needs 60 coins. You have 45."
class _RescueNudge extends StatelessWidget {
  const _RescueNudge();

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    final p = context.watch<ProgressCubit>().state;
    final next = p.nextRescue;
    if (next == null) return const SizedBox.shrink();
    final (_, task) = next;
    final ready = p.coins >= task.cost;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Material(
        color: (ready ? t.success : t.info).withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => Navigator.of(context).pushNamed(Routes.rescue),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                CharacterImage(task, size: 44),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ready
                            ? 'You can rescue ${task.name} now!'
                            : '${task.name}: ${task.need.toLowerCase()}',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          color: t.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: (p.coins / task.cost).clamp(0.0, 1.0),
                          minHeight: 8,
                          backgroundColor: t.slotColor,
                          color: ready ? t.success : t.warning,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${formatNumber(p.coins)} / ${formatNumber(task.cost)} coins',
                        style: TextStyle(
                          fontSize: 12,
                          color: t.textSecondary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: ready ? t.success : t.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
