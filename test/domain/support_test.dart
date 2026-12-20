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
    test('targets start at 32 and double every level', () {
      expect(LevelCatalog.level(Difficulty.easy, 1).goal, 32);
      expect(LevelCatalog.level(Difficulty.easy, 2).goal, 64);
      expect(LevelCatalog.level(Difficulty.easy, 3).goal, 128);
      expect(LevelCatalog.level(Difficulty.easy, 4).goal, 256);
      expect(LevelCatalog.level(Difficulty.easy, 5).goal, 512);
      expect(LevelCatalog.level(Difficulty.easy, 1).boardSize, 3);
      expect(LevelCatalog.level(Difficulty.medium, 4).boardSize, 4);
      expect(LevelCatalog.level(Difficulty.hard, 12).goal, 65536);
      expect(LevelCatalog.level(Difficulty.hard, 12).boardSize, 5);
      expect(LevelCatalog.levelsFor(Difficulty.easy), hasLength(12));
      for (final d in Difficulty.values) {
        final levels = LevelCatalog.levelsFor(d);
        for (var i = 1; i < levels.length; i++) {
          // "Make 2 tiles" levels ask for two tiles of half the goal.
          int goalOf(LevelConfig l) =>
              l.goalKind == GoalKind.makeTiles ? l.goal * l.goalCount : l.goal;
          expect(goalOf(levels[i]), goalOf(levels[i - 1]) * 2);
        }
      }
    });

    test('doublings stay within what each board can hold', () {
      const cap = {
        Difficulty.easy: 6,
        Difficulty.medium: 7,
        Difficulty.hard: 6,
      };
      for (final d in Difficulty.values) {
        var prev = 0;
        for (final l in LevelCatalog.levelsFor(d)) {
          // spawnBase is a power of two, at least 2.
          expect(l.spawnBase >= 2, isTrue, reason: l.id);
          expect(l.spawnBase & (l.spawnBase - 1), 0, reason: l.id);
          final goal = l.goalKind == GoalKind.makeTiles
              ? l.goal * l.goalCount
              : l.goal;
          expect(l.spawnBase << l.doublings, l.goal, reason: l.id);
          expect(l.spawnBase <= goal, isTrue, reason: l.id);
          // Level n's goal is 2^(n+4), so at most n+3 doublings from a 2.
          expect(l.doublings, lessThanOrEqualTo(l.number + 3), reason: l.id);
          expect(l.doublings, lessThanOrEqualTo(cap[d]!), reason: l.id);
          // The sawtooth: level 11 (after a Hard Level) and rock levels
          // dip; otherwise depth only grows.
          final feature = LevelCatalog.schedule[l.number - 1];
          final dips =
              l.number == 11 ||
              l.goalKind == GoalKind.makeTiles ||
              feature == LevelFeature.rocks ||
              feature == LevelFeature.spike ||
              feature == LevelFeature.cascade;
          if (!dips) {
            expect(l.doublings, greaterThanOrEqualTo(prev - 1), reason: l.id);
          }
          prev = l.doublings;
        }
      }
      for (var n = 1; n <= LevelCatalog.levelsPerDifficulty; n++) {
        final e = LevelCatalog.level(Difficulty.easy, n);
        final m = LevelCatalog.level(Difficulty.medium, n);
        final h = LevelCatalog.level(Difficulty.hard, n);
        // Easy is never deeper than the others...
        expect(e.doublings <= m.doublings, isTrue, reason: 'level $n');
        expect(e.doublings <= h.doublings, isTrue, reason: 'level $n');
        // ...and no level is a marathon: typical length stays under 300.
        for (final l in [e, m, h]) {
          expect(LevelCatalog.parFor(l), lessThan(300), reason: l.id);
        }
      }
    });

    test('every level has a par for stars', () {
      for (final d in Difficulty.values) {
        for (final l in LevelCatalog.levelsFor(d)) {
          expect(
            LevelCatalog.medianMoves[d]!.containsKey(l.doublings),
            isTrue,
            reason: l.id,
          );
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
