import '../../core/persistence/key_value_store.dart';
import '../game/domain/domain.dart';

/// Per-difficulty level progress plus the offline token wallet.
class PlayerProgress {
  const PlayerProgress({
    this.stars = const {},
    this.bestScores = const {},
    this.tokens = 0,
    this.lastDifficulty = Difficulty.medium,
    this.adUnlockedThemes = const {},
    this.lastPlayedDay,
    this.dayStreak = 0,
    this.winStreak = 0,
    this.streakLevelsWon = 0,
  });

  /// level id ('easy-3') -> best stars (1..3).
  final Map<String, int> stars;

  /// level id -> best score.
  final Map<String, int> bestScores;

  /// Earned Undo / Hint tokens.
  final int tokens;
  final Difficulty lastDifficulty;

  /// Themes unlocked early by watching a rewarded ad.
  final Set<String> adUnlockedThemes;

  /// Local calendar day (yyyy-mm-dd) of the last daily check-in.
  final String? lastPlayedDay;

  /// Consecutive days played, for the daily streak bonus.
  final int dayStreak;

  /// Classic levels won in a row (capped at [StreakLevels.winsNeeded]).
  /// A loss resets it; reaching the cap unlocks the next streak level.
  final int winStreak;

  /// Streak levels cleared. Picks the next streak level's mode and seed.
  final int streakLevelsWon;

  bool get streakUnlocked => winStreak >= StreakLevels.winsNeeded;

  LevelConfig get nextStreakLevel => StreakLevels.forIndex(streakLevelsWon);

  GameMode get nextStreakMode => StreakLevels.modeFor(streakLevelsWon);

  int starsFor(LevelConfig l) => stars[l.id] ?? 0;
  bool isCompleted(LevelConfig l) => starsFor(l) > 0;

  /// Level 1 is always open; each next level opens when the previous is done.
  bool isUnlocked(LevelConfig l) =>
      l.number == 1 ||
      isCompleted(LevelCatalog.level(l.difficulty, l.number - 1));

  /// The first unlocked, uncompleted level (or the last one).
  LevelConfig currentLevel(Difficulty d) =>
      LevelCatalog.levelsFor(d).firstWhere(
        (l) => !isCompleted(l),
        orElse: () => LevelCatalog.level(d, LevelCatalog.levelsPerDifficulty),
      );

  int get totalStars => stars.values.fold(0, (a, b) => a + b);

  int starsIn(Difficulty d) =>
      LevelCatalog.levelsFor(d).fold(0, (sum, l) => sum + starsFor(l));

  int get bestScoreOverall =>
      bestScores.values.fold(0, (m, s) => s > m ? s : m);

  PlayerProgress copyWith({
    Map<String, int>? stars,
    Map<String, int>? bestScores,
    int? tokens,
    Difficulty? lastDifficulty,
    Set<String>? adUnlockedThemes,
    String? lastPlayedDay,
    int? dayStreak,
    int? winStreak,
    int? streakLevelsWon,
  }) => PlayerProgress(
    stars: stars ?? this.stars,
    bestScores: bestScores ?? this.bestScores,
    tokens: tokens ?? this.tokens,
    lastDifficulty: lastDifficulty ?? this.lastDifficulty,
    adUnlockedThemes: adUnlockedThemes ?? this.adUnlockedThemes,
    lastPlayedDay: lastPlayedDay ?? this.lastPlayedDay,
    dayStreak: dayStreak ?? this.dayStreak,
    winStreak: winStreak ?? this.winStreak,
    streakLevelsWon: streakLevelsWon ?? this.streakLevelsWon,
  );

  Map<String, dynamic> toJson() => {
    'stars': stars,
    'best': bestScores,
    'tokens': tokens,
    'last': lastDifficulty.name,
    'adThemes': adUnlockedThemes.toList()..sort(),
    'day': lastPlayedDay,
    'streak': dayStreak,
    'wins': winStreak,
    'streakWon': streakLevelsWon,
  };

  static PlayerProgress fromJson(Map<String, dynamic>? j) => j == null
      ? const PlayerProgress()
      : PlayerProgress(
          stars: Map<String, int>.from(j['stars'] as Map? ?? {}),
          bestScores: Map<String, int>.from(j['best'] as Map? ?? {}),
          tokens: j['tokens'] as int? ?? 0,
          lastDifficulty: j['last'] == null
              ? Difficulty.medium
              : Difficulty.fromName(j['last'] as String?),
          adUnlockedThemes: {
            ...((j['adThemes'] as List?) ?? const []).cast<String>(),
          },
          lastPlayedDay: j['day'] as String?,
          dayStreak: j['streak'] as int? ?? 0,
          winStreak: j['wins'] as int? ?? 0,
          streakLevelsWon: j['streakWon'] as int? ?? 0,
        );
}

class ProgressRepository {
  ProgressRepository(this._store);
  static const _key = 'progress.v1';
  final KeyValueStore _store;

  PlayerProgress load() => PlayerProgress.fromJson(_store.getJson(_key));
  Future<void> save(PlayerProgress p) => _store.setJson(_key, p.toJson());
}
