import 'position.dart';
import 'tile.dart';

/// What sits on a cell besides a tile.
///
/// [rock] is a permanent wall. Ice is a wall with hit points: every merge
/// that lands orthogonally next to it chips one off, and at zero the cell
/// opens up. Encoded per cell as an int: 0 open, -1 rock, n > 0 ice with n
/// hits left.
abstract final class Wall {
  static const open = 0;
  static const rock = -1;

  static bool isIce(int w) => w > 0;
}

/// Immutable square board of nullable [Tile]s stored row-major, plus a
/// parallel layer of [Wall]s.
class Board {
  Board._(this.size, List<Tile?> cells, List<int> walls)
    : _cells = List.unmodifiable(cells),
      _walls = List.unmodifiable(walls);

  factory Board.empty(int size, {Map<int, int> walls = const {}}) => Board._(
    size,
    List<Tile?>.filled(size * size, null),
    [for (var i = 0; i < size * size; i++) walls[i] ?? Wall.open],
  );

  /// Builds a board from a grid of values (0 = empty). Handy in tests.
  /// [walls] maps cells to [Wall] codes.
  factory Board.fromValues(
    List<List<int>> rows, {
    int firstId = 1,
    Map<Position, int> walls = const {},
  }) {
    final size = rows.length;
    var id = firstId;
    final cells = <Tile?>[];
    for (final row in rows) {
      assert(row.length == size, 'Board must be square');
      for (final v in row) {
        cells.add(v == 0 ? null : Tile(id: id++, value: v));
      }
    }
    return Board._(size, cells, [
      for (var r = 0; r < size; r++)
        for (var c = 0; c < size; c++) walls[Position(r, c)] ?? Wall.open,
    ]);
  }

  final int size;
  final List<Tile?> _cells;
  final List<int> _walls;

  bool contains(Position p) =>
      p.row >= 0 && p.col >= 0 && p.row < size && p.col < size;

  Tile? tileAt(Position p) => _cells[p.row * size + p.col];

  int wallAt(Position p) => _walls[p.row * size + p.col];

  /// A rock or ice: no tile can be on it or move into it.
  bool isBlocked(Position p) => wallAt(p) != Wall.open;

  Board withTile(Position p, Tile? tile) {
    final next = List<Tile?>.of(_cells);
    next[p.row * size + p.col] = tile;
    return Board._(size, next, _walls);
  }

  Board withWall(Position p, int wall) {
    final next = List<int>.of(_walls);
    next[p.row * size + p.col] = wall;
    return Board._(size, _cells, next);
  }

  Iterable<Position> get positions sync* {
    for (var r = 0; r < size; r++) {
      for (var c = 0; c < size; c++) {
        yield Position(r, c);
      }
    }
  }

  /// Open cells without a tile.
  List<Position> get emptyPositions =>
      positions.where((p) => tileAt(p) == null && !isBlocked(p)).toList();

  Iterable<(Position, Tile)> get tiles sync* {
    for (final p in positions) {
      final t = tileAt(p);
      if (t != null) yield (p, t);
    }
  }

  /// Cells holding ice, with hits left.
  Iterable<(Position, int)> get ice sync* {
    for (final p in positions) {
      final w = wallAt(p);
      if (Wall.isIce(w)) yield (p, w);
    }
  }

  int get iceCount => ice.length;

  bool get hasWalls => _walls.any((w) => w != Wall.open);

  int get maxValue => tiles.fold(0, (m, e) => e.$2.value > m ? e.$2.value : m);

  bool get isFull => emptyPositions.isEmpty;

  /// Neighbours of [p] that are on the board.
  Iterable<Position> neighbours(Position p) sync* {
    for (final d in Direction.values) {
      final n = p + d;
      if (contains(n)) yield n;
    }
  }

  List<List<int>> toValues() => [
    for (var r = 0; r < size; r++)
      [for (var c = 0; c < size; c++) tileAt(Position(r, c))?.value ?? 0],
  ];

  Map<String, dynamic> toJson() => {
    'size': size,
    'cells': [for (final t in _cells) t?.toJson()],
    if (hasWalls) 'walls': _walls,
  };

  static Board fromJson(Map<String, dynamic> json) {
    final size = json['size'] as int;
    final raw = (json['cells'] as List).cast<Map<String, dynamic>?>();
    final walls = (json['walls'] as List?)?.cast<int>();
    return Board._(size, [
      for (final c in raw) c == null ? null : Tile.fromJson(c),
    ], walls ?? List<int>.filled(size * size, Wall.open));
  }

  @override
  String toString() => [
    for (var r = 0; r < size; r++)
      [
        for (var c = 0; c < size; c++)
          switch (wallAt(Position(r, c))) {
            Wall.rock => '   #',
            final w when Wall.isIce(w) => '  *$w',
            _ => '${tileAt(Position(r, c))?.value ?? 0}'.padLeft(4),
          },
      ].join(),
  ].join('\n');
}
