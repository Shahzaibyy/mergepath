/// A cell coordinate on the board. Row-major, (0,0) is the top-left cell.
class Position {
  const Position(this.row, this.col);

  final int row;
  final int col;

  Position operator +(Direction d) => Position(row + d.dRow, col + d.dCol);

  bool isAdjacentTo(Position other) =>
      (row - other.row).abs() + (col - other.col).abs() == 1;

  Map<String, int> toJson() => {'r': row, 'c': col};

  static Position fromJson(Map<String, dynamic> json) =>
      Position(json['r'] as int, json['c'] as int);

  @override
  bool operator ==(Object other) =>
      other is Position && other.row == row && other.col == col;

  @override
  int get hashCode => Object.hash(row, col);

  @override
  String toString() => '($row,$col)';
}

/// The four orthogonal directions a tile can be dragged.
enum Direction {
  up(-1, 0),
  down(1, 0),
  left(0, -1),
  right(0, 1);

  const Direction(this.dRow, this.dCol);

  final int dRow;
  final int dCol;
}
