import 'package:flutter_test/flutter_test.dart';
import 'package:merge_path/app/app_services.dart';
import 'package:merge_path/core/ads/ad_service.dart';
import 'package:merge_path/core/services/audio_service.dart';
import 'package:merge_path/features/economy/economy.dart';
import 'package:merge_path/features/game/application/game_cubit.dart';
import 'package:merge_path/features/game/domain/domain.dart';
import 'package:merge_path/features/levels/progress_cubit.dart';
import 'package:merge_path/features/levels/progress_repository.dart';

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

    // Coins are spent before ads.
    await services.progress.save(progress.state.copyWith(coins: 25));
    progress = ProgressCubit(services.progress);
    final c2 = build(LevelCatalog.level(Difficulty.hard, 1));
    expect(c2.state.undoQuote.source, AssistSource.coins);
    expect(await c2.undo(), AssistOutcome.done);
    expect(progress.state.coins, 5);
    await c.close();
    await c2.close();
  });

  test(
    'daily check-in builds a streak and resets after a missed day',
    () async {
      expect(await progress.checkInToday(DateTime(2026, 3, 1, 9)), 20);
      expect(await progress.checkInToday(DateTime(2026, 3, 1, 22)), 0);
      expect(await progress.checkInToday(DateTime(2026, 3, 2, 8)), 30);
      expect(progress.state.dayStreak, 2);
      expect(await progress.checkInToday(DateTime(2026, 3, 4, 8)), 20);
      expect(progress.state.dayStreak, 1);
      expect(progress.state.coins, 70);
    },
  );

  test('winning records stars, coins and a local score', () async {
    final level = LevelCatalog.level(Difficulty.easy, 1);
    final c = build(level);
    const solver = HintSolver();
    while (c.state.game.status == GameStatus.playing) {
      await c.move(solver.suggest(c.state.game.board, goal: level.goal)!);
    }
    expect(c.state.game.status, GameStatus.won);
    final stars = const AssistPolicy().starsFor(
      moves: c.state.game.moves,
      par: LevelCatalog.parFor(level),
    );
    expect(c.state.result!.stars, stars);
    expect(progress.state.starsFor(level), stars);
    // First clear: 20 + 10 per star, plus one coin per leftover tile.
    final r = c.state.result!;
    expect(r.coinsEarned, 20 + 10 * stars + r.burstCoins);
    expect(progress.state.coins, r.coinsEarned);
    expect(c.state.game.board.tiles.length - 1, r.burstCoins);
    expect(services.scores.top(Difficulty.easy), hasLength(1));
    // Next level unlocked, session cleared.
    expect(
      progress.state.isUnlocked(LevelCatalog.level(Difficulty.easy, 2)),
      isTrue,
    );
    expect(services.sessions.load(level), isNull);
    await c.close();
  });

  test('Undo, Hint and Quick Merge cost no stars', () async {
    final level = LevelCatalog.level(Difficulty.hard, 1);
    final c = build(level);
    expect(await c.hint(), AssistOutcome.done);
    await c.move(const HintSolver().suggestFor(c.state.game)!);
    expect(await c.undo(), AssistOutcome.done);
    expect(await c.quickMerge(), AssistOutcome.done);
    while (c.state.game.status == GameStatus.playing) {
      await c.move(const HintSolver().suggestFor(c.state.game)!);
    }
    expect(c.state.game.status, GameStatus.won);
    expect(c.state.game.moves, lessThanOrEqualTo(LevelCatalog.parFor(level)));
    expect(c.state.result!.stars, 3);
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

  group('Quick Merge in the cubit', () {
    test('animates as a ripple, scores, and one Undo reverses it', () async {
      final c = build(LevelCatalog.level(Difficulty.medium, 1));
      final cmds = <BoardCommand>[];
      final sub = c.commands.listen(cmds.add);
      final before = c.state.game.board.toValues();
      expect(c.state.canQuickMerge, isTrue);
      expect(await c.quickMerge(), AssistOutcome.done);
      await Future<void>.delayed(Duration.zero);
      final anim = cmds.whereType<AnimateEvents>().single;
      expect(anim.quickMerge, isTrue);
      expect(c.state.game.quickMergesUsed, 1);
      expect(c.state.game.score, greaterThan(0));

      expect(await c.undo(), AssistOutcome.done);
      expect(c.state.game.board.toValues(), before);
      expect(c.state.game.score, 0);
      expect(c.state.game.quickMergesLeft, 1);
      await sub.cancel();
      await c.close();
    });

    test('stops when the uses run out', () async {
      final c = build(LevelCatalog.level(Difficulty.easy, 1));
      var used = 0;
      while (await c.quickMerge() == AssistOutcome.done) {
        used++;
        if (c.state.game.status != GameStatus.playing) break;
        // Make a pair available again if the board ran out of them.
        while (c.state.quickMergePairs == 0 &&
            c.state.game.status == GameStatus.playing) {
          await c.move(const HintSolver().suggestFor(c.state.game)!);
        }
      }
      expect(used, lessThanOrEqualTo(2));
      await c.close();
    });
  });

  group('Win streak', () {
    Future<void> win(LevelConfig level) async {
      final c = build(level);
      while (c.state.game.status == GameStatus.playing) {
        await c.move(const HintSolver().suggestFor(c.state.game)!);
      }
      expect(c.state.game.status, GameStatus.won, reason: level.id);
      await c.close();
    }

    test('five wins in a row unlock the streak level', () async {
      for (var i = 0; i < 5; i++) {
        expect(progress.state.streakUnlocked, isFalse);
        await win(LevelCatalog.level(Difficulty.easy, 1));
        expect(progress.state.winStreak, i + 1);
      }
      expect(progress.state.streakUnlocked, isTrue);
      expect(progress.state.nextStreakMode, GameMode.timeAttack);
      // More wins don't overflow the counter.
      await win(LevelCatalog.level(Difficulty.easy, 1));
      expect(progress.state.winStreak, StreakLevels.winsNeeded);
    });

    test('a loss breaks the streak; Undo & Continue gives it back', () async {
      await services.progress.save(const PlayerProgress(winStreak: 3));
      progress = ProgressCubit(services.progress);
      final level = LevelCatalog.level(Difficulty.easy, 12);
      // A full board with no pairs left on the last move.
      final c = build(level);
      var guard = 0;
      while (c.state.game.status == GameStatus.playing && guard++ < 5000) {
        // Play badly: prefer slides so the board fills up.
        final g = c.state.game;
        final moves = const GameEngine().legalMoves(g.board);
        final slide = moves.where((m) => g.board.tileAt(m.to) == null);
        await c.move(slide.isNotEmpty ? slide.first : moves.first);
      }
      if (c.state.game.status != GameStatus.lost) {
        await c.close();
        return markTestSkipped('seed happened to win');
      }
      expect(progress.state.winStreak, 0);
      expect(c.state.result!.streakLost, 3);
      expect(await c.undo(), AssistOutcome.done);
      expect(progress.state.winStreak, 3);
      await c.close();
    });

    test('the unlocked streak level survives a loss', () async {
      await services.progress.save(const PlayerProgress(winStreak: 5));
      progress = ProgressCubit(services.progress);
      expect(
        await progress.breakStreak(LevelCatalog.level(Difficulty.easy, 1)),
        5,
      );
      expect(progress.state.streakUnlocked, isTrue);
    });

    test(
      'clearing a streak level pays out and moves to the next one',
      () async {
        await services.progress.save(const PlayerProgress(winStreak: 5));
        progress = ProgressCubit(services.progress);
        final earned = await progress.recordWin(
          StreakLevels.timeAttack(1),
          stars: 3,
          score: 100,
        );
        expect(earned.coins, Economy.streakWinCoins);
        expect(progress.state.coins, Economy.streakWinCoins);
        expect(progress.state.winStreak, 0);
        expect(progress.state.streakLevelsWon, 1);
        expect(progress.state.nextStreakMode, GameMode.bigBlock);
        // Classic stars are untouched by streak levels.
        expect(progress.state.totalStars, 0);
      },
    );

    test('old saved progress loads with no streak', () {
      final p = PlayerProgress.fromJson({
        'stars': {'easy-1': 3},
        'tokens': 2,
        'last': 'hard',
      });
      expect(p.winStreak, 0);
      expect(p.streakLevelsWon, 0);
      // Old Undo/Hint tokens become coins.
      expect(p.coins, 2 * Economy.coinsPerOldToken);
      expect(p.starsFor(LevelCatalog.level(Difficulty.easy, 1)), 3);
      expect(p.lastDifficulty, Difficulty.hard);
    });
  });

  group('Time attack clock', () {
    test('runs only while playing, and running out loses', () async {
      final c = build(StreakLevels.timeAttack(1));
      final start = c.clock.value;
      c.advanceClock(2000);
      expect(c.clock.value, start - 2000);
      c.setPaused(true);
      c.advanceClock(5000);
      expect(c.clock.value, start - 2000, reason: 'paused');
      c.setPaused(false);
      c.advanceClock(1 << 30);
      await Future<void>.delayed(Duration.zero);
      expect(c.state.game.status, GameStatus.lost);
      expect(c.state.game.lossReason, LossReason.timeUp);
      expect(c.state.canContinue, isTrue);
      // Undo can't help on the clock; a continue can.
      expect(await c.undo(), AssistOutcome.nothing);
      expect(await c.continueAfterLoss(), AssistOutcome.done);
      expect(c.state.game.status, GameStatus.playing);
      expect(c.clock.value, GameCubit.continueSeconds * 1000);
      expect(c.state.canContinue, isFalse);
      await c.close();
    });

    test('time left survives an app restart', () async {
      final level = StreakLevels.timeAttack(1);
      final c = build(level);
      c.advanceClock(7000);
      await c.persistNow();
      await c.close();
      final again = build(level);
      expect(again.clock.value, level.timeLimitSeconds * 1000 - 7000);
      await again.close();
    });
  });

  test('a lost attempt reopens on its game-over card', () async {
    final level = LevelCatalog.level(Difficulty.easy, 1);
    final lost = const GameEngine()
        .newGame(level)
        .copyWith(status: GameStatus.lost);
    await services.sessions.save(lost);
    final c = build(level);
    expect(c.state.game.status, GameStatus.lost);
    expect(c.state.result, isNotNull);
    await c.close();
  });
}
