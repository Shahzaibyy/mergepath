import 'package:flutter_bloc/flutter_bloc.dart';

import '../economy/economy.dart';
import '../game/domain/domain.dart';
import '../rescue/rescue_catalog.dart';
import 'progress_repository.dart';

/// What a win paid.
class WinReward {
  const WinReward({
    required this.coins,
    required this.burstCoins,
    required this.firstClear,
  });

  /// Total coins credited, including [burstCoins].
  final int coins;

  /// Coins from leftover tiles bursting at the end.
  final int burstCoins;
  final bool firstClear;
}

/// Outcome of a rescue attempt.
enum RescueOutcome { saved, notEnoughCoins, locked, alreadySaved }

class ProgressCubit extends Cubit<PlayerProgress> {
  ProgressCubit(this.repository) : super(repository.load());

  final ProgressRepository repository;

  /// Clock for day-based features; tests replace it.
  DateTime Function() now = DateTime.now;

  Future<void> _save(PlayerProgress p) async {
    emit(p);
    await repository.save(p);
  }

  Future<void> selectDifficulty(Difficulty d) =>
      _save(state.copyWith(lastDifficulty: d));

  /// Today's mission log (a fresh one after midnight).
  MissionLog get _missions => state.missions.forDay(dayKey(now()));

  /// Records a win and pays coins (see [Economy.winCoins]) plus
  /// [burstCoins] from the end-of-level burst.
  ///
  /// Classic wins grow the win streak (capped at the unlock count). A
  /// streak level win pays [Economy.streakWinCoins], resets the streak and
  /// moves on to the next streak level.
  Future<WinReward> recordWin(
    LevelConfig level, {
    required int stars,
    required int score,
    int burstCoins = 0,
  }) async {
    final best = {...state.bestScores};
    if (score > (best[level.id] ?? 0)) best[level.id] = score;
    final burst = burstCoins.clamp(0, Economy.burstCoinCap);
    final missions = _missions.copyWith(wins: _missions.wins + 1);
    final losses = {...state.losses}..remove(level.id);
    if (level.mode.isStreak) {
      final coins = Economy.streakWinCoins + burst;
      await _save(
        state.copyWith(
          bestScores: best,
          coins: state.coins + coins,
          winStreak: 0,
          streakLevelsWon: state.streakLevelsWon + 1,
          missions: missions,
          losses: losses,
        ),
      );
      return WinReward(coins: coins, burstCoins: burst, firstClear: true);
    }
    final prevStars = state.starsFor(level);
    final stars0 = {...state.stars};
    if (stars > prevStars) stars0[level.id] = stars;
    final firstClear = prevStars == 0;
    final base = Economy.winCoins(
      firstClear: firstClear,
      stars: stars,
      newStars: (stars - prevStars).clamp(0, 3),
    );
    // Hard Levels pay 50% more.
    final coins = (level.spike ? (base * 3) ~/ 2 : base) + burst;
    await _save(
      state.copyWith(
        stars: stars0,
        bestScores: best,
        coins: state.coins + coins,
        winStreak: (state.winStreak + 1).clamp(0, StreakLevels.winsNeeded),
        missions: missions,
        losses: losses,
      ),
    );
    return WinReward(coins: coins, burstCoins: burst, firstClear: firstClear);
  }

  /// A classic level was lost: the win streak breaks, unless the streak
  /// level is already unlocked (it stays until played and won). Returns
  /// the streak before the loss so an Undo / Continue can give it back.
  Future<int> breakStreak(LevelConfig level) async {
    final before = state.winStreak;
    if (level.mode.isStreak || state.streakUnlocked || before == 0) {
      return before;
    }
    await _save(state.copyWith(winStreak: 0));
    return before;
  }

  /// Counts a lost attempt on [level] (for the hidden help).
  Future<void> recordLoss(LevelConfig level) => _save(
    state.copyWith(
      losses: {...state.losses, level.id: (state.losses[level.id] ?? 0) + 1},
    ),
  );

  /// Gives back a streak broken by a loss the player then undid.
  Future<void> restoreStreak(int value) async {
    if (value <= state.winStreak) return;
    await _save(
      state.copyWith(winStreak: value.clamp(0, StreakLevels.winsNeeded)),
    );
  }

  Future<void> unlockThemeWithAd(String themeId) =>
      _save(state.copyWith(unlockedThemes: {...state.unlockedThemes, themeId}));

  /// Buys a theme for [price] coins. False if the wallet is short.
  Future<bool> buyTheme(String themeId, int price) async {
    if (state.coins < price) return false;
    await _save(
      state.copyWith(
        coins: state.coins - price,
        unlockedThemes: {...state.unlockedThemes, themeId},
      ),
    );
    return true;
  }

  /// Daily check-in. Returns the coins granted today (0 if already checked
  /// in). The streak grows on consecutive days and resets after a missed
  /// day; the reward follows [Economy.dailyCalendar].
  Future<int> checkInToday([DateTime? at]) async {
    final n = at ?? now();
    final key = dayKey(n);
    if (state.lastPlayedDay == key) return 0;
    // Calendar arithmetic, not "minus 24 hours", so DST days are safe.
    final yesterday = dayKey(DateTime(n.year, n.month, n.day - 1));
    final streak = state.lastPlayedDay == yesterday ? state.dayStreak + 1 : 1;
    final bonus = Economy.dailyReward(streak);
    await _save(
      state.copyWith(
        lastPlayedDay: key,
        dayStreak: streak,
        coins: state.coins + bonus,
      ),
    );
    return bonus;
  }

  // ---- Wallet ------------------------------------------------------------

  Future<void> addCoins(int n) async {
    if (n <= 0) return;
    await _save(state.copyWith(coins: state.coins + n));
  }

  /// Spends [n] coins. Returns false (and spends nothing) if short.
  Future<bool> spendCoins(int n) async {
    if (state.coins < n) return false;
    await _save(state.copyWith(coins: state.coins - n));
    return true;
  }

  /// Free-coin ads left today.
  int get adCoinsLeft {
    final today = dayKey(now());
    final used = state.adCoinsDay == today ? state.adCoinsToday : 0;
    return (Economy.adCoinsPerDay - used).clamp(0, Economy.adCoinsPerDay);
  }

  /// Credits a watched "free coins" ad. False when today's cap is used.
  Future<bool> grantAdCoins() async {
    if (adCoinsLeft <= 0) return false;
    final today = dayKey(now());
    final used = state.adCoinsDay == today ? state.adCoinsToday : 0;
    await _save(
      state.copyWith(
        coins: state.coins + Economy.adCoins,
        adCoinsDay: today,
        adCoinsToday: used + 1,
      ),
    );
    return true;
  }

  // ---- Boosters ----------------------------------------------------------

  /// Buys [count] hammers for [price] coins.
  Future<bool> buyHammers(int count, int price) async {
    if (state.coins < price) return false;
    await _save(
      state.copyWith(
        coins: state.coins - price,
        hammers: state.hammers + count,
      ),
    );
    return true;
  }

  Future<void> addHammers(int n) =>
      _save(state.copyWith(hammers: state.hammers + n));

  /// Uses one hammer, buying it on the spot when none are owned. False if
  /// neither is possible.
  Future<bool> consumeHammer() async {
    if (state.hammers > 0) {
      await _save(state.copyWith(hammers: state.hammers - 1));
      return true;
    }
    return spendCoins(Economy.hammerCost);
  }

  bool get canUseHammer =>
      state.hammers > 0 || state.coins >= Economy.hammerCost;

  // ---- Missions ----------------------------------------------------------

  Future<void> noteCombo(int combo) async {
    final m = _missions;
    if (combo <= m.bestCombo) return;
    await _save(state.copyWith(missions: m.copyWith(bestCombo: combo)));
  }

  Future<void> noteBlast() async {
    final m = _missions;
    await _save(state.copyWith(missions: m.copyWith(blasts: m.blasts + 1)));
  }

  /// Today's missions, rolled over to a fresh day when needed.
  MissionLog get missionsToday => _missions;

  /// Claims a finished mission. Returns the coins paid (0 if not ready).
  Future<int> claimMission(Mission mission) async {
    final m = _missions;
    if (!m.canClaim(mission)) return 0;
    await _save(
      state.copyWith(
        coins: state.coins + mission.reward,
        missions: m.copyWith(claimed: {...m.claimed, mission.name}),
      ),
    );
    return mission.reward;
  }

  // ---- Rescue ------------------------------------------------------------

  Future<RescueOutcome> rescue(RescueArea area, RescueTask task) async {
    if (state.rescued.contains(task.id)) return RescueOutcome.alreadySaved;
    if (!state.areaOpen(area)) return RescueOutcome.locked;
    if (state.coins < task.cost) return RescueOutcome.notEnoughCoins;
    await _save(
      state.copyWith(
        coins: state.coins - task.cost,
        rescued: {...state.rescued, task.id},
      ),
    );
    return RescueOutcome.saved;
  }

  /// Opens an area's chest once everyone there is saved. Returns coins.
  Future<int> openChest(RescueArea area) async {
    if (!state.areaDone(area) || state.chestsOpened.contains(area.id)) {
      return 0;
    }
    await _save(
      state.copyWith(
        coins: state.coins + area.chestCoins,
        chestsOpened: {...state.chestsOpened, area.id},
      ),
    );
    return area.chestCoins;
  }

  /// For screens that only need the catalogue.
  List<RescueArea> get areas => RescueCatalog.areas;
}
