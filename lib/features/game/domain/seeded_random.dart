/// A tiny deterministic PRNG (xorshift32).
///
/// Unlike `dart:math` Random, its full state is a single int, so it can be
/// stored in a board snapshot and restored exactly after undo or app restart.
class SeededRandom {
  SeededRandom(int seed) : _state = _normalise(seed);

  SeededRandom.fromState(int state) : _state = _normalise(state);

  int _state;

  int get state => _state;

  static int _normalise(int seed) {
    final s = seed & 0xFFFFFFFF;
    return s == 0 ? 0x9E3779B9 : s;
  }

  int _next() {
    var x = _state;
    x ^= (x << 13) & 0xFFFFFFFF;
    x ^= x >> 17;
    x ^= (x << 5) & 0xFFFFFFFF;
    _state = x & 0xFFFFFFFF;
    return _state;
  }

  /// Returns an int in `[0, max)`.
  int nextInt(int max) {
    assert(max > 0, 'max must be positive');
    return _next() % max;
  }

  /// Returns a double in `[0, 1)`.
  double nextDouble() => _next() / 0x100000000;
}
