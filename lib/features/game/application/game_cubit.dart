import 'dart:async';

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
  const AnimateEvents(this.events, {this.scoreGained = 0, this.combo = 0});
  final List<BoardEvent> events;

  /// Points earned, shown as a floating "+N" where the merge lands.
  final int scoreGained;

  /// Merge streak, shown as "COMBO xN" from 2 upwards.
  final int combo;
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

/// Outcome of pressing Undo or Hint.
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
  });
  final int stars;
  final int tokensEarned;
  final int? rank;
  final int best;
}

class GameViewState {
  const GameViewState({
    required this.game,
    required this.undoQuote,
    required this.hintQuote,
    required this.best,
    this.paused = false,
    this.result,
  });

  final GameState game;
  final AssistQuote undoQuote;
  final AssistQuote hintQuote;
  final int best;
  final bool paused;
  final LevelResult? result;

  GameViewState copyWith({
    GameState? game,
    AssistQuote? undoQuote,
    AssistQuote? hintQuote,
    int? best,
    bool? paused,
    LevelResult? result,
    bool clearResult = false,
  }) => GameViewState(
    game: game ?? this.game,
    undoQuote: undoQuote ?? this.undoQuote,
    hintQuote: hintQuote ?? this.hintQuote,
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
  }) : super(_initial(level, sessions, scores, engine, policy));

  final GameSessionRepository sessions;
  final ScoreRepository scores;
  final ProgressCubit progress;
  final AdService ads;
  final AudioService audio;
  final HapticsService haptics;
  final GameEngine engine;
  final HintSolver solver;
  final AssistPolicy policy;

  final _commands = StreamController<BoardCommand>.broadcast();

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
    return GameViewState(
      game: game,
      undoQuote: none,
      hintQuote: none,
      best: scores.best(level.difficulty),
    );
  }

  /// Call once after the Flame board is mounted.
  void attach() {
    _emitQuotes();
    _send(SyncBoard(state.game.board));
  }

  void _emitQuotes([GameState? g]) {
    if (isClosed) return;
    final game = g ?? state.game;
    emit(
      state.copyWith(
        game: game,
        undoQuote: policy.quoteUndo(
          usedThisLevel: game.undosUsed,
          tokens: progress.state.tokens,
        ),
        hintQuote: policy.quoteHint(
          usedThisLevel: game.hintsUsed,
          tokens: progress.state.tokens,
        ),
      ),
    );
  }

  Future<void> move(Move move) async {
    if (isClosed || state.paused || _busy) return;
    final r = engine.apply(state.game, move);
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
      ):
        _send(AnimateEvents(events, scoreGained: scoreGained, combo: combo));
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

  /// Called by the board when a merging tile visibly lands.
  void mergeLanded(int value, int combo) {
    audio.play(Sfx.merge);
    unawaited(haptics.merge(value, combo: combo));
  }

  /// Drag feedback from the board (pick up, halfway detent, blocked).
  void dragCue(HapticCue cue) => unawaited(haptics.play(cue));

  Future<void> _afterMove(GameState game) async {
    switch (game.status) {
      case GameStatus.playing:
        await sessions.save(game);
      case GameStatus.won:
        await sessions.clear(game.level.difficulty);
        final stars = policy.starsFor(assistsUsed: game.assistsUsed);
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
            ),
            best: scores.best(game.level.difficulty),
          ),
        );
      case GameStatus.lost:
        // Keep the session so "Undo & continue" works after a restart.
        await sessions.save(game);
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
            ),
            best: scores.best(game.level.difficulty),
          ),
        );
    }
  }

  Future<int?> _recordScore(GameState g, {required bool won}) => scores.add(
    g.level.difficulty,
    ScoreEntry(
      score: g.score,
      level: g.level.number,
      maxTile: g.board.maxValue,
      won: won,
      at: DateTime.now(),
    ),
  );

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
    _busy = true;
    try {
      final paid = await _payFor(state.undoQuote);
      if (paid != AssistOutcome.done) return paid;
      if (isClosed || !state.game.canUndo) return AssistOutcome.nothing;
      _applyUndo();
      return AssistOutcome.done;
    } finally {
      _busy = false;
    }
  }

  void _applyUndo() {
    final g = engine.undo(state.game)!;
    emit(state.copyWith(clearResult: true));
    _emitQuotes(g);
    _send(SyncBoard(g.board));
    audio.play(Sfx.undo);
    unawaited(haptics.play(HapticCue.tap));
    unawaited(sessions.save(g));
  }

  /// Shows a suggested move, paying like [undo].
  Future<AssistOutcome> hint() async {
    if (state.game.status != GameStatus.playing || _busy) {
      return AssistOutcome.nothing;
    }
    final m = solver.suggest(state.game.board, goal: state.game.level.goal);
    if (m == null) return AssistOutcome.nothing;
    _busy = true;
    try {
      final paid = await _payFor(state.hintQuote);
      if (paid != AssistOutcome.done) return paid;
      if (isClosed) return AssistOutcome.nothing;
      final g = state.game.copyWith(hintsUsed: state.game.hintsUsed + 1);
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
    await sessions.clear(state.game.level.difficulty);
    if (isClosed) return;
    final g = engine.newGame(state.game.level);
    emit(state.copyWith(paused: false, clearResult: true));
    _emitQuotes(g);
    _send(SyncBoard(g.board));
  }

  void setPaused(bool paused) {
    if (isClosed) return;
    emit(state.copyWith(paused: paused));
    paused ? audio.pauseMusic() : audio.resumeMusic();
  }

  /// Called on app lifecycle pause.
  Future<void> persistNow() async {
    if (state.game.status != GameStatus.won) await sessions.save(state.game);
  }

  /// Re-sync visuals, e.g. after a theme change.
  void resync() => _send(SyncBoard(state.game.board));

  @override
  Future<void> close() async {
    await _commands.close();
    return super.close();
  }
}
