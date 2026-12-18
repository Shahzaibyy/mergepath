import 'package:flutter_bloc/flutter_bloc.dart';

import '../game/domain/domain.dart';
import 'progress_repository.dart';

class ProgressCubit extends Cubit<PlayerProgress> {
  ProgressCubit(this.repository, {this.policy = const AssistPolicy()})
    : super(repository.load());

  final ProgressRepository repository;
  final AssistPolicy policy;

  Future<void> _save(PlayerProgress p) async {
    emit(p);
    await repository.save(p);
  }

  Future<void> selectDifficulty(Difficulty d) =>
      _save(state.copyWith(lastDifficulty: d));

  /// Records a win. Returns the number of tokens earned.
  ///
  /// Classic wins grow the win streak (capped at the unlock count). A
  /// streak level win pays [StreakLevels.rewardTokens], resets the streak
  /// and moves on to the next streak level.
  Future<int> recordWin(
    LevelConfig level, {
    required int stars,
    required int score,
  }) async {
    final best = {...state.bestScores};
    if (score > (best[level.id] ?? 0)) best[level.id] = score;
    if (level.mode.isStreak) {
      const earned = StreakLevels.rewardTokens;
      await _save(
        state.copyWith(
          bestScores: best,
          tokens: state.tokens + earned,
          winStreak: 0,
          streakLevelsWon: state.streakLevelsWon + 1,
        ),
      );
      return earned;
    }
    final prevStars = state.starsFor(level);
    final stars0 = {...state.stars};
    if (stars > prevStars) stars0[level.id] = stars;
    // Only newly earned stars give tokens, so replays can't farm them.
    final earned = policy.tokensForStars((stars - prevStars).clamp(0, 3));
    await _save(
      state.copyWith(
        stars: stars0,
        bestScores: best,
        tokens: state.tokens + earned,
        winStreak: (state.winStreak + 1).clamp(0, StreakLevels.winsNeeded),
      ),
    );
    return earned;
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

  /// Gives back a streak broken by a loss the player then undid.
  Future<void> restoreStreak(int value) async {
    if (value <= state.winStreak) return;
    await _save(
      state.copyWith(winStreak: value.clamp(0, StreakLevels.winsNeeded)),
    );
  }

  Future<void> unlockThemeWithAd(String themeId) => _save(
    state.copyWith(adUnlockedThemes: {...state.adUnlockedThemes, themeId}),
  );

  static String _day(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// Daily check-in. Returns the tokens granted today (0 if already
  /// checked in). The streak grows on consecutive days and resets after a
  /// missed day; the bonus is the streak length, capped at 5 tokens.
  Future<int> checkInToday([DateTime? now]) async {
    final n = now ?? DateTime.now();
    final key = _day(n);
    if (state.lastPlayedDay == key) return 0;
    // Calendar arithmetic, not "minus 24 hours", so DST days are safe.
    final yesterday = _day(DateTime(n.year, n.month, n.day - 1));
    final streak = state.lastPlayedDay == yesterday ? state.dayStreak + 1 : 1;
    final bonus = streak.clamp(1, 5);
    await _save(
      state.copyWith(
        lastPlayedDay: key,
        dayStreak: streak,
        tokens: state.tokens + bonus,
      ),
    );
    return bonus;
  }

  /// Spends one token. Returns false if the wallet is empty.
  Future<bool> spendToken() async {
    if (state.tokens <= 0) return false;
    await _save(state.copyWith(tokens: state.tokens - 1));
    return true;
  }
}
