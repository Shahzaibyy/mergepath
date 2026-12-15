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
    test('matches the mockups', () {
      expect(LevelCatalog.level(Difficulty.easy, 1).goal, 16);
      expect(LevelCatalog.level(Difficulty.easy, 1).boardSize, 3);
      expect(LevelCatalog.level(Difficulty.medium, 4).goal, 64);
      expect(LevelCatalog.level(Difficulty.medium, 4).boardSize, 4);
      expect(LevelCatalog.level(Difficulty.hard, 12).goal, 256);
      expect(LevelCatalog.level(Difficulty.hard, 12).boardSize, 5);
      expect(LevelCatalog.levelsFor(Difficulty.easy), hasLength(12));
    });
  });

  group('AssistPolicy', () {
    const p = AssistPolicy();
    test('free uses, then tokens, then nothing', () {
      expect(
        p.quoteUndo(usedThisLevel: 0, tokens: 0, isPro: false).source,
        AssistSource.free,
      );
      expect(
        p.quoteUndo(usedThisLevel: 3, tokens: 2, isPro: false).source,
        AssistSource.token,
      );
      expect(
        p.quoteUndo(usedThisLevel: 3, tokens: 0, isPro: false).available,
        isFalse,
      );
      expect(
        p.quoteHint(usedThisLevel: 99, tokens: 0, isPro: true).source,
        AssistSource.pro,
      );
    });

    test('stars', () {
      expect(p.starsFor(assistsUsed: 0), 3);
      expect(p.starsFor(assistsUsed: 2), 2);
      expect(p.starsFor(assistsUsed: 5), 1);
    });
  });
}
