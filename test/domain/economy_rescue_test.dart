import 'package:flutter_test/flutter_test.dart';
import 'package:merge_path/core/persistence/key_value_store.dart';
import 'package:merge_path/features/economy/economy.dart';
import 'package:merge_path/features/game/domain/domain.dart';
import 'package:merge_path/features/levels/progress_cubit.dart';
import 'package:merge_path/features/levels/progress_repository.dart';
import 'package:merge_path/features/rescue/rescue_catalog.dart';

GameState _game(List<List<int>> rows, {LevelConfig? level, int charge = 0}) {
  final l = level ?? LevelCatalog.level(Difficulty.medium, 3);
  return GameState(
    level: l,
    status: GameStatus.playing,
    current: BoardSnapshot(
      board: Board.fromValues(rows),
      score: 0,
      moves: 0,
      rngState: 1,
      nextTileId: 100,
      blastCharge: charge,
    ),
  );
}

void main() {
  const engine = GameEngine();

  group('Blast', () {
    test('merges charge the meter, combos faster, capped', () {
      var g = _game([
        [2, 2, 0, 0],
        [4, 0, 0, 0],
        [0, 0, 0, 0],
        [0, 0, 0, 0],
      ]);
      g = (engine.apply(
        g,
        const Move(Position(0, 1), Position(0, 0)),
      ) as MoveAccepted).state;
      expect(g.blastCharge, 1);
      g = (engine.apply(
        g,
        const Move(Position(1, 0), Position(0, 0)),
      ) as MoveAccepted).state;
      expect(g.combo, 2);
      expect(g.blastCharge, 3);
    });

    test('not ready until full', () {
      final g = _game([
        [2, 2],
        [4, 8],
      ], charge: GameEngine.blastCapacity - 1);
      expect(engine.blast(g), isA<MoveRejected>());
    });

    test('merges every pair, then shatters the smallest tiles', () {
      final g = _game([
        [8, 8, 2, 0],
        [4, 0, 0, 2],
        [16, 0, 0, 0],
        [0, 0, 0, 0],
      ], charge: GameEngine.blastCapacity);
      final r = engine.blast(g) as MoveAccepted;
      final b = r.state.board;
      // 8+8 merged; the two 2s (smallest, not adjacent) shattered.
      expect(b.tiles.map((e) => e.$2.value).toList()..sort(), [4, 16, 16]);
      expect(r.events.whereType<TileRemoved>(), hasLength(2));
      expect(r.state.blastCharge, 0);
      expect(r.state.moves, 1);
      // One undo brings it all back, charge included.
      final u = engine.undo(r.state)!;
      expect(u.board.toString(), g.board.toString());
      expect(u.blastCharge, GameEngine.blastCapacity);
    });

    test('One Big Block only merges (its tiles must sum to the goal)', () {
      final big = StreakLevels.bigBlock(2);
      final g = _game(
        [
          [4, 4, 8, 0, 0],
          [0, 0, 0, 0, 0],
          [16, 0, 0, 0, 0],
          [0, 0, 0, 0, 0],
          [0, 0, 0, 0, 0],
        ],
        level: big,
        charge: GameEngine.blastCapacity,
      );
      final r = engine.blast(g) as MoveAccepted;
      final total = r.state.board.tiles.fold(0, (s, e) => s + e.$2.value);
      expect(total, 32);
      expect(r.events.whereType<TileRemoved>(), isEmpty);
    });
  });

  group('Hammer', () {
    test('smashes a tile; not on Big Block or the last tile', () {
      final g = _game([
        [2, 4],
        [0, 0],
      ]);
      final r = engine.smash(g, const Position(0, 0)) as MoveAccepted;
      expect(r.state.board.tiles.single.$2.value, 4);
      expect(r.state.moves, 0);
      expect(engine.smash(r.state, const Position(0, 1)), isA<MoveRejected>());
      final big = _game([
        [2, 4],
        [0, 0],
      ], level: StreakLevels.bigBlock(2));
      expect(engine.smash(big, const Position(0, 0)), isA<MoveRejected>());
    });
  });

  group('Economy', () {
    late ProgressCubit progress;
    setUp(() {
      progress = ProgressCubit(ProgressRepository(InMemoryKeyValueStore()))
        ..now = () => DateTime(2026, 12, 20, 10);
    });

    test('first clears pay more than replays', () async {
      final l = LevelCatalog.level(Difficulty.easy, 1);
      final first = await progress.recordWin(l, stars: 2, score: 10);
      expect(first.coins, 20 + 2 * 10);
      final replay = await progress.recordWin(l, stars: 3, score: 10);
      expect(replay.coins, 5 + 10); // one new star
      final again = await progress.recordWin(
        l,
        stars: 3,
        score: 10,
        burstCoins: 50,
      );
      expect(again.coins, 5 + Economy.burstCoinCap);
    });

    test('daily calendar climbs and wraps after day 7', () {
      expect(Economy.dailyReward(1), 20);
      expect(Economy.dailyReward(7), 150);
      expect(Economy.dailyReward(8), 20);
    });

    test('missions count today only and pay once', () async {
      final l = LevelCatalog.level(Difficulty.easy, 1);
      for (var i = 0; i < 3; i++) {
        await progress.recordWin(l, stars: 1, score: 1);
      }
      final before = progress.state.coins;
      expect(await progress.claimMission(Mission.winLevels), 40);
      expect(await progress.claimMission(Mission.winLevels), 0);
      expect(progress.state.coins, before + 40);
      expect(await progress.claimMission(Mission.blast), 0);
      await progress.noteBlast();
      expect(await progress.claimMission(Mission.blast), 30);
      // Next day: fresh counters.
      progress.now = () => DateTime(2026, 12, 21, 10);
      expect(progress.missionsToday.wins, 0);
      expect(progress.missionsToday.claimed, isEmpty);
    });

    test('hammer: owned first, then coins', () async {
      expect(progress.canUseHammer, isFalse);
      await progress.addCoins(Economy.hammerCost);
      expect(await progress.consumeHammer(), isTrue);
      expect(progress.state.coins, 0);
      await progress.addHammers(1);
      expect(await progress.consumeHammer(), isTrue);
      expect(progress.state.hammers, 0);
      expect(await progress.consumeHammer(), isFalse);
    });

    test('free-coin ads are capped per day', () async {
      for (var i = 0; i < Economy.adCoinsPerDay; i++) {
        expect(await progress.grantAdCoins(), isTrue);
      }
      expect(await progress.grantAdCoins(), isFalse);
      expect(progress.state.coins, Economy.adCoins * Economy.adCoinsPerDay);
    });
  });

  group('Rescue', () {
    late ProgressCubit progress;
    setUp(() {
      progress = ProgressCubit(ProgressRepository(InMemoryKeyValueStore()));
    });

    test(
      'areas open with stars; rescues cost coins; chest pays once',
      () async {
        final meadow = RescueCatalog.areas.first;
        final village = RescueCatalog.areas[1];
        expect(progress.state.areaOpen(meadow), isTrue);
        expect(progress.state.areaOpen(village), isFalse);
        expect(
          await progress.rescue(meadow, meadow.tasks.first),
          RescueOutcome.notEnoughCoins,
        );
        await progress.addCoins(meadow.totalCost);
        for (final t in meadow.tasks) {
          expect(await progress.rescue(meadow, t), RescueOutcome.saved);
        }
        expect(progress.state.coins, 0);
        expect(progress.state.areaDone(meadow), isTrue);
        expect(progress.state.rescueReady, isTrue); // chest waiting
        expect(await progress.openChest(meadow), meadow.chestCoins);
        expect(await progress.openChest(meadow), 0);
        expect(progress.state.nextRescue, isNull); // village still locked
        expect(
          await progress.rescue(village, village.tasks.first),
          RescueOutcome.locked,
        );
      },
    );

    test('catalogue: ids unique, costs rise, unlocks rise', () {
      final ids = [
        for (final a in RescueCatalog.areas)
          for (final t in a.tasks) t.id,
      ];
      expect(ids.toSet(), hasLength(ids.length));
      for (var i = 1; i < RescueCatalog.areas.length; i++) {
        final a = RescueCatalog.areas[i - 1];
        final b = RescueCatalog.areas[i];
        expect(b.starsToUnlock, greaterThan(a.starsToUnlock));
        expect(b.tasks.first.cost, greaterThan(a.tasks.last.cost));
      }
      // The last area must be reachable with the stars that exist.
      expect(
        RescueCatalog.areas.last.starsToUnlock,
        lessThan(LevelCatalog.levelsPerDifficulty * 3 * 3),
      );
    });
  });
}
