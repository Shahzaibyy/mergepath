/// Offline replacement for the "(AD)" Undo / Hint buttons in the mockups.
///
/// Each level grants a few free uses. When they run out, the player spends
/// earned tokens (awarded for stars). A Pro entitlement makes them unlimited.
class AssistPolicy {
  const AssistPolicy({this.freeUndosPerLevel = 3, this.freeHintsPerLevel = 3});

  final int freeUndosPerLevel;
  final int freeHintsPerLevel;

  /// Tokens granted for finishing a level with [stars] stars.
  int tokensForStars(int stars) => stars;

  AssistQuote quoteUndo({
    required int usedThisLevel,
    required int tokens,
    required bool isPro,
  }) => _quote(freeUndosPerLevel, usedThisLevel, tokens, isPro);

  AssistQuote quoteHint({
    required int usedThisLevel,
    required int tokens,
    required bool isPro,
  }) => _quote(freeHintsPerLevel, usedThisLevel, tokens, isPro);

  AssistQuote _quote(int free, int used, int tokens, bool isPro) {
    if (isPro) return const AssistQuote.unlimited();
    final freeLeft = (free - used).clamp(0, free);
    if (freeLeft > 0) return AssistQuote.free(freeLeft);
    if (tokens > 0) return AssistQuote.token(tokens);
    return const AssistQuote.unavailable();
  }

  /// 3 stars with no assists, 2 with up to two, otherwise 1.
  int starsFor({required int assistsUsed}) {
    if (assistsUsed == 0) return 3;
    if (assistsUsed <= 2) return 2;
    return 1;
  }
}

enum AssistSource { pro, free, token, none }

class AssistQuote {
  const AssistQuote.unlimited() : source = AssistSource.pro, remaining = -1;
  const AssistQuote.free(this.remaining) : source = AssistSource.free;
  const AssistQuote.token(this.remaining) : source = AssistSource.token;
  const AssistQuote.unavailable() : source = AssistSource.none, remaining = 0;

  final AssistSource source;

  /// Uses left from [source]; -1 means unlimited.
  final int remaining;

  bool get available => source != AssistSource.none;

  /// Short badge text replacing the "(AD)" label.
  String get badge => switch (source) {
    AssistSource.pro => 'PRO',
    AssistSource.free => 'x$remaining',
    AssistSource.token => '$remaining 🪙',
    AssistSource.none => '0',
  };
}
