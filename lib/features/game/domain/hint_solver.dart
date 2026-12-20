import 'board.dart';
import 'game_engine.dart';
import 'game_state.dart';
import 'level_config.dart';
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

  static const double _iceWeight = 400;

  /// Best move for the level, or null when no legal move exists.
  Move? suggestFor(GameState state) {
    final level = state.level;
    if (level.mode == GameMode.bigBlock) return suggestBigBlock(state.board);
    if (level.gravity) return suggestGravity(state);
    return suggest(
      state.board,
      goal: level.goalKind == GoalKind.reach ? level.goal : null,
      level: level,
    );
  }

  /// Gravity levels: chain reactions make a static guess useless, so play
  /// each sideways move for real (the spawn included, so this hint does
  /// peek) and keep the best result.
  Move? suggestGravity(GameState state) {
    Move? best;
    var bestScore = double.negativeInfinity;
    for (final move in engine.legalMoves(state.board, gravity: true)) {
      final r = engine.apply(state, move);
      if (r is! MoveAccepted) continue;
      final next = r.state;
      var score = evaluateBoard(next.board) + r.scoreGained * 2.0;
      if (next.status == GameStatus.won) score += 1e6;
      if (next.status == GameStatus.lost) score -= 1e6;
      if (score > bestScore) {
        bestScore = score;
        best = move;
      }
    }
    return best;
  }

  /// Big Block: nothing spawns, so the aim is fewer tiles, not a big one.
  /// Returns the first move of a [planBigBlock] solution, falling back to
  /// the move that most lowers [bigBlockPotential].
  Move? suggestBigBlock(Board board) {
    final plan = planBigBlock(board);
    if (plan != null && plan.isNotEmpty) return plan.first;
    Move? best;
    var bestScore = double.infinity;
    for (final move in engine.legalMoves(board)) {
      final score = bigBlockPotential(_simulate(board, move));
      if (score < bestScore) {
        bestScore = score;
        best = move;
      }
    }
    return best;
  }

  /// Beam search for a short Big Block solution: keeps the [width] best
  /// distinct boards (by [bigBlockPotential]) at each depth until one board
  /// has a single tile. Nothing is random, so the search is deterministic.
  /// About 40 x 40 x depth evaluations, a few milliseconds on a phone.
  List<Move>? planBigBlock(Board board, {int width = 48, int maxDepth = 120}) {
    if (board.tiles.length <= 1) return const [];
    var beam = <(Board, List<Move>)>[(board, const [])];
    final seen = <String>{_key(board)};
    for (var depth = 0; depth < maxDepth && beam.isNotEmpty; depth++) {
      final next = <(double, Board, List<Move>)>[];
      for (final (b, path) in beam) {
        for (final m in engine.legalMoves(b)) {
          final nb = _simulate(b, m);
          final key = _key(nb);
          if (!seen.add(key)) continue;
          final p = [...path, m];
          if (nb.tiles.length == 1) return p;
          next.add((bigBlockPotential(nb), nb, p));
        }
      }
      next.sort((a, b) => a.$1.compareTo(b.$1));
      beam = [for (final e in next.take(width)) (e.$2, e.$3)];
    }
    return null;
  }

  /// Compact board key: one char per cell holding log2 of its value.
  static String _key(Board b) => String.fromCharCodes([
    for (final p in b.positions) (b.tileAt(p)?.value ?? 1).bitLength,
  ]);

  /// A potential that every good Big Block move lowers: 100 per tile (a
  /// merge always wins) plus, for each tile, the slides needed to reach the
  /// nearest equal tile. Big tiles weigh a little more because they block.
  double bigBlockPotential(Board board) {
    final tiles = board.tiles.toList();
    var distance = 0.0;
    for (final (p, t) in tiles) {
      var nearest = 1 << 20;
      for (final (q, u) in tiles) {
        if (identical(t, u) || u.value != t.value) continue;
        final d = (p.row - q.row).abs() + (p.col - q.col).abs();
        if (d < nearest) nearest = d;
      }
      if (nearest != 1 << 20) distance += nearest - 1;
    }
    return tiles.length * 100 + distance;
  }

  /// Best move, or null when no legal move exists.
  Move? suggest(Board board, {int? goal, LevelConfig? level}) {
    Move? best;
    var bestScore = double.negativeInfinity;
    for (final move in engine.legalMoves(board)) {
      final score = evaluateMove(board, move, goal: goal, level: level);
      if (score > bestScore) {
        bestScore = score;
        best = move;
      }
    }
    return best;
  }

  double evaluateMove(Board board, Move move, {int? goal, LevelConfig? level}) {
    final next = _simulate(board, move);
    final target = board.tileAt(move.to);
    final mergeGain = target == null ? 0 : target.value * 2;
    var score = mergeGain * _mergeWeight + evaluateBoard(next);
    if (goal != null && next.maxValue >= goal) score += _goalWeight;
    final ice = level?.goalKind == GoalKind.clearIce;
    if (target != null) {
      if (level?.goalKind == GoalKind.makeTiles && mergeGain == level!.goal) {
        score += _goalWeight;
      }
      if (ice) score += _iceNext(board, move.to) * _iceWeight;
    }

    var followUp = 0.0;
    for (final m in engine.legalMoves(next)) {
      final t = next.tileAt(m.to);
      if (t == null) continue;
      var v = t.value * 2.0;
      if (ice) v += _iceNext(next, m.to) * _iceWeight * 0.5;
      if (v > followUp) followUp = v;
    }
    return score + followUp * _lookaheadWeight;
  }

  /// Ice cells next to [p].
  static int _iceNext(Board board, Position p) =>
      board.neighbours(p).where((n) => Wall.isIce(board.wallAt(n))).length;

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
