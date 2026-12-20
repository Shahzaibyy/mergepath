/// Rules for the Undo / Hint buttons and for stars.
///
/// Each level grants a few free uses. When they run out the player pays
/// [cost] coins, and when the wallet is short they can watch a short
/// rewarded ad instead.
class AssistPolicy {
  const AssistPolicy({
    this.freeUndosPerLevel = 3,
    this.freeHintsPerLevel = 3,
    this.cost = 20,
  });

  final int freeUndosPerLevel;
  final int freeHintsPerLevel;

  /// Coins per Undo or Hint after the free ones.
  final int cost;

  AssistQuote quoteUndo({required int usedThisLevel, required int coins}) =>
      _quote(freeUndosPerLevel, usedThisLevel, coins);

  AssistQuote quoteHint({required int usedThisLevel, required int coins}) =>
      _quote(freeHintsPerLevel, usedThisLevel, coins);

  AssistQuote _quote(int free, int used, int coins) {
    final freeLeft = (free - used).clamp(0, free);
    if (freeLeft > 0) return AssistQuote.free(freeLeft);
    if (coins >= cost) return AssistQuote.coins(cost);
    return const AssistQuote.ad();
  }

  /// Stars measure efficiency, not whether help was used: 3 at or under
  /// [par] moves, 2 within 1.5x par, otherwise 1. Undo (it rewinds the move
  /// count), Hint and Quick Merge (one move for many merges) can all help.
  int starsFor({required int moves, required int par}) {
    if (moves <= par) return 3;
    if (moves * 2 <= par * 3) return 2;
    return 1;
  }
}

enum AssistSource { free, coins, ad }

class AssistQuote {
  const AssistQuote.free(this.remaining) : source = AssistSource.free;

  /// Paid with [remaining] coins.
  const AssistQuote.coins(this.remaining) : source = AssistSource.coins;
  const AssistQuote.ad() : source = AssistSource.ad, remaining = 0;

  final AssistSource source;

  /// Free uses left, or the coin price (0 for ads, which never run out).
  final int remaining;

  bool get needsAd => source == AssistSource.ad;

  /// Short badge text on the button.
  String get badge => switch (source) {
    AssistSource.free => 'x$remaining',
    AssistSource.coins => '$remaining 🪙',
    AssistSource.ad => '▶ AD',
  };
}
