import 'dart:async';
import 'dart:math' as math;

import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_services.dart';
import '../../../app/routes.dart';
import '../../../core/services/haptics_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../economy/economy.dart';
import '../../levels/progress_cubit.dart';
import '../../levels/progress_repository.dart';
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
        voice: services.voice,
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
    valueScale: _cubit.state.game.level.spawnBase ~/ 2,
    gravity: _cubit.state.game.level.gravity,
    commands: _cubit.commands,
    onMoveRequested: _cubit.move,
    onReady: _cubit.attach,
    onMergeLanded: _cubit.mergeLanded,
    onTileTapped: _cubit.smashAt,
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
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _explainFeature().then((_) {
        if (mounted) _cubit.greet();
      }),
    );
  }

  /// The first time a level brings a new mechanic, a short card explains
  /// it (once per mechanic, never on a resumed attempt).
  Future<void> _explainFeature() async {
    final g = _cubit.state.game;
    if (!mounted || g.level.mode != GameMode.classic || g.moves > 0) return;
    final settings = context.read<SettingsCubit>();
    // First a guide to the mode itself, once per difficulty.
    final intro = modeIntro(g.level.difficulty);
    if (!settings.state.seenTips.contains(intro.key)) {
      await settings.markTipSeen(intro.key);
      if (!mounted) return;
      await _showTip(intro, skippable: true);
      if (!mounted) return;
    }
    final feature = LevelCatalog.twistFor(g.level.number).feature;
    final tip = featureTip(feature);
    if (tip == null) return;
    if (settings.state.seenTips.contains(tip.key)) return;
    await settings.markTipSeen(tip.key);
    if (!mounted) return;
    await _showTip(tip);
  }

  Future<void> _showTip(FeatureTip tip, {bool skippable = false}) async {
    final t = GameThemeScope.of(context);
    await showGameModal<void>(
      context,
      ModalCard(
        title: tip.title,
        color: t.info,
        child: Builder(
          builder: (context) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(tip.emoji, style: const TextStyle(fontSize: 56)),
              const SizedBox(height: 8),
              Text(
                tip.body,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: t.textPrimary,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 16),
              ChunkyButton(
                label: skippable ? "Let's go!" : 'Got it!',
                color: t.success,
                onPressed: () => Navigator.of(context).pop(),
              ),
              if (skippable)
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(
                    'Skip',
                    style: TextStyle(
                      color: t.textSecondary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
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

  Future<void> _onQuickMerge() async {
    final settings = context.read<SettingsCubit>();
    if (!settings.state.seenQuickMergeTip) {
      unawaited(settings.markQuickMergeTipSeen());
    }
    final r = await _cubit.quickMerge();
    if (mounted) showAssistOutcome(context, r, what: 'quick merge');
  }

  Future<void> _onHammer() async {
    final r = await _cubit.armHammer();
    if (mounted) showAssistOutcome(context, r, what: 'hammer');
  }

  Future<void> _onBlast() async {
    await _cubit.blast();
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
          listenWhen: (a, b) =>
              a.paused != b.paused ||
              a.result != b.result ||
              a.hammerArmed != b.hammerArmed,
          listener: (context, s) {
            _game.hammerArmed = s.hammerArmed;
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
                          if (g.level.mode == GameMode.bigBlock)
                            _BlocksLeft(
                              left: g.board.tiles.length,
                              total: g.level.openingTiles,
                              goal: g.level.goal,
                              scale: g.level.spawnBase ~/ 2,
                            )
                          else
                            switch (g.level.goalKind) {
                              GoalKind.reach => _GoalProgress(
                                maxTile: g.board.maxValue,
                                goal: g.level.goal,
                                scale: g.level.spawnBase ~/ 2,
                              ),
                              GoalKind.clearIce => _CountGoal(
                                icon: '🧊',
                                label: 'Ice left',
                                done:
                                    g.level.walls.values
                                        .where(Wall.isIce)
                                        .length -
                                    g.board.iceCount,
                                total: g.level.walls.values
                                    .where(Wall.isIce)
                                    .length,
                                remaining: true,
                              ),
                              GoalKind.makeTiles => _CountGoal(
                                tile: g.level.goal,
                                scale: g.level.spawnBase ~/ 2,
                                label: 'Made',
                                done: g.current.made,
                                total: g.level.goalCount,
                              ),
                            },
                          if (g.level.hasClock) ...[
                            const SizedBox(height: 10),
                            _ClockBar(
                              clock: _cubit.clock,
                              limitMs: g.level.timeLimitSeconds * 1000,
                            ),
                          ],
                          const SizedBox(height: 8),
                          // Chips, board and hint move as one block, centred
                          // in the free space. The board is the largest
                          // square that fits, so short screens shrink the
                          // board instead of overflowing the HUD.
                          Expanded(
                            child: LayoutBuilder(
                              builder: (context, box) {
                                const chipsH = 48.0;
                                final hintH = g.movesLeft != null
                                    ? 112.0
                                    : 66.0;
                                final side = math.max(
                                  0.0,
                                  math.min(
                                    box.maxWidth,
                                    box.maxHeight - chipsH - hintH,
                                  ),
                                );
                                return Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    SizedBox(
                                      height: chipsH,
                                      child: Align(
                                        alignment: Alignment.topCenter,
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: FittedBox(
                                                fit: BoxFit.scaleDown,
                                                alignment: Alignment.centerLeft,
                                                child: Row(
                                                  children: [
                                                    StatChip(
                                                      label: 'Score',
                                                      value: formatNumber(
                                                        g.score,
                                                      ),
                                                    ),
                                                    if (g.nextSpawn !=
                                                        null) ...[
                                                      const SizedBox(width: 8),
                                                      _NextChip(
                                                        value: g.nextSpawn!,
                                                        scale:
                                                            g.level.spawnBase ~/
                                                            2,
                                                      ),
                                                    ],
                                                    const SizedBox(width: 8),
                                                    _ComboChip(combo: g.combo),
                                                  ],
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            BlocSelector<
                                              ProgressCubit,
                                              PlayerProgress,
                                              int
                                            >(
                                              selector: (p) => p.coins,
                                              builder: (_, coins) =>
                                                  CoinChip(coins: coins),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    SizedBox.square(
                                      dimension: side,
                                      child: GameWidget(game: _game),
                                    ),
                                    SizedBox(
                                      height: hintH,
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.end,
                                        children: [
                                          if (g.movesLeft != null) ...[
                                            _MovesBar(
                                              used: g.moves,
                                              left: g.movesLeft!,
                                            ),
                                            const SizedBox(height: 6),
                                          ],
                                          SizedBox(
                                            height: 20,
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(
                                                _statusLine(s),
                                                textAlign: TextAlign.center,
                                                style: TextStyle(
                                                  color:
                                                      s.hammerArmed ||
                                                          s.clockWaiting
                                                      ? t.danger
                                                      : t.textSecondary,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          BlastMeter(
                                            charge: g.blastCharge,
                                            ready: s.blastReady,
                                            onBlast: _onBlast,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Expanded(
                                child: ChunkyButton(
                                  label: 'Undo',
                                  icon: Icons.undo_rounded,
                                  color: t.danger,
                                  badge: s.undoQuote.badge,
                                  vertical: true,
                                  onPressed: g.canUndo ? _onUndo : null,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Tooltip(
                                  message:
                                      'Quick Merge: merges every matching '
                                      'pair on the board at once. Counts as '
                                      'one move; Undo reverses all of it. '
                                      '${g.quickMergesLeft} left this level.',
                                  triggerMode: TooltipTriggerMode.longPress,
                                  child: ChunkyButton(
                                    label: 'Quick Merge',
                                    icon: Icons.bolt_rounded,
                                    color: t.warning,
                                    badge: 'x${g.quickMergesLeft}',
                                    vertical: true,
                                    glow: s.canQuickMerge,
                                    onPressed:
                                        g.status == GameStatus.playing &&
                                            g.quickMergesLeft > 0
                                        ? _onQuickMerge
                                        : null,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child:
                                    BlocSelector<
                                      ProgressCubit,
                                      PlayerProgress,
                                      (int, int)
                                    >(
                                      selector: (p) => (p.hammers, p.coins),
                                      builder: (_, w) => ChunkyButton(
                                        label: s.hammerArmed
                                            ? 'Cancel'
                                            : 'Hammer',
                                        icon: s.hammerArmed
                                            ? Icons.close_rounded
                                            : Icons.gavel_rounded,
                                        color: s.hammerArmed
                                            ? t.textSecondary
                                            : const Color(0xFF8E5CF7),
                                        badge: s.hammerArmed
                                            ? null
                                            : w.$1 > 0
                                            ? 'x${w.$1}'
                                            : w.$2 >= Economy.hammerCost
                                            ? '${Economy.hammerCost} 🪙'
                                            : '▶ AD',
                                        vertical: true,
                                        onPressed:
                                            g.status == GameStatus.playing &&
                                                g.level.allowsRemoval
                                            ? _onHammer
                                            : null,
                                      ),
                                    ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: ChunkyButton(
                                  label: 'Hint',
                                  icon: Icons.lightbulb_rounded,
                                  color: t.info,
                                  badge: s.hintQuote.badge,
                                  vertical: true,
                                  onPressed: g.status == GameStatus.playing
                                      ? _onHint
                                      : null,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            g.level.mode.isStreak
                                ? 'Moves ${g.moves}'
                                : g.movesLeft != null
                                ? 'Best ${formatNumber(s.best)}'
                                : 'Moves ${g.moves} • Best ${formatNumber(s.best)}',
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
                  // Coach mark floats above the buttons so showing or
                  // hiding it never resizes the board.
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: MediaQuery.paddingOf(context).bottom + 104,
                    child: BlocSelector<SettingsCubit, AppSettings, bool>(
                      selector: (st) => st.seenQuickMergeTip,
                      builder: (context, seen) => _QuickMergeTip(
                        visible:
                            !seen &&
                            s.canQuickMerge &&
                            !s.paused &&
                            s.result == null,
                        uses: g.level.quickMerges,
                        onDismiss: context
                            .read<SettingsCubit>()
                            .markQuickMergeTipSeen,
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

/// One line under the board: what to do right now.
String _statusLine(GameViewState s) {
  final g = s.game;
  if (s.hammerArmed) return 'Tap any tile to smash it';
  if (s.clockWaiting) return 'Make your first move to start the clock';
  if (s.blastReady) return 'Blast is ready! Tap it to burst the board';
  final l = g.level;
  if (l.mode == GameMode.bigBlock) return 'Merge everything into one block';
  if (l.mode == GameMode.timeAttack) {
    return 'Reach ${formatTileValue(l.goal)} before time runs out';
  }
  if (l.gravity) return 'Slide sideways: tiles fall and chain-merge!';
  return switch (l.goalKind) {
    GoalKind.clearIce => 'Merge right next to the ice to crack it',
    GoalKind.makeTiles =>
      'Make ${l.goalCount} tiles of ${formatTileValue(l.goal)}',
    GoalKind.reach when l.spike && l.hasMoveLimit =>
      'Hard Level: rocks and a tight move budget',
    GoalKind.reach when l.spike => 'Hard Level: rocks block the way',
    GoalKind.reach when l.walls.isNotEmpty =>
      'Rocks block the way. Plan around them',
    GoalKind.reach => 'Merges and combos charge the Blast',
  };
}

/// A one-time explainer for a level mechanic.
typedef FeatureTip = ({String key, String emoji, String title, String body});

/// The guide shown once before the first level of each difficulty.
FeatureTip modeIntro(Difficulty d) => switch (d) {
  Difficulty.easy => (
    key: 'intro_easy',
    emoji: '👆',
    title: 'Easy • 3×3',
    body:
        'Drag a tile onto a matching tile to merge them: 2 + 2 = 4, '
        '4 + 4 = 8. Keep merging until you make the goal tile. No move '
        'limit, so take your time.',
  ),
  Difficulty.medium => (
    key: 'intro_medium',
    emoji: '👣',
    title: 'Medium • 4×4',
    body:
        'Reach the goal within the move budget. Moves used and moves left '
        'are under the board. Finish in fewer moves to earn all 3 stars.',
  ),
  Difficulty.hard => (
    key: 'intro_hard',
    emoji: '🔥',
    title: 'Hard • 5×5',
    body:
        'A big board and a tight move budget. 1 in 4 new tiles arrives as '
        'a double (a 4 instead of a 2), so plan where they can land.',
  ),
};

FeatureTip? featureTip(LevelFeature f) => switch (f) {
  LevelFeature.classic => null,
  LevelFeature.rocks => (
    key: 'rocks',
    emoji: '🪨',
    title: 'Rocks!',
    body:
        'Rocks block their cell. Tiles can\'t move into them, so plan '
        'your merges around them.',
  ),
  LevelFeature.cascade => (
    key: 'cascade',
    emoji: '⬇️',
    title: 'Cascade Level',
    body:
        'Tiles fall down! Slide a tile left or right. Matching tiles that '
        'touch merge on their own and set off chain reactions. Push a tile '
        'into a taller stack and it hops on top.',
  ),
  LevelFeature.spike => (
    key: 'spike',
    emoji: '🔥',
    title: 'Hard Level',
    body:
        'Rocks and a tight move budget. It\'s tough, but a win pays 50% '
        'more coins!',
  ),
  LevelFeature.ice || LevelFeature.rocksAndIce => (
    key: 'ice',
    emoji: '🧊',
    title: 'Clear the Ice',
    body:
        'Ice blocks a cell. Every merge right next to it cracks it. Break '
        'all the ice to win.',
  ),
  LevelFeature.make => (
    key: 'make',
    emoji: '🎯',
    title: 'Make Tiles',
    body:
        'Make the goal tile more than once. Each one you create counts, '
        'even if you merge it again later.',
  ),
  LevelFeature.moves => (
    key: 'moves',
    emoji: '👣',
    title: 'Tight Budget',
    body:
        'Fewer moves than usual on this one. Watch Moves left under the '
        'board and make every move count.',
  ),
  LevelFeature.bigBoard => (
    key: 'bigBoard',
    emoji: '🏰',
    title: 'Bigger Board',
    body:
        'More room to plan, more tiles to keep track of. Build your big '
        'tile in one corner and feed it.',
  ),
  LevelFeature.smallBoard => (
    key: 'smallBoard',
    emoji: '🔍',
    title: 'Tight Squeeze',
    body:
        'A smaller board than usual. Every cell counts, so merge early and '
        'keep space open.',
  ),
  LevelFeature.crowded => (
    key: 'crowded',
    emoji: '🧱',
    title: 'Crowded Start',
    body:
        'The board opens full of tiles. Find the pairs and clear some '
        'room before the new tiles pile up.',
  ),
  LevelFeature.cascadeMix => (
    key: 'cascadeMix',
    emoji: '🏔️',
    title: 'Falling Towers',
    body:
        'Tiles fall, and rocks or ice stop them mid-air. Use them as '
        'shelves to line up chain merges.',
  ),
  LevelFeature.makeMany => (
    key: 'makeMany',
    emoji: '👑',
    title: 'Royal Collection',
    body:
        'Make the goal tile three times. Each one you create counts, even '
        'if you merge it again later.',
  ),
};

/// Top bar title for a level.
String levelTitle(LevelConfig level) => switch (level.mode) {
  GameMode.timeAttack => 'TIME ATTACK • ${formatTileValue(level.goal)}',
  GameMode.bigBlock => 'ONE BIG BLOCK • ${formatTileValue(level.goal)}',
  GameMode.classic =>
    '${level.spike ? '🔥 HARD ' : ''}LEVEL ${level.number} • '
        '${switch (level.goalKind) {
          GoalKind.reach => 'GOAL ${formatTileValue(level.goal)}',
          GoalKind.clearIce => 'CLEAR THE ICE',
          GoalKind.makeTiles => 'MAKE ${level.goalCount}× ${formatTileValue(level.goal)}',
        }}',
};

/// The NEXT tile from the spawn bag, so every slide can be planned.
class _NextChip extends StatelessWidget {
  const _NextChip({required this.value, required this.scale});
  final int value;
  final int scale;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return Semantics(
      label: 'Next tile $value',
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 4, 6, 4),
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 6)],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'NEXT',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: t.textSecondary,
              ),
            ),
            const SizedBox(width: 6),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
              child: MiniTile(
                key: ValueKey(value),
                value: value,
                size: 28,
                scale: scale,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Goal progress for "clear the ice" and "make N tiles".
class _CountGoal extends StatelessWidget {
  const _CountGoal({
    required this.label,
    required this.done,
    required this.total,
    this.icon,
    this.tile,
    this.scale = 1,
    this.remaining = false,
  });
  final String label;
  final int done;
  final int total;
  final String? icon;
  final int? tile;
  final int scale;

  /// Show "left" (total - done) instead of "done/total".
  final bool remaining;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    final p = total <= 0 ? 1.0 : (done / total).clamp(0.0, 1.0);
    return Semantics(
      label: '$label ${remaining ? total - done : done} of $total',
      child: Row(
        children: [
          if (tile != null)
            MiniTile(value: tile!, size: 30, scale: scale)
          else
            SizedBox(
              width: 30,
              child: Text(icon ?? '', style: const TextStyle(fontSize: 24)),
            ),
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
                  color: p >= 1 ? t.success : t.info,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            remaining ? '${total - done} left' : '$done/$total',
            style: TextStyle(fontWeight: FontWeight.w900, color: t.textPrimary),
          ),
        ],
      ),
    );
  }
}

/// The Blast meter: merges fill it (combos faster). Full, it turns into a
/// glowing button that merges every pair and shatters the smallest tiles.
class BlastMeter extends StatefulWidget {
  const BlastMeter({
    super.key,
    required this.charge,
    required this.ready,
    required this.onBlast,
  });
  final int charge;
  final bool ready;
  final VoidCallback onBlast;

  @override
  State<BlastMeter> createState() => _BlastMeterState();
}

class _BlastMeterState extends State<BlastMeter>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didUpdateWidget(BlastMeter old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  void _sync() {
    final animate = widget.ready && !MediaQuery.disableAnimationsOf(context);
    if (animate && !_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    } else if (!animate && _pulse.isAnimating) {
      _pulse
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    const cap = GameEngine.blastCapacity;
    final f = (widget.charge / cap).clamp(0.0, 1.0);
    const hot = Color(0xFFFF7A1A);
    return Semantics(
      button: widget.ready,
      label: widget.ready ? 'Blast ready' : 'Blast ${widget.charge} of $cap',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: widget.ready ? widget.onBlast : null,
        child: AnimatedBuilder(
          animation: _pulse,
          builder: (context, child) {
            final glow = widget.ready ? 0.35 + 0.45 * _pulse.value : 0.0;
            return Transform.scale(
              scale: widget.ready ? 1 + 0.03 * _pulse.value : 1,
              child: Container(
                height: 34,
                decoration: BoxDecoration(
                  color: t.slotColor,
                  borderRadius: BorderRadius.circular(17),
                  boxShadow: [
                    if (widget.ready)
                      BoxShadow(
                        color: hot.withValues(alpha: glow),
                        blurRadius: 18,
                        spreadRadius: 1,
                      ),
                  ],
                ),
                child: child,
              ),
            );
          },
          child: ClipRRect(
            borderRadius: BorderRadius.circular(17),
            child: Stack(
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(end: f),
                  duration: const Duration(milliseconds: 380),
                  curve: Curves.easeOutBack,
                  builder: (_, v, _) => FractionallySizedBox(
                    widthFactor: v.clamp(0.0, 1.0),
                    child: Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Color(0xFFFFC93C), hot, Color(0xFFFF3D6E)],
                        ),
                      ),
                    ),
                  ),
                ),
                Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.local_fire_department_rounded,
                        size: 20,
                        color: widget.ready ? Colors.white : t.textPrimary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        widget.ready
                            ? 'TAP TO BLAST!'
                            : 'BLAST ${widget.charge}/$cap',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.8,
                          color: widget.ready ? Colors.white : t.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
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
              levelTitle(level),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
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

/// Shows a short message after Undo / Hint when nothing happened.
void showAssistOutcome(
  BuildContext context,
  AssistOutcome outcome, {
  required String what,
}) {
  if (!context.mounted) return;
  final text = switch (outcome) {
    AssistOutcome.done => null,
    AssistOutcome.nothing => switch (what) {
      'hint' => 'No helpful move found.',
      'quick merge' => 'No matching neighbours to merge right now.',
      'continue' => 'Nothing to continue.',
      'hammer' => 'The Hammer needs at least two tiles on the board.',
      _ => 'Nothing to undo.',
    },
    AssistOutcome.adSkipped => 'Watch the whole ad to get your $what.',
    AssistOutcome.adUnavailable =>
      'No ad available right now. Check your connection and try again.',
  };
  if (text == null) return;
  showGameMessage(context, text);
}

/// A short message that floats above the Undo / Quick Merge / Hint row
/// instead of covering it, and always times out.
void showGameMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        behavior: SnackBarBehavior.floating,
        persist: false,
        duration: const Duration(milliseconds: 2500),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 120),
      ),
    );
}

/// Progress to the goal on a log2 scale. Every merge doubles a tile, so
/// "how many doublings are done" is the honest measure: 32 of 64 is 5/6 of
/// the way there, not half.
class _GoalProgress extends StatelessWidget {
  const _GoalProgress({
    required this.maxTile,
    required this.goal,
    this.scale = 1,
  });
  final int maxTile;
  final int goal;

  /// Spawn base / 2: progress is measured in doublings above the spawn.
  final int scale;

  static double _log2(num v) => v <= 1 ? 0 : math.log(v) / math.ln2;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    final p = (_log2(maxTile / scale) / _log2(goal / scale)).clamp(0.0, 1.0);
    final close = maxTile * 2 >= goal;
    return Semantics(
      label: 'Biggest tile $maxTile of goal $goal',
      child: Row(
        children: [
          MiniTile(
            value: maxTile < 2 * scale ? 2 * scale : maxTile,
            size: 30,
            scale: scale,
          ),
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
          MiniTile(value: goal, size: 30, scale: scale),
        ],
      ),
    );
  }
}

/// One Big Block: tiles left, counting down to the single goal block.
class _BlocksLeft extends StatelessWidget {
  const _BlocksLeft({
    required this.left,
    required this.total,
    required this.goal,
    required this.scale,
  });
  final int left;
  final int total;
  final int goal;
  final int scale;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    final p = total <= 1 ? 1.0 : ((total - left) / (total - 1)).clamp(0.0, 1.0);
    return Semantics(
      label: '$left blocks left',
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '$left',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                color: t.textPrimary,
              ),
            ),
          ),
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
                  color: left <= 2 ? t.warning : t.success,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          MiniTile(value: goal, size: 30, scale: scale),
        ],
      ),
    );
  }
}

/// Moves used and moves left on a move-limited level, right under the
/// board. Turns amber in the last 5 moves and red in the last 3.
class _MovesBar extends StatelessWidget {
  const _MovesBar({required this.used, required this.left});
  final int used;
  final int left;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    final total = used + left;
    final accent = left <= 3
        ? t.danger
        : left <= 5
        ? t.warning
        : t.info;
    return Semantics(
      label: 'Moves used $used of $total. $left moves left',
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.12),
          border: Border.all(color: accent, width: 2),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  'MOVES USED  $used / $total',
                  style: TextStyle(
                    color: t.textPrimary,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$left LEFT',
              style: TextStyle(
                color: accent,
                fontWeight: FontWeight.w900,
                fontSize: 15,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Time attack countdown. Rebuilds from [clock] only, not the whole HUD.
///
/// Colour runs green -> orange -> red as time drains. In the last ten
/// seconds the bar "beats" once a second: a kick that decays as e^(-6t),
/// the impulse response of a damped system, so it snaps and settles.
class _ClockBar extends StatelessWidget {
  const _ClockBar({required this.clock, required this.limitMs});
  final ValueListenable<int> clock;
  final int limitMs;

  static String label(int ms) {
    final s = (ms / 1000).ceil();
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return ValueListenableBuilder<int>(
      valueListenable: clock,
      builder: (context, ms, _) {
        final f = limitMs <= 0 ? 0.0 : (ms / limitMs).clamp(0.0, 1.0);
        final color = f > 0.5
            ? t.success
            : f > 0.2
            ? t.warning
            : t.danger;
        final urgent = ms <= 10000 && ms > 0;
        final phase = (1000 - ms % 1000) / 1000; // 0 at each whole second
        final beat = urgent ? 1 + 0.07 * math.exp(-6 * phase) : 1.0;
        return Semantics(
          label: 'Time left ${label(ms)}',
          child: Transform.scale(
            scale: beat,
            child: Row(
              children: [
                Icon(Icons.timer_rounded, color: color, size: 26),
                const SizedBox(width: 8),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: f,
                      minHeight: 12,
                      backgroundColor: t.slotColor,
                      color: color,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 52,
                  child: Text(
                    label(ms),
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 18,
                      color: urgent ? t.danger : t.textPrimary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// One-time coach mark above the Quick Merge button.
class _QuickMergeTip extends StatelessWidget {
  const _QuickMergeTip({
    required this.visible,
    required this.uses,
    required this.onDismiss,
  });
  final bool visible;
  final int uses;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return AnimatedSize(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
      child: !visible
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: EdgeInsets.zero,
              child: GestureDetector(
                onTap: onDismiss,
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                      decoration: BoxDecoration(
                        color: t.textPrimary,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.bolt_rounded, color: t.warning),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'New: Quick Merge merges every matching pair '
                              'in one tap. Undo reverses it. $uses per level.',
                              style: TextStyle(
                                color: t.surface,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          Icon(Icons.close_rounded, color: t.surface, size: 18),
                        ],
                      ),
                    ),
                    CustomPaint(
                      size: const Size(18, 9),
                      painter: _ArrowPainter(t.textPrimary),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _ArrowPainter extends CustomPainter {
  _ArrowPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      Path()
        ..moveTo(0, 0)
        ..lineTo(size.width, 0)
        ..lineTo(size.width / 2, size.height)
        ..close(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_ArrowPainter old) => old.color != color;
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
