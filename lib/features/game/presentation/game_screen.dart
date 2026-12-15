import 'dart:math' as math;

import 'package:flame/game.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_services.dart';
import '../../../app/routes.dart';
import '../../../core/services/haptics_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../levels/progress_cubit.dart';
import '../../settings/application/settings_cubit.dart';
import '../../settings/data/settings_repository.dart';
import '../application/game_cubit.dart';
import '../domain/domain.dart';
import 'flame/merge_path_game.dart';
import 'flame/tile_component.dart';
import 'overlays/game_over_overlay.dart';
import 'overlays/level_complete_overlay.dart';
import 'overlays/pause_overlay.dart';

/// 04-06 Gameplay: Flutter HUD around a Flame `GameWidget` board.
class GameScreen extends StatelessWidget {
  const GameScreen({super.key, required this.level});
  final LevelConfig level;

  @override
  Widget build(BuildContext context) {
    final services = context.read<AppServices>();
    return BlocProvider(
      create: (ctx) => GameCubit(
        level: level,
        sessions: services.sessions,
        scores: services.scores,
        progress: ctx.read<ProgressCubit>(),
        ads: services.ads,
        audio: services.audio,
        haptics: services.haptics,
      ),
      child: const _GameView(),
    );
  }
}

class _GameView extends StatefulWidget {
  const _GameView();

  @override
  State<_GameView> createState() => _GameViewState();
}

class _GameViewState extends State<_GameView> with WidgetsBindingObserver {
  late final GameCubit _cubit = context.read<GameCubit>();
  late final MergePathGame _game = MergePathGame(
    theme: context.read<SettingsCubit>().theme,
    gridSize: _cubit.state.game.level.boardSize,
    goal: _cubit.state.game.level.goal,
    commands: _cubit.commands,
    onMoveRequested: _cubit.move,
    onReady: _cubit.attach,
    onMergeLanded: _cubit.mergeLanded,
    onDragCue: (cue) => _cubit.dragCue(switch (cue) {
      DragCue.pickUp => HapticCue.pickUp,
      DragCue.armed => HapticCue.armed,
      DragCue.disarmed => HapticCue.disarmed,
      DragCue.blocked => HapticCue.blocked,
    }),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cubit.persistNow();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _cubit.persistNow();
      if (state == AppLifecycleState.paused &&
          _cubit.state.result == null &&
          !_cubit.state.paused) {
        _cubit.setPaused(true);
      }
    }
  }

  Future<void> _onUndo() async {
    final r = await _cubit.undo();
    if (mounted) showAssistOutcome(context, r, what: 'undo');
  }

  Future<void> _onHint() async {
    final r = await _cubit.hint();
    if (mounted) showAssistOutcome(context, r, what: 'hint');
  }

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return MultiBlocListener(
      listeners: [
        BlocListener<SettingsCubit, AppSettings>(
          listenWhen: (a, b) => a.themeId != b.themeId,
          listener: (context, s) =>
              _game.theme = context.read<SettingsCubit>().theme,
        ),
        BlocListener<GameCubit, GameViewState>(
          listenWhen: (a, b) => a.paused != b.paused || a.result != b.result,
          listener: (context, s) {
            final blocked = s.paused || s.result != null;
            _game.inputEnabled = !blocked;
            if (s.paused) {
              _game.pauseEngine();
            } else {
              _game.resumeEngine();
            }
          },
        ),
      ],
      child: Scaffold(
        body: GameBackground(
          child: BlocBuilder<GameCubit, GameViewState>(
            builder: (context, s) {
              final g = s.game;
              return Stack(
                children: [
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Column(
                        children: [
                          const SizedBox(height: 8),
                          _TopBar(
                            level: g.level,
                            onPause: () => _cubit.setPaused(true),
                          ),
                          const SizedBox(height: 12),
                          _GoalProgress(
                            maxTile: g.board.maxValue,
                            goal: g.level.goal,
                          ),
                          const Spacer(),
                          Row(
                            children: [
                              StatChip(
                                label: 'Score',
                                value: formatNumber(g.score),
                              ),
                              const SizedBox(width: 8),
                              _ComboChip(combo: g.combo),
                              const Spacer(),
                              _DifficultyPill(difficulty: g.level.difficulty),
                            ],
                          ),
                          const SizedBox(height: 12),
                          AspectRatio(
                            aspectRatio: 1,
                            child: GameWidget(game: _game),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Drag a tile onto a matching neighbour',
                            style: TextStyle(
                              color: t.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Spacer(),
                          Row(
                            children: [
                              Expanded(
                                child: ChunkyButton(
                                  label: 'Undo',
                                  icon: Icons.undo_rounded,
                                  color: t.danger,
                                  badge: s.undoQuote.badge,
                                  onPressed: g.canUndo ? _onUndo : null,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: ChunkyButton(
                                  label: 'Hint',
                                  icon: Icons.lightbulb_rounded,
                                  color: t.info,
                                  badge: s.hintQuote.badge,
                                  onPressed: g.status == GameStatus.playing
                                      ? _onHint
                                      : null,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Moves ${g.moves} • Best ${formatNumber(s.best)}',
                            style: TextStyle(
                              color: t.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                      ),
                    ),
                  ),
                  if (s.paused) const PauseOverlay(),
                  if (s.result != null && g.status == GameStatus.won)
                    LevelCompleteOverlay(state: s),
                  if (s.result != null && g.status == GameStatus.lost)
                    GameOverOverlay(state: s),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.level, required this.onPause});
  final LevelConfig level;
  final VoidCallback onPause;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return Row(
      children: [
        RoundIconButton(
          icon: Icons.pause_rounded,
          tooltip: 'Pause',
          onPressed: onPause,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
            decoration: BoxDecoration(
              color: t.info.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: t.info.withValues(alpha: 0.4)),
            ),
            child: Text(
              'LEVEL ${level.number} • GOAL ${level.goal}',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w900,
                color: t.textPrimary,
                letterSpacing: 0.6,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        RoundIconButton(
          icon: Icons.home_rounded,
          tooltip: 'Home',
          onPressed: () =>
              Navigator.of(context).popUntil(ModalRoute.withName(Routes.home)),
        ),
      ],
    );
  }
}

class _DifficultyPill extends StatelessWidget {
  const _DifficultyPill({required this.difficulty});
  final Difficulty difficulty;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: t.accentFor(difficulty.index),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        difficulty.label.toUpperCase(),
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

/// Shows a short message after Undo / Hint when nothing happened.
void showAssistOutcome(
  BuildContext context,
  AssistOutcome outcome, {
  required String what,
}) {
  if (!context.mounted) return;
  final text = switch (outcome) {
    AssistOutcome.done => null,
    AssistOutcome.nothing =>
      what == 'hint' ? 'No helpful move found.' : 'Nothing to undo.',
    AssistOutcome.adSkipped => 'Watch the whole ad to get your $what.',
    AssistOutcome.adUnavailable =>
      'No ad available right now. Check your connection and try again.',
  };
  if (text == null) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Progress to the goal on a log2 scale. Every merge doubles a tile, so
/// "how many doublings are done" is the honest measure: 32 of 64 is 5/6 of
/// the way there, not half.
class _GoalProgress extends StatelessWidget {
  const _GoalProgress({required this.maxTile, required this.goal});
  final int maxTile;
  final int goal;

  static double _log2(int v) => v <= 1 ? 0 : math.log(v) / math.ln2;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    final p = (_log2(maxTile) / _log2(goal)).clamp(0.0, 1.0);
    final close = maxTile * 2 >= goal;
    return Semantics(
      label: 'Biggest tile $maxTile of goal $goal',
      child: Row(
        children: [
          MiniTile(value: maxTile < 2 ? 2 : maxTile, size: 30),
          const SizedBox(width: 10),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: p),
                duration: const Duration(milliseconds: 450),
                curve: Curves.easeOutBack,
                builder: (_, v, _) => LinearProgressIndicator(
                  value: v.clamp(0.0, 1.0),
                  minHeight: 12,
                  backgroundColor: t.slotColor,
                  color: close ? t.warning : t.success,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          MiniTile(value: goal, size: 30),
        ],
      ),
    );
  }
}

/// Small flame chip while a merge streak is running.
class _ComboChip extends StatelessWidget {
  const _ComboChip({required this.combo});
  final int combo;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
      child: combo < 2
          ? const SizedBox.shrink()
          : Container(
              key: ValueKey(combo),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: t.warning,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                '🔥 x$combo',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
    );
  }
}
