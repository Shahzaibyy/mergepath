/// An immutable tile. [id] is stable across moves so the presentation layer
/// can animate the same visual tile from one cell to another.
class Tile {
  const Tile({required this.id, required this.value});

  final int id;
  final int value;

  Tile copyWith({int? value}) => Tile(id: id, value: value ?? this.value);

  Map<String, int> toJson() => {'id': id, 'v': value};

  static Tile fromJson(Map<String, dynamic> json) =>
      Tile(id: json['id'] as int, value: json['v'] as int);

  @override
  bool operator ==(Object other) =>
      other is Tile && other.id == id && other.value == value;

  @override
  int get hashCode => Object.hash(id, value);

  @override
  String toString() => 'Tile#$id($value)';
}
