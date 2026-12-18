/// Rules for the Undo / Hint buttons and for stars.
///
/// Each level grants a few free uses. When they run out the player spends
/// tokens earned from stars, and when those run out too they can watch a
/// short rewarded ad (the "(AD)" buttons in the mockups).
class AssistPolicy {
  const AssistPolicy({this.freeUndosPerLevel = 3, this.freeHintsPerLevel = 3});

  final int freeUndosPerLevel;
  final int freeHintsPerLevel;

  /// Tokens granted for finishing a level with [stars] stars.
  int tokensForStars(int stars) => stars;

  AssistQuote quoteUndo({required int usedThisLevel, required int tokens}) =>
      _quote(freeUndosPerLevel, usedThisLevel, tokens);

  AssistQuote quoteHint({required int usedThisLevel, required int tokens}) =>
      _quote(freeHintsPerLevel, usedThisLevel, tokens);

  AssistQuote _quote(int free, int used, int tokens) {
    final freeLeft = (free - used).clamp(0, free);
    if (freeLeft > 0) return AssistQuote.free(freeLeft);
    if (tokens > 0) return AssistQuote.token(tokens);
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

enum AssistSource { free, token, ad }

class AssistQuote {
  const AssistQuote.free(this.remaining) : source = AssistSource.free;
  const AssistQuote.token(this.remaining) : source = AssistSource.token;
  const AssistQuote.ad() : source = AssistSource.ad, remaining = 0;

  final AssistSource source;

  /// Uses left from [source] (0 for ads, which never run out).
  final int remaining;

  bool get needsAd => source == AssistSource.ad;

  /// Short badge text on the button.
  String get badge => switch (source) {
    AssistSource.free => 'x$remaining',
    AssistSource.token => '$remaining 🪙',
    AssistSource.ad => '▶ AD',
  };
}
