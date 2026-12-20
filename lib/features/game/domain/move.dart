import 'position.dart';

/// A drag of the tile at [from] onto the orthogonally adjacent cell [to].
class Move {
  const Move(this.from, this.to);

  factory Move.inDirection(Position from, Direction d) => Move(from, from + d);

  final Position from;
  final Position to;

  /// The direction from [from] to [to], or null if they are not adjacent.
  Direction? get direction {
    for (final d in Direction.values) {
      if (from + d == to) return d;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {'f': from.toJson(), 't': to.toJson()};

  static Move fromJson(Map<String, dynamic> json) => Move(
    Position.fromJson(json['f'] as Map<String, dynamic>),
    Position.fromJson(json['t'] as Map<String, dynamic>),
  );

  @override
  bool operator ==(Object other) =>
      other is Move && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);

  @override
  String toString() => 'Move($from -> $to)';
}

/// Board change events the presentation layer animates, in order.
sealed class BoardEvent {
  const BoardEvent();
}

/// A tile slid into an empty neighbouring cell.
class TileMoved extends BoardEvent {
  const TileMoved({required this.tileId, required this.from, required this.to});
  final int tileId;
  final Position from;
  final Position to;
}

/// [consumedId] slid onto [survivorId] at [at]; survivor now shows [newValue].
class TilesMerged extends BoardEvent {
  const TilesMerged({
    required this.consumedId,
    required this.survivorId,
    required this.from,
    required this.at,
    required this.newValue,
    this.points = 0,
  });
  final int consumedId;
  final int survivorId;
  final Position from;
  final Position at;
  final int newValue;

  /// Score this merge earned (shown as "+N" where it lands).
  final int points;
}

/// A new tile appeared.
class TileSpawned extends BoardEvent {
  const TileSpawned({
    required this.tileId,
    required this.at,
    required this.value,
  });
  final int tileId;
  final Position at;
  final int value;
}

/// A tile was destroyed by the Blast or the Hammer.
class TileRemoved extends BoardEvent {
  const TileRemoved({required this.tileId, required this.at});
  final int tileId;
  final Position at;
}

/// A merge chipped the ice at [at]; [hitsLeft] 0 means it broke.
class IceCracked extends BoardEvent {
  const IceCracked({required this.at, required this.hitsLeft});
  final Position at;
  final int hitsLeft;
}

/// Gravity levels: everything before this lands before the next wave of
/// falls and chain merges starts.
class CascadeStep extends BoardEvent {
  const CascadeStep();
}

/// Why a move was rejected.
enum MoveRejection {
  notAdjacent,
  outOfBounds,
  emptySource,
  valueMismatch,
  gameOver,

  /// Quick Merge with no matching neighbours on the board.
  noPairs,

  /// Quick Merge with no uses left this level.
  noQuickMerges,

  /// Blast pressed before the meter is full.
  blastNotReady,

  /// Hammer on an empty cell, the last tile, or a One Big Block board.
  cannotSmash,

  /// Into a rock or ice.
  blocked,

  /// Up or down on a gravity board.
  sidewaysOnly,
}
