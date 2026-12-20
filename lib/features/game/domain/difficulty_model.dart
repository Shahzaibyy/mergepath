import 'dart:math' as math;

import 'game_engine.dart';
import 'game_state.dart';
import 'hint_solver.dart';
import 'level_config.dart';

/// One simulated attempt.
class PlayOut {
  const PlayOut({required this.won, required this.moves});
  final bool won;
  final int moves;
}

/// Measures difficulty by playing, not by guessing.
///
/// A "human-like" player is the hint solver with noise: with probability
/// [epsilon] it makes a random legal move instead of the best one. Playing
/// a level many times with different noise gives an estimated win rate,
/// the number the sawtooth curve is tuned against (most levels 75-90%,
/// Hard Levels about half).
class DifficultyModel {
  const DifficultyModel({
    this.engine = const GameEngine(),
    this.solver = const HintSolver(),
  });

  final GameEngine engine;
  final HintSolver solver;

  PlayOut play(
    LevelConfig level, {
    double epsilon = 0,
    math.Random? rng,
    bool assist = false,
    int maxMoves = 3000,
  }) {
    var s = engine.newGame(level, assist: assist);
    while (s.status == GameStatus.playing && s.moves < maxMoves) {
      final legal = engine.legalMoves(s.board, gravity: level.gravity);
      if (legal.isEmpty) break;
      final noisy = rng != null && rng.nextDouble() < epsilon;
      final m = noisy ? legal[rng.nextInt(legal.length)] : solver.suggestFor(s);
      if (m == null) break;
      final r = engine.apply(s, m);
      if (r is! MoveAccepted) break;
      s = r.state;
    }
    return PlayOut(won: s.status == GameStatus.won, moves: s.moves);
  }

  /// Moves the plain solver needs with no move limit (null if it loses).
  int? solverMoves(LevelConfig level) {
    final r = play(level.withMoveLimit(0));
    return r.won ? r.moves : null;
  }

  /// Share of [runs] noisy attempts won.
  double winRate(
    LevelConfig level, {
    int runs = 100,
    double epsilon = 0.15,
    bool assist = false,
    int seed = 1,
  }) {
    final rng = math.Random(seed);
    var wins = 0;
    for (var i = 0; i < runs; i++) {
      if (play(level, epsilon: epsilon, rng: rng, assist: assist).won) wins++;
    }
    return wins / runs;
  }
}
