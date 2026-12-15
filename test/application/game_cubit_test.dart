import 'package:flutter_test/flutter_test.dart';
import 'package:merge_path/app/app_services.dart';
import 'package:merge_path/core/ads/ad_service.dart';
import 'package:merge_path/core/services/audio_service.dart';
import 'package:merge_path/features/game/application/game_cubit.dart';
import 'package:merge_path/features/game/domain/domain.dart';
import 'package:merge_path/features/levels/progress_cubit.dart';

void main() {
  late AppServices services;
  late ProgressCubit progress;

  GameCubit build(LevelConfig level) => GameCubit(
    level: level,
    sessions: services.sessions,
    scores: services.scores,
    progress: progress,
    ads: services.ads,
    audio: services.audio,
    haptics: services.haptics,
  )..attach();

  setUp(() {
    services = AppServices.test();
    progress = ProgressCubit(services.progress);
  });

  test('a move is saved and restored after "app restart"', () async {
    final level = LevelCatalog.level(Difficulty.medium, 4);
    final c = build(level);
    final m = const HintSolver().suggest(c.state.game.board)!;
    await c.move(m);
    expect(c.state.game.moves, 1);
    await c.close();

    final again = build(level);
    expect(again.state.game.moves, 1);
    expect(again.state.game.board.toValues(), isNot(isEmpty));
    await again.close();
  });

  test(
    'rejected moves emit a RejectMove command and play the invalid sfx',
    () async {
      final c = build(LevelCatalog.level(Difficulty.easy, 1));
      final cmds = <BoardCommand>[];
      final sub = c.commands.listen(cmds.add);
      final empty = c.state.game.board.emptyPositions.first;
      await c.move(Move(empty, empty + Direction.up));
      await Future<void>.delayed(Duration.zero);
      expect(cmds.whereType<RejectMove>(), isNotEmpty);
      expect(
        (services.audio as SilentAudioService).played,
        contains(Sfx.invalid),
      );
      await sub.cancel();
      await c.close();
    },
  );

  test('free undos run out, then tokens, then a rewarded ad', () async {
    final ads = services.ads as FakeAdService;
    final c = build(LevelCatalog.level(Difficulty.hard, 1));
    Future<AssistOutcome> playAndUndo() async {
      await c.move(const HintSolver().suggest(c.state.game.board)!);
      return c.undo();
    }

    for (var i = 0; i < 3; i++) {
      expect(await playAndUndo(), AssistOutcome.done);
    }
    expect(ads.rewardedShown, 0);
    expect(c.state.undoQuote.needsAd, isTrue);

    // Ad watched to the end: undo applies.
    expect(await playAndUndo(), AssistOutcome.done);
    expect(ads.rewardedShown, 1);

    // Ad closed early: nothing changes.
    ads.outcome = RewardOutcome.skipped;
    await c.move(const HintSolver().suggest(c.state.game.board)!);
    final moves = c.state.game.moves;
    expect(await c.undo(), AssistOutcome.adSkipped);
    expect(c.state.game.moves, moves);

    // Offline: no ad, nothing changes.
    ads.outcome = RewardOutcome.unavailable;
    expect(await c.undo(), AssistOutcome.adUnavailable);
    expect(c.state.game.moves, moves);

    // Tokens are spent before ads.
    await services.progress.save(progress.state.copyWith(tokens: 1));
    progress = ProgressCubit(services.progress);
    final c2 = build(LevelCatalog.level(Difficulty.hard, 1));
    expect(c2.state.undoQuote.source, AssistSource.token);
    expect(await c2.undo(), AssistOutcome.done);
    expect(progress.state.tokens, 0);
    await c.close();
    await c2.close();
  });

  test(
    'daily check-in builds a streak and resets after a missed day',
    () async {
      expect(await progress.checkInToday(DateTime(2026, 3, 1, 9)), 1);
      expect(await progress.checkInToday(DateTime(2026, 3, 1, 22)), 0);
      expect(await progress.checkInToday(DateTime(2026, 3, 2, 8)), 2);
      expect(progress.state.dayStreak, 2);
      expect(await progress.checkInToday(DateTime(2026, 3, 4, 8)), 1);
      expect(progress.state.dayStreak, 1);
      expect(progress.state.tokens, 4);
    },
  );

  test('winning records stars, tokens and a local score', () async {
    final level = LevelCatalog.level(Difficulty.easy, 1);
    final c = build(level);
    const solver = HintSolver();
    while (c.state.game.status == GameStatus.playing) {
      await c.move(solver.suggest(c.state.game.board, goal: level.goal)!);
    }
    expect(c.state.game.status, GameStatus.won);
    expect(c.state.result!.stars, 3);
    expect(progress.state.starsFor(level), 3);
    expect(progress.state.tokens, 3);
    expect(services.scores.top(Difficulty.easy), hasLength(1));
    // Next level unlocked, session cleared.
    expect(
      progress.state.isUnlocked(LevelCatalog.level(Difficulty.easy, 2)),
      isTrue,
    );
    expect(services.sessions.load(level), isNull);
    await c.close();
  });

  test('hint emits a ShowHint command with a legal move', () async {
    final c = build(LevelCatalog.level(Difficulty.medium, 1));
    final cmds = <BoardCommand>[];
    final sub = c.commands.listen(cmds.add);
    expect(await c.hint(), AssistOutcome.done);
    await Future<void>.delayed(Duration.zero);
    final m = cmds.whereType<ShowHint>().single.move;
    expect(const GameEngine().validate(c.state.game.board, m), isNull);
    expect(c.state.game.hintsUsed, 1);
    await sub.cancel();
    await c.close();
  });
}
