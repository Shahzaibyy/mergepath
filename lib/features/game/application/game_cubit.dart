import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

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
  const AnimateEvents(this.events);
  final List<BoardEvent> events;
}

/// Rebuild all tiles without animation (new game, undo, theme change).
class SyncBoard extends BoardCommand {
  const SyncBoard(this.board);
  final Board board;
}

class RejectMove extends BoardCommand {
  const RejectMove(this.from);
  final Position from;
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
    required this.isPro,
    required this.audio,
    required this.haptics,
    this.engine = const GameEngine(),
    this.solver = const HintSolver(),
    this.policy = const AssistPolicy(),
  }) : super(_initial(level, sessions, scores, engine, policy));

  final GameSessionRepository sessions;
  final ScoreRepository scores;
  final ProgressCubit progress;
  final bool Function() isPro;
  final AudioService audio;
  final HapticsService haptics;
  final GameEngine engine;
  final HintSolver solver;
  final AssistPolicy policy;

  final _commands = StreamController<BoardCommand>.broadcast();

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
    const none = AssistQuote.unavailable();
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
    _commands.add(SyncBoard(state.game.board));
  }

  void _emitQuotes([GameState? g]) {
    final game = g ?? state.game;
    emit(
      state.copyWith(
        game: game,
        undoQuote: policy.quoteUndo(
          usedThisLevel: game.undosUsed,
          tokens: progress.state.tokens,
          isPro: isPro(),
        ),
        hintQuote: policy.quoteHint(
          usedThisLevel: game.hintsUsed,
          tokens: progress.state.tokens,
          isPro: isPro(),
        ),
      ),
    );
  }

  Future<void> move(Move move) async {
    if (state.paused) return;
    final r = engine.apply(state.game, move);
    switch (r) {
      case MoveRejected():
        _commands.add(RejectMove(move.from));
        audio.play(Sfx.invalid);
        unawaited(haptics.play(HapticCue.invalid));
      case MoveAccepted(state: final next, :final events, :final mergedValue):
        _commands.add(AnimateEvents(events));
        if (mergedValue > 0) {
          audio.play(Sfx.merge);
          unawaited(
            haptics.play(
              mergedValue >= 64 ? HapticCue.bigMerge : HapticCue.merge,
            ),
          );
        } else {
          audio.play(Sfx.move);
          unawaited(haptics.play(HapticCue.move));
        }
        _emitQuotes(next);
        await _afterMove(next);
    }
  }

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

  Future<bool> _payFor(AssistQuote quote) async {
    switch (quote.source) {
      case AssistSource.pro:
      case AssistSource.free:
        return true;
      case AssistSource.token:
        return progress.spendToken();
      case AssistSource.none:
        return false;
    }
  }

  /// Returns false when no undo is available or affordable.
  Future<bool> undo() async {
    if (!state.game.canUndo || !state.undoQuote.available) return false;
    if (!await _payFor(state.undoQuote)) return false;
    final g = engine.undo(state.game)!;
    emit(state.copyWith(clearResult: true));
    _emitQuotes(g);
    _commands.add(SyncBoard(g.board));
    audio.play(Sfx.undo);
    unawaited(haptics.play(HapticCue.tap));
    await sessions.save(g);
    return true;
  }

  /// Returns the suggested move, or null if none / unaffordable.
  Future<Move?> hint() async {
    if (state.game.status != GameStatus.playing) return null;
    final m = solver.suggest(state.game.board, goal: state.game.level.goal);
    if (m == null || !state.hintQuote.available) return null;
    if (!await _payFor(state.hintQuote)) return null;
    final g = state.game.copyWith(hintsUsed: state.game.hintsUsed + 1);
    _emitQuotes(g);
    _commands.add(ShowHint(m));
    audio.play(Sfx.hint);
    await sessions.save(g);
    return m;
  }

  Future<void> restart() async {
    await sessions.clear(state.game.level.difficulty);
    final g = engine.newGame(state.game.level);
    emit(state.copyWith(paused: false, clearResult: true));
    _emitQuotes(g);
    _commands.add(SyncBoard(g.board));
  }

  void setPaused(bool paused) {
    emit(state.copyWith(paused: paused));
    paused ? audio.pauseMusic() : audio.resumeMusic();
  }

  /// Called on app lifecycle pause.
  Future<void> persistNow() async {
    if (state.game.status != GameStatus.won) await sessions.save(state.game);
  }

  /// Re-sync visuals, e.g. after a theme change.
  void resync() => _commands.add(SyncBoard(state.game.board));

  @override
  Future<void> close() async {
    await _commands.close();
    return super.close();
  }
}
