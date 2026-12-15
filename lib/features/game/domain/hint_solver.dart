import 'board.dart';
import 'game_engine.dart';
import 'move.dart';
import 'position.dart';
import 'tile.dart';

/// A fast on-device heuristic that suggests the next move.
///
/// It does not peek at the random spawn. For each legal move it scores the
/// resulting board (without spawn) and adds the best follow-up merge value
/// (a 2-ply greedy look-ahead). Runs in well under a millisecond on 5x5.
class HintSolver {
  const HintSolver({this.engine = const GameEngine()});

  final GameEngine engine;

  static const double _mergeWeight = 1.0;
  static const double _emptyWeight = 2.5;
  static const double _pairWeight = 3.0;
  static const double _cornerWeight = 0.5;
  static const double _lookaheadWeight = 0.6;
  static const double _goalWeight = 1000;

  /// Best move, or null when no legal move exists.
  Move? suggest(Board board, {int? goal}) {
    Move? best;
    var bestScore = double.negativeInfinity;
    for (final move in engine.legalMoves(board)) {
      final score = evaluateMove(board, move, goal: goal);
      if (score > bestScore) {
        bestScore = score;
        best = move;
      }
    }
    return best;
  }

  double evaluateMove(Board board, Move move, {int? goal}) {
    final next = _simulate(board, move);
    final target = board.tileAt(move.to);
    final mergeGain = target == null ? 0 : target.value * 2;
    var score = mergeGain * _mergeWeight + evaluateBoard(next);
    if (goal != null && next.maxValue >= goal) score += _goalWeight;

    var followUp = 0;
    for (final m in engine.legalMoves(next)) {
      final t = next.tileAt(m.to);
      if (t != null && t.value * 2 > followUp) followUp = t.value * 2;
    }
    return score + followUp * _lookaheadWeight;
  }

  /// Static board evaluation: more space, more merge pairs, and big tiles
  /// near a corner are better.
  double evaluateBoard(Board board) {
    var pairs = 0;
    for (final (p, t) in board.tiles) {
      for (final d in const [Direction.right, Direction.down]) {
        final n = p + d;
        if (board.contains(n) && board.tileAt(n)?.value == t.value) pairs++;
      }
    }
    final maxV = board.maxValue;
    var corner = 0.0;
    final last = board.size - 1;
    for (final c in [
      const Position(0, 0),
      Position(0, last),
      Position(last, 0),
      Position(last, last),
    ]) {
      if (board.tileAt(c)?.value == maxV) corner = maxV.toDouble();
    }
    return board.emptyPositions.length * _emptyWeight +
        pairs * _pairWeight +
        corner * _cornerWeight;
  }

  Board _simulate(Board board, Move move) {
    final source = board.tileAt(move.from)!;
    final target = board.tileAt(move.to);
    final placed = target == null
        ? source
        : Tile(id: target.id, value: target.value * 2);
    return board.withTile(move.from, null).withTile(move.to, placed);
  }
}
