import 'package:flutter_test/flutter_test.dart';
import 'package:merge_path/features/game/domain/domain.dart';

void main() {
  group('UndoStack', () {
    test('drops the oldest entry when full', () {
      final s = UndoStack<int>(capacity: 2)
        ..push(1)
        ..push(2)
        ..push(3);
      expect(s.items, [2, 3]);
      expect(s.pop(), 3);
      expect(s.pop(), 2);
      expect(s.pop(), isNull);
    });
  });

  group('SeededRandom', () {
    test('is reproducible from its state', () {
      final a = SeededRandom(7)..nextInt(10);
      final b = SeededRandom.fromState(a.state);
      expect(
        [for (var i = 0; i < 5; i++) a.nextInt(100)],
        [for (var i = 0; i < 5; i++) b.nextInt(100)],
      );
    });

    test('stays in range', () {
      final r = SeededRandom(1);
      for (var i = 0; i < 1000; i++) {
        final d = r.nextDouble();
        expect(d, inInclusiveRange(0, 0.9999999));
      }
    });
  });

  group('LevelCatalog', () {
    test('60 levels per difficulty in 5 worlds, goals stay small', () {
      for (final d in Difficulty.values) {
        final levels = LevelCatalog.levelsFor(d);
        expect(levels, hasLength(60));
        for (final l in levels) {
          // Numbers never balloon: spawns are 2s and 4s, goals 8-256.
          expect(l.spawnBase, 2, reason: l.id);
          expect(l.goal, inInclusiveRange(8, 256), reason: l.id);
          expect(l.spawnBase << l.doublings, l.goal, reason: l.id);
          expect(l.boardSize, inInclusiveRange(3, 6), reason: l.id);
        }
      }
      expect(LevelCatalog.level(Difficulty.easy, 1).boardSize, 3);
      expect(LevelCatalog.level(Difficulty.medium, 4).boardSize, 4);
      expect(LevelCatalog.level(Difficulty.hard, 12).boardSize, 5);
      expect(LevelCatalog.worldName(1), 'Royal Garden');
      expect(LevelCatalog.worldName(60), 'Crown Summit');
    });

    test('every world mixes at least five different twists', () {
      for (var w = 0; w < LevelCatalog.worlds; w++) {
        final kinds = {
          for (var i = 1; i <= LevelCatalog.levelsPerWorld; i++)
            LevelCatalog.twistFor(w * LevelCatalog.levelsPerWorld + i).feature,
        };
        expect(kinds.length, greaterThanOrEqualTo(5), reason: 'world $w');
      }
    });

    test('Easy has no move budget; Medium and Hard always do', () {
      for (final d in Difficulty.values) {
        for (final l in LevelCatalog.levelsFor(d)) {
          expect(l.hasMoveLimit, d != Difficulty.easy, reason: l.id);
        }
      }
    });

    test('ice never sits on a rock, and every ice level has ice', () {
      for (final d in Difficulty.values) {
        for (final l in LevelCatalog.levelsFor(d)) {
          if (l.goalKind != GoalKind.clearIce) continue;
          final ice = l.walls.entries.where((e) => Wall.isIce(e.value));
          expect(ice, isNotEmpty, reason: l.id);
          for (final e in ice) {
            expect(e.value, greaterThanOrEqualTo(2), reason: l.id);
          }
        }
      }
    });

    test('every level is in the solver table and none is a marathon', () {
      for (final d in Difficulty.values) {
        for (final l in LevelCatalog.levelsFor(d)) {
          expect(LevelCatalog.solverMovesFor(l.id), isNotNull, reason: l.id);
          expect(LevelCatalog.parFor(l), lessThan(300), reason: l.id);
        }
      }
    });

    test('classic level ids are unchanged, so saved stars carry over', () {
      expect(LevelCatalog.level(Difficulty.easy, 3).id, 'easy-3');
      expect(LevelCatalog.level(Difficulty.hard, 12).id, 'hard-12');
    });
  });

  group('AssistPolicy', () {
    const p = AssistPolicy();
    test('free uses, then coins, then a rewarded ad', () {
      expect(p.quoteUndo(usedThisLevel: 0, coins: 0).source, AssistSource.free);
      expect(
        p.quoteUndo(usedThisLevel: 3, coins: 20).source,
        AssistSource.coins,
      );
      // Short of the price: the ad.
      expect(p.quoteUndo(usedThisLevel: 3, coins: 19).needsAd, isTrue);
      final ad = p.quoteHint(usedThisLevel: 99, coins: 0);
      expect(ad.needsAd, isTrue);
      expect(ad.badge, contains('AD'));
    });

    test('stars', () {
      // Efficiency, not assists: at or under par, within 1.5x, beyond.
      expect(p.starsFor(moves: 30, par: 30), 3);
      expect(p.starsFor(moves: 31, par: 30), 2);
      expect(p.starsFor(moves: 45, par: 30), 2);
      expect(p.starsFor(moves: 46, par: 30), 1);
    });
  });
}
