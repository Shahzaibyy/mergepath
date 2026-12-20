/// Kingtile's coin economy in one place, so the numbers can be tuned (and
/// tested) without hunting through screens.
///
/// The design rule: a player who plays about 8 levels a day earns about
/// 300 coins, and the things worth buying (a rescue chapter, a dragon skin)
/// cost a few days of that. Spending stays a little below earning, so there
/// is always a next goal in sight but nobody gets stuck.
///
/// Replays pay little, so farming the easiest level is never the best way
/// to earn: new levels, new stars, streak levels, missions and the daily
/// calendar are.
abstract final class Economy {
  /// Existing players' Undo/Hint tokens become coins at this rate.
  static const coinsPerOldToken = 10;

  /// Undo or Hint once the level's free uses are gone.
  static const assistCost = 20;

  /// "+30s" or "+6 moves" after a loss.
  static const continueCost = 150;

  /// One Hammer (smash any tile).
  static const hammerCost = 60;

  /// Three Hammers.
  static const hammerPackCost = 150;
  static const hammerPackSize = 3;

  /// Coins for a win. A first clear pays 20 plus 10 per star; a replay pays
  /// 5 plus 10 for each star it adds over the best so far.
  static int winCoins({
    required bool firstClear,
    required int stars,
    required int newStars,
  }) => firstClear ? 20 + 10 * stars : 5 + 10 * newStars;

  /// Clearing a Time Attack or One Big Block streak level.
  static const streakWinCoins = 60;

  /// Leftover tiles burst into coins at the end of a win, one each, up to
  /// this many.
  static const burstCoinCap = 10;

  /// Daily login calendar, one box per consecutive day, then it repeats.
  static const dailyCalendar = [20, 30, 40, 50, 60, 80, 150];

  static int dailyReward(int dayStreak) =>
      dailyCalendar[(dayStreak - 1).clamp(0, 1 << 30) % dailyCalendar.length];

  /// "Watch an ad for free coins" in the shop.
  static const adCoins = 25;
  static const adCoinsPerDay = 5;
}

/// One of the three daily missions.
enum Mission {
  winLevels('Win 3 levels', 3, 40),
  combo('Make a x3 combo', 1, 25),
  blast('Fire the Blast', 1, 30);

  const Mission(this.title, this.target, this.reward);
  final String title;
  final int target;
  final int reward;
}

/// Today's mission counters. A new calendar day starts them from zero.
class MissionLog {
  const MissionLog({
    this.day,
    this.wins = 0,
    this.bestCombo = 0,
    this.blasts = 0,
    this.claimed = const {},
  });

  /// yyyy-mm-dd these counters belong to.
  final String? day;
  final int wins;
  final int bestCombo;
  final int blasts;
  final Set<String> claimed;

  int progressOf(Mission m) => switch (m) {
    Mission.winLevels => wins,
    Mission.combo => bestCombo >= 3 ? 1 : 0,
    Mission.blast => blasts,
  }.clamp(0, m.target);

  bool isDone(Mission m) => progressOf(m) >= m.target;
  bool isClaimed(Mission m) => claimed.contains(m.name);
  bool canClaim(Mission m) => isDone(m) && !isClaimed(m);

  /// Missions finished but not yet claimed (for the red dot).
  int get claimable => Mission.values.where(canClaim).length;

  /// Counters for [today]: unchanged if it is already today's log.
  MissionLog forDay(String today) =>
      day == today ? this : MissionLog(day: today);

  MissionLog copyWith({
    int? wins,
    int? bestCombo,
    int? blasts,
    Set<String>? claimed,
  }) => MissionLog(
    day: day,
    wins: wins ?? this.wins,
    bestCombo: bestCombo ?? this.bestCombo,
    blasts: blasts ?? this.blasts,
    claimed: claimed ?? this.claimed,
  );

  Map<String, dynamic> toJson() => {
    'day': day,
    'wins': wins,
    'combo': bestCombo,
    'blasts': blasts,
    'claimed': claimed.toList()..sort(),
  };

  static MissionLog fromJson(Map<String, dynamic>? j) => j == null
      ? const MissionLog()
      : MissionLog(
          day: j['day'] as String?,
          wins: j['wins'] as int? ?? 0,
          bestCombo: j['combo'] as int? ?? 0,
          blasts: j['blasts'] as int? ?? 0,
          claimed: {...((j['claimed'] as List?) ?? const []).cast<String>()},
        );
}

/// Local calendar day key, yyyy-mm-dd.
String dayKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';
