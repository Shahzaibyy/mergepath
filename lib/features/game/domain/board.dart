import 'position.dart';
import 'tile.dart';

/// Immutable square board of nullable [Tile]s stored row-major.
class Board {
  Board._(this.size, List<Tile?> cells) : _cells = List.unmodifiable(cells);

  factory Board.empty(int size) =>
      Board._(size, List<Tile?>.filled(size * size, null));

  /// Builds a board from a grid of values (0 = empty). Handy in tests.
  factory Board.fromValues(List<List<int>> rows, {int firstId = 1}) {
    final size = rows.length;
    var id = firstId;
    final cells = <Tile?>[];
    for (final row in rows) {
      assert(row.length == size, 'Board must be square');
      for (final v in row) {
        cells.add(v == 0 ? null : Tile(id: id++, value: v));
      }
    }
    return Board._(size, cells);
  }

  final int size;
  final List<Tile?> _cells;

  bool contains(Position p) =>
      p.row >= 0 && p.col >= 0 && p.row < size && p.col < size;

  Tile? tileAt(Position p) => _cells[p.row * size + p.col];

  Board withTile(Position p, Tile? tile) {
    final next = List<Tile?>.of(_cells);
    next[p.row * size + p.col] = tile;
    return Board._(size, next);
  }

  Iterable<Position> get positions sync* {
    for (var r = 0; r < size; r++) {
      for (var c = 0; c < size; c++) {
        yield Position(r, c);
      }
    }
  }

  List<Position> get emptyPositions =>
      positions.where((p) => tileAt(p) == null).toList();

  Iterable<(Position, Tile)> get tiles sync* {
    for (final p in positions) {
      final t = tileAt(p);
      if (t != null) yield (p, t);
    }
  }

  int get maxValue => tiles.fold(0, (m, e) => e.$2.value > m ? e.$2.value : m);

  bool get isFull => _cells.every((t) => t != null);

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
  };

  static Board fromJson(Map<String, dynamic> json) {
    final size = json['size'] as int;
    final raw = (json['cells'] as List).cast<Map<String, dynamic>?>();
    return Board._(size, [
      for (final c in raw) c == null ? null : Tile.fromJson(c),
    ]);
  }

  @override
  String toString() =>
      toValues().map((r) => r.map((v) => '$v'.padLeft(4)).join()).join('\n');
}
