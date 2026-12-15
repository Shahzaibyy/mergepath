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
  Future<int> recordWin(
    LevelConfig level, {
    required int stars,
    required int score,
  }) async {
    final prevStars = state.starsFor(level);
    final stars0 = {...state.stars};
    final best = {...state.bestScores};
    if (stars > prevStars) stars0[level.id] = stars;
    if (score > (best[level.id] ?? 0)) best[level.id] = score;
    // Only newly earned stars give tokens, so replays can't farm them.
    final earned = policy.tokensForStars((stars - prevStars).clamp(0, 3));
    await _save(
      state.copyWith(
        stars: stars0,
        bestScores: best,
        tokens: state.tokens + earned,
      ),
    );
    return earned;
  }

  /// Spends one token. Returns false if the wallet is empty.
  Future<bool> spendToken() async {
    if (state.tokens <= 0) return false;
    await _save(state.copyWith(tokens: state.tokens - 1));
    return true;
  }
}
