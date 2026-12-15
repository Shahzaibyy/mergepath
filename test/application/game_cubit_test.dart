import 'package:flutter_test/flutter_test.dart';
import 'package:merge_path/app/app_services.dart';
import 'package:merge_path/core/services/audio_service.dart';
import 'package:merge_path/features/game/application/game_cubit.dart';
import 'package:merge_path/features/game/domain/domain.dart';
import 'package:merge_path/features/levels/progress_cubit.dart';

void main() {
  late AppServices services;
  late ProgressCubit progress;
  var pro = false;

  GameCubit build(LevelConfig level) => GameCubit(
    level: level,
    sessions: services.sessions,
    scores: services.scores,
    progress: progress,
    isPro: () => pro,
    audio: services.audio,
    haptics: services.haptics,
  )..attach();

  setUp(() {
    services = AppServices.test();
    progress = ProgressCubit(services.progress);
    pro = false;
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

  test('free undos run out, then tokens are spent, Pro is unlimited', () async {
    final c = build(LevelCatalog.level(Difficulty.hard, 1));
    Future<void> playAndUndo() async {
      await c.move(const HintSolver().suggest(c.state.game.board)!);
      expect(await c.undo(), isTrue);
    }

    for (var i = 0; i < 3; i++) {
      await playAndUndo();
    }
    expect(c.state.undoQuote.available, isFalse);
    await c.move(const HintSolver().suggest(c.state.game.board)!);
    expect(await c.undo(), isFalse);

    await services.progress.save(progress.state.copyWith(tokens: 1));
    progress = ProgressCubit(services.progress);
    final c2 = build(LevelCatalog.level(Difficulty.hard, 1));
    expect(c2.state.undoQuote.source, AssistSource.token);
    expect(await c2.undo(), isTrue);
    expect(progress.state.tokens, 0);

    pro = true;
    await c2.move(const HintSolver().suggest(c2.state.game.board)!);
    expect(c2.state.undoQuote.source, AssistSource.pro);
    await c.close();
    await c2.close();
  });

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
    final m = await c.hint();
    await Future<void>.delayed(Duration.zero);
    expect(m, isNotNull);
    expect(const GameEngine().validate(c.state.game.board, m!), isNull);
    expect(cmds.whereType<ShowHint>().single.move, m);
    expect(c.state.game.hintsUsed, 1);
    await sub.cancel();
    await c.close();
  });
}
