import '../../core/persistence/key_value_store.dart';
import '../economy/economy.dart';
import '../game/domain/domain.dart';
import '../rescue/rescue_catalog.dart';

/// Per-difficulty level progress, the coin wallet, boosters, rescues and
/// daily missions. All on the device.
class PlayerProgress {
  const PlayerProgress({
    this.stars = const {},
    this.bestScores = const {},
    this.coins = 0,
    this.hammers = 0,
    this.lastDifficulty = Difficulty.medium,
    this.unlockedThemes = const {},
    this.lastPlayedDay,
    this.dayStreak = 0,
    this.winStreak = 0,
    this.streakLevelsWon = 0,
    this.rescued = const {},
    this.chestsOpened = const {},
    this.missions = const MissionLog(),
    this.adCoinsDay,
    this.adCoinsToday = 0,
    this.losses = const {},
  });

  /// level id ('easy-3') -> best stars (1..3).
  final Map<String, int> stars;

  /// level id -> best score.
  final Map<String, int> bestScores;

  /// Soft currency: earned by playing, spent on helps, boosters, skins and
  /// rescues.
  final int coins;

  /// Hammers owned (smash any tile).
  final int hammers;
  final Difficulty lastDifficulty;

  /// Themes unlocked early by a rewarded ad or bought with coins.
  final Set<String> unlockedThemes;

  /// Local calendar day (yyyy-mm-dd) of the last daily check-in.
  final String? lastPlayedDay;

  /// Consecutive days played, for the daily calendar.
  final int dayStreak;

  /// Classic levels won in a row (capped at [StreakLevels.winsNeeded]).
  /// A loss resets it; reaching the cap unlocks the next streak level.
  final int winStreak;

  /// Streak levels cleared. Picks the next streak level's mode and seed.
  final int streakLevelsWon;

  /// Rescue task ids saved.
  final Set<String> rescued;

  /// Rescue areas whose completion chest was opened.
  final Set<String> chestsOpened;
  final MissionLog missions;

  /// Day and count of "free coins" ads watched, for the daily cap.
  final String? adCoinsDay;
  final int adCoinsToday;

  /// Losses in a row per level id; cleared by a win. Drives the hidden
  /// help (see [needsAssist]).
  final Map<String, int> losses;

  /// After this many losses in a row, the next attempt is quietly kinder.
  static const assistAfterLosses = 2;

  bool needsAssist(LevelConfig l) => (losses[l.id] ?? 0) >= assistAfterLosses;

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

  // ---- Rescue ------------------------------------------------------------

  bool areaOpen(RescueArea a) => totalStars >= a.starsToUnlock;

  bool areaDone(RescueArea a) => a.tasks.every((t) => rescued.contains(t.id));

  /// The next character to save: first unsaved one in the first open area
  /// that still has someone waiting. Null when everyone reachable is safe.
  (RescueArea, RescueTask)? get nextRescue {
    for (final a in RescueCatalog.areas) {
      if (!areaOpen(a)) return null;
      for (final t in a.tasks) {
        if (!rescued.contains(t.id)) return (a, t);
      }
    }
    return null;
  }

  /// The area the story is in: the next rescue's area, else the newest
  /// open area (its chest or its happy ending).
  RescueArea get currentArea {
    final next = nextRescue;
    if (next != null) return next.$1;
    return RescueCatalog.areas.lastWhere(
      areaOpen,
      orElse: () => RescueCatalog.areas.first,
    );
  }

  /// Something to do on the rescue map: an affordable rescue or a chest.
  bool get rescueReady {
    final next = nextRescue;
    if (next != null && coins >= next.$2.cost) return true;
    return RescueCatalog.areas.any(
      (a) => areaDone(a) && !chestsOpened.contains(a.id),
    );
  }

  PlayerProgress copyWith({
    Map<String, int>? stars,
    Map<String, int>? bestScores,
    int? coins,
    int? hammers,
    Difficulty? lastDifficulty,
    Set<String>? unlockedThemes,
    String? lastPlayedDay,
    int? dayStreak,
    int? winStreak,
    int? streakLevelsWon,
    Set<String>? rescued,
    Set<String>? chestsOpened,
    MissionLog? missions,
    String? adCoinsDay,
    int? adCoinsToday,
    Map<String, int>? losses,
  }) => PlayerProgress(
    stars: stars ?? this.stars,
    bestScores: bestScores ?? this.bestScores,
    coins: coins ?? this.coins,
    hammers: hammers ?? this.hammers,
    lastDifficulty: lastDifficulty ?? this.lastDifficulty,
    unlockedThemes: unlockedThemes ?? this.unlockedThemes,
    lastPlayedDay: lastPlayedDay ?? this.lastPlayedDay,
    dayStreak: dayStreak ?? this.dayStreak,
    winStreak: winStreak ?? this.winStreak,
    streakLevelsWon: streakLevelsWon ?? this.streakLevelsWon,
    rescued: rescued ?? this.rescued,
    chestsOpened: chestsOpened ?? this.chestsOpened,
    missions: missions ?? this.missions,
    adCoinsDay: adCoinsDay ?? this.adCoinsDay,
    adCoinsToday: adCoinsToday ?? this.adCoinsToday,
    losses: losses ?? this.losses,
  );

  Map<String, dynamic> toJson() => {
    'stars': stars,
    'best': bestScores,
    'coins': coins,
    'hammers': hammers,
    'last': lastDifficulty.name,
    'adThemes': unlockedThemes.toList()..sort(),
    'day': lastPlayedDay,
    'streak': dayStreak,
    'wins': winStreak,
    'streakWon': streakLevelsWon,
    'rescued': rescued.toList()..sort(),
    'chests': chestsOpened.toList()..sort(),
    'missions': missions.toJson(),
    'adCoinsDay': adCoinsDay,
    'adCoins': adCoinsToday,
    if (losses.isNotEmpty) 'losses': losses,
  };

  static PlayerProgress fromJson(Map<String, dynamic>? j) => j == null
      ? const PlayerProgress()
      : PlayerProgress(
          stars: Map<String, int>.from(j['stars'] as Map? ?? {}),
          bestScores: Map<String, int>.from(j['best'] as Map? ?? {}),
          // Saves from before coins hold Undo/Hint tokens: convert them.
          coins:
              j['coins'] as int? ??
              (j['tokens'] as int? ?? 0) * Economy.coinsPerOldToken,
          hammers: j['hammers'] as int? ?? 0,
          lastDifficulty: j['last'] == null
              ? Difficulty.medium
              : Difficulty.fromName(j['last'] as String?),
          unlockedThemes: {
            ...((j['adThemes'] as List?) ?? const []).cast<String>(),
          },
          lastPlayedDay: j['day'] as String?,
          dayStreak: j['streak'] as int? ?? 0,
          winStreak: j['wins'] as int? ?? 0,
          streakLevelsWon: j['streakWon'] as int? ?? 0,
          rescued: {...((j['rescued'] as List?) ?? const []).cast<String>()},
          chestsOpened: {
            ...((j['chests'] as List?) ?? const []).cast<String>(),
          },
          missions: MissionLog.fromJson(j['missions'] as Map<String, dynamic>?),
          adCoinsDay: j['adCoinsDay'] as String?,
          adCoinsToday: j['adCoins'] as int? ?? 0,
          losses: Map<String, int>.from(j['losses'] as Map? ?? {}),
        );
}

class ProgressRepository {
  ProgressRepository(this._store);
  static const _key = 'progress.v1';
  final KeyValueStore _store;

  PlayerProgress load() => PlayerProgress.fromJson(_store.getJson(_key));
  Future<void> save(PlayerProgress p) => _store.setJson(_key, p.toJson());
}
