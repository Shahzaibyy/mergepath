import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/ads/ad_service.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/haptics_service.dart';
import '../../leaderboard/data/score_repository.dart';
import '../../levels/progress_cubit.dart';
import '../data/game_session_repository.dart';
import '../domain/domain.dart';

/// Instructions for the Flame layer. The cubit decides *what* happened; the
/// Flame board decides *how* it looks.
sealed class BoardCommand {
  const BoardCommand();
}

class AnimateEvents extends BoardCommand {
  const AnimateEvents(
    this.events, {
    this.scoreGained = 0,
    this.combo = 0,
    this.quickMerge = false,
    this.timeBonusMs = 0,
  });
  final List<BoardEvent> events;

  /// Points earned, shown as floating "+N" where merges land.
  final int scoreGained;

  /// Merge streak, shown as "COMBO xN" from 2 upwards.
  final int combo;

  /// Several merges at once: the board ripples them out one after another.
  final bool quickMerge;

  /// Time attack seconds won by this move ("+1s").
  final int timeBonusMs;
}

/// Rebuild all tiles without animation (new game, undo, theme change).
class SyncBoard extends BoardCommand {
  const SyncBoard(this.board);
  final Board board;
}

class RejectMove extends BoardCommand {
  const RejectMove(this.move);
  final Move move;
}

/// Outcome of pressing Undo, Hint, Quick Merge or Continue.
enum AssistOutcome {
  /// Applied.
  done,

  /// Nothing to do (no history, game over, no helpful move).
  nothing,

  /// The player closed the rewarded ad before the end.
  adSkipped,

  /// No rewarded ad could be loaded (offline or no fill).
  adUnavailable,
}

class ShowHint extends BoardCommand {
  const ShowHint(this.move);
  final Move move;
}

class LevelResult {
  const LevelResult({
    required this.stars,
    required this.tokensEarned,
    required this.rank,
    required this.best,
    this.winStreak = 0,
    this.streakLost = 0,
  });
  final int stars;
  final int tokensEarned;
  final int? rank;
  final int best;

  /// Win streak after this result (for the "3/5" pips).
  final int winStreak;

  /// Streak this loss broke (0 if none). Undo / Continue gives it back.
  final int streakLost;
}

class GameViewState {
  const GameViewState({
    required this.game,
    required this.undoQuote,
    required this.hintQuote,
    required this.best,
    this.continueQuote = const AssistQuote.ad(),
    this.quickMergePairs = 0,
    this.paused = false,
    this.result,
  });

  final GameState game;
  final AssistQuote undoQuote;
  final AssistQuote hintQuote;

  /// How a "+30s" / "+moves" continue would be paid for.
  final AssistQuote continueQuote;

  /// Pairs a Quick Merge would merge right now.
  final int quickMergePairs;
  final int best;
  final bool paused;
  final LevelResult? result;

  bool get canQuickMerge =>
      game.status == GameStatus.playing &&
      game.quickMergesLeft > 0 &&
      quickMergePairs > 0;

  /// A clock or move-limit loss can be continued once per attempt.
  bool get canContinue {
    final r = game.lossReason;
    return game.continues == 0 &&
        (r == LossReason.timeUp || r == LossReason.outOfMoves);
  }

  GameViewState copyWith({
    GameState? game,
    AssistQuote? undoQuote,
    AssistQuote? hintQuote,
    AssistQuote? continueQuote,
    int? quickMergePairs,
    int? best,
    bool? paused,
    LevelResult? result,
    bool clearResult = false,
  }) => GameViewState(
    game: game ?? this.game,
    undoQuote: undoQuote ?? this.undoQuote,
    hintQuote: hintQuote ?? this.hintQuote,
    continueQuote: continueQuote ?? this.continueQuote,
    quickMergePairs: quickMergePairs ?? this.quickMergePairs,
    best: best ?? this.best,
    paused: paused ?? this.paused,
    result: clearResult ? null : (result ?? this.result),
  );
}

class GameCubit extends Cubit<GameViewState> {
  GameCubit({
    required LevelConfig level,
    required this.sessions,
    required this.scores,
    required this.progress,
    required this.ads,
    required this.audio,
    required this.haptics,
    this.engine = const GameEngine(),
    this.solver = const HintSolver(),
    this.policy = const AssistPolicy(),
  }) : super(_initial(level, sessions, scores, engine, policy)) {
    clock.value = state.game.timeLeftMs ?? 0;
  }

  final GameSessionRepository sessions;
  final ScoreRepository scores;
  final ProgressCubit progress;
  final AdService ads;
  final AudioService audio;
  final HapticsService haptics;
  final GameEngine engine;
  final HintSolver solver;
  final AssistPolicy policy;

  /// Seconds a time attack continue adds, and moves a Big Block one adds.
  static const continueSeconds = 30;
  static const continueMoves = 6;

  final _commands = StreamController<BoardCommand>.broadcast();

  /// Time attack clock in milliseconds, updated ~10x a second without
  /// rebuilding the whole screen. The game state copy is refreshed on
  /// every move and save.
  final ValueNotifier<int> clock = ValueNotifier(0);

  void _send(BoardCommand c) {
    if (!_commands.isClosed) _commands.add(c);
  }

  /// Commands for the Flame board, in order.
  Stream<BoardCommand> get commands => _commands.stream;

  static GameViewState _initial(
    LevelConfig level,
    GameSessionRepository sessions,
    ScoreRepository scores,
    GameEngine engine,
    AssistPolicy policy,
  ) {
    final game = sessions.load(level) ?? engine.newGame(level);
    const none = AssistQuote.free(0);
    final best = scores.best(level.difficulty);
    return GameViewState(
      game: game,
      undoQuote: none,
      hintQuote: none,
      best: best,
      // A restored lost attempt opens on its game-over card again.
      result: game.status == GameStatus.lost
          ? LevelResult(stars: 0, tokensEarned: 0, rank: null, best: best)
          : null,
    );
  }

  /// The game with the live clock folded in.
  GameState get _game => state.game.level.hasClock
      ? state.game.copyWith(timeLeftMs: clock.value)
      : state.game;

  /// Call once after the Flame board is mounted.
  void attach() {
    _emitQuotes();
    _send(SyncBoard(state.game.board));
    if (state.game.level.hasClock) _startClock();
  }

  void _emitQuotes([GameState? g]) {
    if (isClosed) return;
    final game = g ?? state.game;
    if (game.level.hasClock) clock.value = game.timeLeftMs ?? 0;
    final tokens = progress.state.tokens;
    emit(
      state.copyWith(
        game: game,
        undoQuote: policy.quoteUndo(
          usedThisLevel: game.undosUsed,
          tokens: tokens,
        ),
        hintQuote: policy.quoteHint(
          usedThisLevel: game.hintsUsed,
          tokens: tokens,
        ),
        continueQuote: tokens > 0
            ? AssistQuote.token(tokens)
            : const AssistQuote.ad(),
        quickMergePairs: game.status == GameStatus.playing
            ? engine.quickMergeCount(game.board)
            : 0,
      ),
    );
  }

  // ---- Time attack clock -------------------------------------------------

  Timer? _ticker;
  final Stopwatch _watch = Stopwatch();
  int _lastSecond = -1;

  bool get _clockRuns =>
      !isClosed &&
      !state.paused &&
      !_busy &&
      state.result == null &&
      state.game.status == GameStatus.playing;

  void _startClock() {
    _ticker?.cancel();
    _watch
      ..reset()
      ..start();
    _ticker = Timer.periodic(const Duration(milliseconds: 100), (_) {
      // Real elapsed time, not tick counts: timers drift and skip frames.
      final ms = _watch.elapsedMilliseconds;
      _watch
        ..reset()
        ..start();
      advanceClock(ms);
    });
  }

  /// Spends [ms] of the time attack clock while play is running.
  @visibleForTesting
  void advanceClock(int ms) {
    if (!_clockRuns || !state.game.level.hasClock) return;
    final next = engine.elapse(_game, ms);
    clock.value = next.timeLeftMs ?? 0;
    final second = (clock.value / 1000).ceil();
    if (second != _lastSecond) {
      _lastSecond = second;
      // Final countdown: a tick every second, a firmer one for the last 3.
      if (second <= 10 && second > 0) {
        audio.play(Sfx.tap);
        if (second <= 3) unawaited(haptics.play(HapticCue.armed));
      }
    }
    if (next.status == GameStatus.lost) {
      _emitQuotes(next);
      unawaited(_afterMove(next));
    }
  }

  // ---- Moves -------------------------------------------------------------

  Future<void> move(Move move) async {
    if (isClosed || state.paused || _busy) return;
    final r = engine.apply(_game, move);
    switch (r) {
      case MoveRejected():
        _send(RejectMove(move));
        audio.play(Sfx.invalid);
        unawaited(haptics.play(HapticCue.invalid));
      case MoveAccepted(
        state: final next,
        :final events,
        :final mergedValue,
        :final scoreGained,
        :final combo,
        :final timeBonusMs,
      ):
        _send(
          AnimateEvents(
            events,
            scoreGained: scoreGained,
            combo: combo,
            timeBonusMs: timeBonusMs,
          ),
        );
        // Merge sound and buzz fire from [mergeLanded] when the tiles touch
        // on screen, so ears, eyes and fingers agree.
        if (mergedValue == 0) {
          audio.play(Sfx.move);
          unawaited(haptics.play(HapticCue.slide));
        }
        _emitQuotes(next);
        await _afterMove(next);
    }
  }

  /// Quick Merge: merges every matching pair at once. Limited uses per
  /// level; one Undo reverses all of it.
  Future<AssistOutcome> quickMerge() async {
    if (isClosed || state.paused || _busy) return AssistOutcome.nothing;
    final r = engine.quickMerge(_game);
    switch (r) {
      case MoveRejected():
        audio.play(Sfx.invalid);
        unawaited(haptics.play(HapticCue.invalid));
        return AssistOutcome.nothing;
      case MoveAccepted(state: final next, :final events, :final scoreGained):
        _send(
          AnimateEvents(events, scoreGained: scoreGained, quickMerge: true),
        );
        audio.play(Sfx.hint);
        _emitQuotes(next);
        await _afterMove(next);
        return AssistOutcome.done;
    }
  }

  DateTime _lastMergeCue = DateTime.fromMillisecondsSinceEpoch(0);

  /// Called by the board when a merging tile visibly lands. A Quick Merge
  /// ripple lands a pair every 55 ms, so each gets its own tick; anything
  /// closer than 40 ms is folded into one sound and buzz instead of stacking.
  void mergeLanded(int value, int combo) {
    final now = DateTime.now();
    if (now.difference(_lastMergeCue).inMilliseconds < 40) return;
    _lastMergeCue = now;
    audio.play(Sfx.merge);
    // Haptic strength follows the tile's tier within this level, so a big
    // late-level number doesn't max out every buzz.
    final scale = state.game.level.spawnBase ~/ 2;
    unawaited(haptics.merge(value ~/ (scale < 1 ? 1 : scale), combo: combo));
  }

  /// Drag feedback from the board (pick up, halfway detent, blocked).
  void dragCue(HapticCue cue) => unawaited(haptics.play(cue));

  /// Streak value before the last loss, so Undo / Continue can restore it.
  int? _streakBeforeLoss;

  Future<void> _afterMove(GameState game) async {
    switch (game.status) {
      case GameStatus.playing:
        await sessions.save(game);
      case GameStatus.won:
        _ticker?.cancel();
        await sessions.clear(game.level);
        final stars = policy.starsFor(
          moves: game.moves,
          par: LevelCatalog.parFor(game.level),
        );
        final earned = await progress.recordWin(
          game.level,
          stars: stars,
          score: game.score,
        );
        final rank = await _recordScore(game, won: true);
        if (isClosed) return;
        audio.play(Sfx.win);
        unawaited(haptics.play(HapticCue.win));
        emit(
          state.copyWith(
            result: LevelResult(
              stars: stars,
              tokensEarned: earned,
              rank: rank,
              best: scores.best(game.level.difficulty),
              winStreak: progress.state.winStreak,
            ),
            best: scores.best(game.level.difficulty),
          ),
        );
      case GameStatus.lost:
        // Keep the session so "Undo & continue" works after a restart.
        await sessions.save(game);
        _streakBeforeLoss ??= await progress.breakStreak(game.level);
        final rank = await _recordScore(game, won: false);
        if (isClosed) return;
        audio.play(Sfx.lose);
        unawaited(haptics.play(HapticCue.lose));
        emit(
          state.copyWith(
            result: LevelResult(
              stars: 0,
              tokensEarned: 0,
              rank: rank,
              best: scores.best(game.level.difficulty),
              winStreak: progress.state.winStreak,
              streakLost: (_streakBeforeLoss ?? 0) > progress.state.winStreak
                  ? _streakBeforeLoss!
                  : 0,
            ),
            best: scores.best(game.level.difficulty),
          ),
        );
    }
  }

  /// Streak levels stay off the per-difficulty leaderboards, which compare
  /// like with like.
  Future<int?> _recordScore(GameState g, {required bool won}) async {
    if (g.level.mode.isStreak) return null;
    return scores.add(
      g.level.difficulty,
      ScoreEntry(
        score: g.score,
        level: g.level.number,
        maxTile: g.board.maxValue,
        won: won,
        at: DateTime.now(),
      ),
    );
  }

  Future<AssistOutcome> _payFor(AssistQuote quote) async {
    switch (quote.source) {
      case AssistSource.free:
        return AssistOutcome.done;
      case AssistSource.token:
        return await progress.spendToken() ? AssistOutcome.done : _watchAd();
      case AssistSource.ad:
        return _watchAd();
    }
  }

  Future<AssistOutcome> _watchAd() async {
    await audio.pauseMusic();
    final r = await ads.showRewarded();
    if (!isClosed && !state.paused) unawaited(audio.resumeMusic());
    return switch (r) {
      RewardOutcome.earned => AssistOutcome.done,
      RewardOutcome.skipped => AssistOutcome.adSkipped,
      RewardOutcome.unavailable => AssistOutcome.adUnavailable,
    };
  }

  bool _busy = false;

  /// Undo the last move, paying with a free use, a token or a rewarded ad.
  Future<AssistOutcome> undo() async {
    if (!state.game.canUndo || _busy) return AssistOutcome.nothing;
    if (engine.undo(_game) == null) return AssistOutcome.nothing;
    _busy = true;
    try {
      final paid = await _payFor(state.undoQuote);
      if (paid != AssistOutcome.done) return paid;
      if (isClosed || !state.game.canUndo) return AssistOutcome.nothing;
      final g = engine.undo(_game);
      if (g == null) return AssistOutcome.nothing;
      await _resume(g, Sfx.undo);
      return AssistOutcome.done;
    } finally {
      _busy = false;
    }
  }

  /// After a clock or move-limit loss: +[continueSeconds] or
  /// +[continueMoves], once per attempt, for a token or a rewarded ad.
  Future<AssistOutcome> continueAfterLoss() async {
    if (!state.canContinue || _busy) return AssistOutcome.nothing;
    _busy = true;
    try {
      final paid = await _payFor(state.continueQuote);
      if (paid != AssistOutcome.done) return paid;
      if (isClosed) return AssistOutcome.nothing;
      final g = engine.extend(
        _game,
        seconds: continueSeconds,
        moves: continueMoves,
      );
      if (g == null) return AssistOutcome.nothing;
      await _resume(g, Sfx.hint);
      return AssistOutcome.done;
    } finally {
      _busy = false;
    }
  }

  /// Back to play from [g] (after undo or continue): hides the result card,
  /// gives back a streak the loss took, and resyncs the board.
  Future<void> _resume(GameState g, Sfx sfx) async {
    emit(state.copyWith(clearResult: true));
    _emitQuotes(g);
    _send(SyncBoard(g.board));
    audio.play(sfx);
    unawaited(haptics.play(HapticCue.tap));
    final streak = _streakBeforeLoss;
    if (g.status == GameStatus.playing && streak != null) {
      _streakBeforeLoss = null;
      await progress.restoreStreak(streak);
    }
    if (g.level.hasClock) _watch.reset();
    await sessions.save(g);
  }

  /// Shows a suggested move, paying like [undo].
  Future<AssistOutcome> hint() async {
    if (state.game.status != GameStatus.playing || _busy) {
      return AssistOutcome.nothing;
    }
    final game = _game;
    // The Big Block planner is a search; keep it off the UI thread.
    final m = game.level.mode == GameMode.bigBlock && !kIsWeb
        ? await Isolate.run(() => const HintSolver().suggestFor(game))
        : solver.suggestFor(game);
    if (m == null || isClosed || state.game.status != GameStatus.playing) {
      return AssistOutcome.nothing;
    }
    if (state.game.board.toString() != game.board.toString()) {
      return AssistOutcome.nothing; // Board changed while thinking.
    }
    _busy = true;
    try {
      final paid = await _payFor(state.hintQuote);
      if (paid != AssistOutcome.done) return paid;
      if (isClosed) return AssistOutcome.nothing;
      final g = _game.copyWith(hintsUsed: state.game.hintsUsed + 1);
      _emitQuotes(g);
      _send(ShowHint(m));
      audio.play(Sfx.hint);
      await sessions.save(g);
      return AssistOutcome.done;
    } finally {
      _busy = false;
    }
  }

  Future<void> restart() async {
    _streakBeforeLoss = null;
    await sessions.clear(state.game.level);
    if (isClosed) return;
    final g = engine.newGame(state.game.level);
    emit(state.copyWith(paused: false, clearResult: true));
    _emitQuotes(g);
    _send(SyncBoard(g.board));
    _lastSecond = -1;
    if (g.level.hasClock) _startClock();
  }

  void setPaused(bool paused) {
    if (isClosed) return;
    emit(state.copyWith(paused: paused));
    paused ? audio.pauseMusic() : audio.resumeMusic();
    if (!paused) _watch.reset();
  }

  /// Called on app lifecycle pause.
  Future<void> persistNow() async {
    if (state.game.status != GameStatus.won) await sessions.save(_game);
  }

  /// Re-sync visuals, e.g. after a theme change.
  void resync() => _send(SyncBoard(state.game.board));

  @override
  Future<void> close() async {
    _ticker?.cancel();
    clock.dispose();
    await _commands.close();
    return super.close();
  }
}
