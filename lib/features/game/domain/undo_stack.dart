import 'dart:collection';

/// A bounded LIFO history. When full, the oldest entry is dropped so memory
/// and the persisted snapshot stay small.
class UndoStack<T> {
  UndoStack({this.capacity = 20, Iterable<T> initial = const []})
    : assert(capacity > 0, 'capacity must be positive') {
    for (final e in initial) {
      push(e);
    }
  }

  final int capacity;
  final ListQueue<T> _items = ListQueue<T>();

  int get length => _items.length;
  bool get isEmpty => _items.isEmpty;
  bool get isNotEmpty => _items.isNotEmpty;

  /// Oldest first.
  List<T> get items => List.unmodifiable(_items);

  void push(T item) {
    _items.addLast(item);
    while (_items.length > capacity) {
      _items.removeFirst();
    }
  }

  T? pop() => _items.isEmpty ? null : _items.removeLast();

  T? peek() => _items.isEmpty ? null : _items.last;

  void clear() => _items.clear();

  UndoStack<T> copy() => UndoStack<T>(capacity: capacity, initial: _items);
}
