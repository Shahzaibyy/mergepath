import 'package:flame/game.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_services.dart';
import '../../../app/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../levels/progress_cubit.dart';
import '../../settings/application/settings_cubit.dart';
import '../../settings/data/settings_repository.dart';
import '../../store/application/entitlement_cubit.dart';
import '../../store/pro_upgrade_dialog.dart';
import '../application/game_cubit.dart';
import '../domain/domain.dart';
import 'flame/merge_path_game.dart';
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
        isPro: () => ctx.read<EntitlementCubit>().state.isPro,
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
    commands: _cubit.commands,
    onMoveRequested: _cubit.move,
    onReady: _cubit.attach,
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
    final ok = await _cubit.undo();
    if (!ok && mounted && _cubit.state.game.canUndo) {
      await showProUpgrade(context);
    }
  }

  Future<void> _onHint() async {
    if (!_cubit.state.hintQuote.available) {
      await showProUpgrade(context);
      return;
    }
    final m = await _cubit.hint();
    if (m == null && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('No helpful move found.')));
    }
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
                          const Spacer(),
                          Row(
                            children: [
                              StatChip(
                                label: 'Score',
                                value: formatNumber(g.score),
                              ),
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
          icon: Icons.refresh_rounded,
          tooltip: 'Restart',
          iconColor: t.danger,
          onPressed: () => context.read<GameCubit>().restart(),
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
