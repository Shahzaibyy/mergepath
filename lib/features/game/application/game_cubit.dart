import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/ads/ad_service.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/haptics_service.dart';
import '../../../core/services/voice_service.dart';
import '../../economy/economy.dart';
import '../../leaderboard/data/score_repository.dart';
import '../../levels/progress_cubit.dart';
import '../data/game_session_repository.dart';
import '../domain/domain.dart';
import 'callouts.dart';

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
    this.blast = false,
    this.timeBonusMs = 0,
    this.board,
  });
  final List<BoardEvent> events;

  /// The board after these events: once the animation has played out, the
  /// Flame board checks itself against it and resyncs if anything drifted
  /// (long gravity cascades interleaved with fast moves).
  final Board? board;

  /// The Blast: merges ripple out, then the smallest tiles shatter.
  final bool blast;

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

/// The level is won: the tiles at [burst] explode one by one into coins.
class CelebrateWin extends BoardCommand {
  const CelebrateWin(this.burst);
  final List<Position> burst;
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
    required this.coinsEarned,
    required this.rank,
    required this.best,
    this.burstCoins = 0,
    this.doubled = false,
    this.winStreak = 0,
    this.streakLost = 0,
  });
  final int stars;

  /// Coins this win paid (including [burstCoins], before any doubling).
  final int coinsEarned;

  /// Part of [coinsEarned] from leftover tiles bursting.
  final int burstCoins;

  /// The player watched an ad to double [coinsEarned].
  final bool doubled;
  final int? rank;
  final int best;

  /// Win streak after this result (for the "3/5" pips).
  final int winStreak;

  /// Streak this loss broke (0 if none). Undo / Continue gives it back.
  final int streakLost;

  LevelResult copyWith({bool? doubled}) => LevelResult(
    stars: stars,
    coinsEarned: coinsEarned,
    rank: rank,
    best: best,
    burstCoins: burstCoins,
    doubled: doubled ?? this.doubled,
    winStreak: winStreak,
    streakLost: streakLost,
  );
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
    this.hammerArmed = false,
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

  /// The Hammer is raised: the next tile tapped is smashed.
  final bool hammerArmed;
  final LevelResult? result;

  bool get blastReady =>
      game.status == GameStatus.playing &&
      game.blastCharge >= GameEngine.blastCapacity;

  /// Time Attack waits for the first move before the clock runs.
  bool get clockWaiting =>
      game.level.hasClock &&
      game.moves == 0 &&
      game.continues == 0 &&
      game.status == GameStatus.playing;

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
    bool? hammerArmed,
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
    hammerArmed: hammerArmed ?? this.hammerArmed,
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
    VoiceService? voice,
    this.engine = const GameEngine(),
    this.solver = const HintSolver(),
    this.policy = const AssistPolicy(),
  }) : voice = voice ?? NoopVoiceService(),
       super(_initial(level, sessions, scores, engine, progress)) {
    clock.value = state.game.timeLeftMs ?? 0;
    _coach.reset(biggest: state.game.board.maxValue);
  }

  final GameSessionRepository sessions;
  final ScoreRepository scores;
  final ProgressCubit progress;
  final AdService ads;
  final AudioService audio;
  final HapticsService haptics;
  final VoiceService voice;
  final GameEngine engine;
  final CalloutCoach _coach = CalloutCoach();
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
    ProgressCubit progress,
  ) {
    final game =
        sessions.load(level) ??
        engine.newGame(level, assist: progress.state.needsAssist(level));
    const none = AssistQuote.free(0);
    final best = scores.best(level.difficulty);
    return GameViewState(
      game: game,
      undoQuote: none,
      hintQuote: none,
      best: best,
      // A restored lost attempt opens on its game-over card again.
      result: game.status == GameStatus.lost
          ? LevelResult(stars: 0, coinsEarned: 0, rank: null, best: best)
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
    // A fresh Time Attack waits for the first move; a resumed one runs.
    if (state.game.level.hasClock && !state.clockWaiting) _startClock();
  }

  /// Starts the Time Attack clock on the first action that changes the
  /// board.
  void _clockOnFirstMove() {
    if (state.game.level.hasClock && _ticker == null) _startClock();
  }

  void _emitQuotes([GameState? g]) {
    if (isClosed) return;
    final game = g ?? state.game;
    if (game.level.hasClock) clock.value = game.timeLeftMs ?? 0;
    final coins = progress.state.coins;
    emit(
      state.copyWith(
        game: game,
        undoQuote: policy.quoteUndo(
          usedThisLevel: game.undosUsed,
          coins: coins,
        ),
        hintQuote: policy.quoteHint(
          usedThisLevel: game.hintsUsed,
          coins: coins,
        ),
        continueQuote: coins >= Economy.continueCost
            ? const AssistQuote.coins(Economy.continueCost)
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
    _lastSecond = -1;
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

  /// A short hype line as a fresh attempt begins (called by the screen
  /// once any intro card is closed). Hard Levels and the first level of a
  /// new world always get one; other levels every other time.
  void greet() {
    final g = state.game;
    if (isClosed || g.moves > 0 || g.status != GameStatus.playing) return;
    final l = g.level;
    if (l.mode != GameMode.classic) {
      voice.say('vo_hardstart');
    } else if (l.spike) {
      voice.say('vo_hardstart');
    } else if (l.number > 1 &&
        (l.number - 1) % LevelCatalog.levelsPerWorld == 0) {
      voice.say('vo_world');
    } else if (l.number.isOdd) {
      voice.say('vo_start');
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
        _clockOnFirstMove();
        if (combo >= 2) unawaited(progress.noteCombo(combo));
        _send(
          AnimateEvents(
            events,
            scoreGained: scoreGained,
            combo: combo,
            timeBonusMs: timeBonusMs,
            board: next.board,
          ),
        );
        // Merge sound and buzz fire from [mergeLanded] when the tiles touch
        // on screen, so ears, eyes and fingers agree.
        if (mergedValue == 0) {
          audio.play(Sfx.move);
          unawaited(haptics.play(HapticCue.slide));
        }
        if (next.status == GameStatus.playing) {
          final cue = _coach.afterMove(
            mergedValue: mergedValue,
            combo: combo,
            goal: next.level.goal,
            reachGoal:
                next.level.goalKind == GoalKind.reach &&
                next.level.mode != GameMode.bigBlock,
            movesLeft: next.movesLeft,
          );
          if (cue != null) voice.say(cue);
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
        _clockOnFirstMove();
        _send(
          AnimateEvents(
            events,
            scoreGained: scoreGained,
            quickMerge: true,
            board: next.board,
          ),
        );
        audio.play(Sfx.hint);
        _emitQuotes(next);
        await _afterMove(next);
        return AssistOutcome.done;
    }
  }

  /// Fires the full Blast meter: every pair merges, the smallest tiles
  /// shatter.
  Future<AssistOutcome> blast() async {
    if (isClosed || state.paused || _busy || !state.blastReady) {
      return AssistOutcome.nothing;
    }
    final r = engine.blast(_game);
    switch (r) {
      case MoveRejected():
        audio.play(Sfx.invalid);
        unawaited(haptics.play(HapticCue.invalid));
        return AssistOutcome.nothing;
      case MoveAccepted(state: final next, :final events, :final scoreGained):
        _clockOnFirstMove();
        _send(
          AnimateEvents(
            events,
            scoreGained: scoreGained,
            quickMerge: true,
            blast: true,
            board: next.board,
          ),
        );
        audio.play(Sfx.win);
        unawaited(haptics.play(HapticCue.win));
        unawaited(progress.noteBlast());
        voice.say('vo_blast');
        _emitQuotes(next);
        await _afterMove(next);
        return AssistOutcome.done;
    }
  }

  /// Raises the Hammer. With no hammer and too few coins it offers a
  /// rewarded ad for a free one first.
  Future<AssistOutcome> armHammer() async {
    if (isClosed || _busy || state.game.status != GameStatus.playing) {
      return AssistOutcome.nothing;
    }
    if (!state.game.level.allowsRemoval || state.game.board.tiles.length < 2) {
      return AssistOutcome.nothing;
    }
    if (state.hammerArmed) {
      emit(state.copyWith(hammerArmed: false));
      return AssistOutcome.done;
    }
    if (!progress.canUseHammer) {
      _busy = true;
      try {
        final paid = await _watchAd();
        if (paid != AssistOutcome.done) return paid;
        await progress.addHammers(1);
      } finally {
        _busy = false;
      }
    }
    if (isClosed) return AssistOutcome.nothing;
    emit(state.copyWith(hammerArmed: true));
    audio.play(Sfx.tap);
    return AssistOutcome.done;
  }

  void cancelHammer() {
    if (!isClosed && state.hammerArmed) {
      emit(state.copyWith(hammerArmed: false));
    }
  }

  /// Smashes the tile at [at] with the raised Hammer.
  Future<void> smashAt(Position at) async {
    if (isClosed || !state.hammerArmed || _busy || state.paused) return;
    final r = engine.smash(_game, at);
    if (r is! MoveAccepted) {
      audio.play(Sfx.invalid);
      return;
    }
    if (!await progress.consumeHammer()) {
      cancelHammer();
      return;
    }
    if (isClosed) return;
    emit(state.copyWith(hammerArmed: false));
    _send(AnimateEvents(r.events, quickMerge: true, board: r.state.board));
    audio.play(Sfx.undo);
    unawaited(haptics.play(HapticCue.win));
    _emitQuotes(r.state);
    await _afterMove(r.state);
  }

  /// Doubles the coins of the win on screen for a rewarded ad, once.
  Future<AssistOutcome> doubleCoins() async {
    final res = state.result;
    if (res == null || res.doubled || res.coinsEarned <= 0 || _busy) {
      return AssistOutcome.nothing;
    }
    _busy = true;
    try {
      final paid = await _watchAd();
      if (paid != AssistOutcome.done) return paid;
      await progress.addCoins(res.coinsEarned);
      if (!isClosed && state.result != null) {
        emit(state.copyWith(result: res.copyWith(doubled: true)));
      }
      return AssistOutcome.done;
    } finally {
      _busy = false;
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

  /// This attempt's loss was counted for the hidden help.
  bool _lossCounted = false;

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
        // Every tile except the winning one bursts into a coin.
        final top = game.board.maxValue;
        var keptTop = false;
        final burst = <Position>[];
        for (final (p, t) in game.board.tiles) {
          if (t.value == top && !keptTop) {
            keptTop = true;
            continue;
          }
          burst.add(p);
        }
        final reward = await progress.recordWin(
          game.level,
          stars: stars,
          score: game.score,
          burstCoins: burst.length,
        );
        final rank = await _recordScore(game, won: true);
        if (isClosed) return;
        _send(CelebrateWin(burst.take(Economy.burstCoinCap).toList()));
        audio.play(Sfx.win);
        voice.say('vo_win${stars.clamp(1, 3)}');
        unawaited(haptics.play(HapticCue.win));
        emit(
          state.copyWith(
            hammerArmed: false,
            result: LevelResult(
              stars: stars,
              coinsEarned: reward.coins,
              burstCoins: reward.burstCoins,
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
        if (!_lossCounted) {
          _lossCounted = true;
          await progress.recordLoss(game.level);
        }
        _streakBeforeLoss ??= await progress.breakStreak(game.level);
        final rank = await _recordScore(game, won: false);
        if (isClosed) return;
        audio.play(Sfx.lose);
        voice.say('vo_lose');
        unawaited(haptics.play(HapticCue.lose));
        emit(
          state.copyWith(
            hammerArmed: false,
            result: LevelResult(
              stars: 0,
              coinsEarned: 0,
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
      case AssistSource.coins:
        return await progress.spendCoins(quote.remaining)
            ? AssistOutcome.done
            : _watchAd();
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
    _lossCounted = false;
    final g = engine.newGame(
      state.game.level,
      assist: progress.state.needsAssist(state.game.level),
    );
    emit(state.copyWith(paused: false, hammerArmed: false, clearResult: true));
    _coach.reset(biggest: g.board.maxValue);
    _emitQuotes(g);
    _send(SyncBoard(g.board));
    _lastSecond = -1;
    // The clock waits for the first move again.
    _ticker?.cancel();
    _ticker = null;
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
