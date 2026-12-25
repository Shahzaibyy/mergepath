import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:merge_path/features/game/application/callouts.dart';

void main() {
  group('Voice callouts', () {
    test('every combo word on screen is exactly the line spoken', () {
      final csv = File('docs/voice/voice_lines.csv').readAsLinesSync();
      for (var combo = 2; combo <= 6; combo++) {
        final file = '${comboCue(combo)}_01.ogg';
        final row = csv.firstWhere((l) => l.contains(',$file,'));
        expect(row.split(',').last.toUpperCase(), comboWord(combo));
        expect(File('assets/voice/$file').existsSync(), isTrue, reason: file);
      }
    });

    test('every cue the game uses has a voice file', () {
      final files = Directory('assets/voice')
          .listSync()
          .map((f) => f.uri.pathSegments.last)
          .toList();
      for (final cue in [
        'vo_smart',
        'vo_close',
        'vo_moves5',
        'vo_lastmove',
        'vo_blast',
        'vo_start',
        'vo_hardstart',
        'vo_world',
        'vo_win1',
        'vo_win2',
        'vo_win3',
        'vo_lose',
      ]) {
        expect(files.any((f) => f.startsWith('${cue}_')), isTrue, reason: cue);
      }
    });

    test('plain slides and small merges stay quiet', () {
      final c = CalloutCoach();
      expect(
        c.afterMove(mergedValue: 0, combo: 0, goal: 128, reachGoal: true),
        isNull,
      );
      expect(
        c.afterMove(mergedValue: 4, combo: 1, goal: 128, reachGoal: true),
        isNull,
      );
    });

    test('praise for combos, one merge from goal, and big new tiles', () {
      var now = DateTime(2026);
      final c = CalloutCoach(clock: () => now);
      expect(
        c.afterMove(mergedValue: 8, combo: 3, goal: 128, reachGoal: true),
        'vo_combo_3',
      );
      now = now.add(const Duration(seconds: 10));
      expect(
        c.afterMove(mergedValue: 32, combo: 1, goal: 128, reachGoal: true),
        'vo_smart',
      );
      // Not again within the gap.
      now = now.add(const Duration(seconds: 2));
      expect(
        c.afterMove(mergedValue: 33, combo: 1, goal: 128, reachGoal: true),
        isNull,
      );
      expect(
        c.afterMove(mergedValue: 64, combo: 1, goal: 128, reachGoal: true),
        'vo_close',
      );
      // "Almost there" only once per attempt.
      now = now.add(const Duration(seconds: 20));
      expect(
        c.afterMove(mergedValue: 64, combo: 1, goal: 128, reachGoal: true),
        isNull,
      );
    });

    test('budget warnings at 5 and 1 moves left beat praise', () {
      final c = CalloutCoach();
      expect(
        c.afterMove(
          mergedValue: 8,
          combo: 2,
          goal: 128,
          reachGoal: true,
          movesLeft: 5,
        ),
        'vo_moves5',
      );
      expect(
        c.afterMove(
          mergedValue: 0,
          combo: 0,
          goal: 128,
          reachGoal: true,
          movesLeft: 1,
        ),
        'vo_lastmove',
      );
    });
  });
}
