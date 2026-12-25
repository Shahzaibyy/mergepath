/// What the voice says, and the matching words on screen.
///
/// Rules (the player should feel praised, not narrated):
/// - combos always get their word, shown and spoken together;
/// - otherwise only real progress speaks: the first time the board is one
///   merge from the goal, or a new biggest tile, at most every few seconds;
/// - move warnings at 5 and 1 left; a line for every win and loss;
/// - a short hype line when some levels start.
library;

/// Word shown with a combo ("GENIUS! x3"); the voice says the same word.
String comboWord(int combo) => switch (combo) {
  < 2 => '',
  2 => 'NICE!',
  3 => 'GENIUS!',
  4 => 'BRILLIANT!',
  5 => 'MASTERMIND!',
  _ => 'UNSTOPPABLE!',
};

/// Voice cue for [combo] (2 and up).
String comboCue(int combo) => 'vo_combo_${combo.clamp(2, 6)}';

/// Tracks one attempt and decides which line (if any) a move earns.
class CalloutCoach {
  CalloutCoach({DateTime Function()? clock}) : _now = clock ?? DateTime.now;

  final DateTime Function() _now;
  int _biggest = 0;
  bool _saidClose = false;
  DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);

  /// Minimum gap between "smart move" lines.
  static const smartGap = Duration(seconds: 7);

  /// Forget the attempt (new level, restart).
  void reset({int biggest = 0}) {
    _biggest = biggest;
    _saidClose = false;
  }

  /// The cue for an accepted move, or null to stay quiet.
  ///
  /// [mergedValue] is the biggest tile this move made (0 = a plain slide),
  /// [goal] the goal tile, [reachGoal] whether the level is won by making
  /// it, [movesLeft] the budget left after the move (null = no budget).
  String? afterMove({
    required int mergedValue,
    required int combo,
    required int goal,
    required bool reachGoal,
    int? movesLeft,
  }) {
    String? cue;
    if (combo >= 2) {
      cue = comboCue(combo);
    } else if (mergedValue > 0) {
      if (reachGoal && !_saidClose && mergedValue * 2 == goal) {
        _saidClose = true;
        cue = 'vo_close';
      } else if (mergedValue > _biggest &&
          mergedValue * 8 >= goal &&
          _now().difference(_last) >= smartGap) {
        cue = 'vo_smart';
      }
    }
    if (mergedValue > _biggest) _biggest = mergedValue;
    // A budget warning matters more than praise.
    if (movesLeft == 5) cue = 'vo_moves5';
    if (movesLeft == 1) cue = 'vo_lastmove';
    if (cue != null) _last = _now();
    return cue;
  }
}
