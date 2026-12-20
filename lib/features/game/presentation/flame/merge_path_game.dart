import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/game.dart';

import '../../../../core/theme/game_theme_config.dart';
import '../../application/game_cubit.dart';
import '../../domain/domain.dart';
import 'board_component.dart';
import 'tile_component.dart';

/// Flame game for the puzzle board.
///
/// It knows nothing about rules: it renders the board, turns drags into
/// [Move] requests via [onMoveRequested], and plays back [BoardCommand]s
/// from the game cubit. Flutter widgets (via `GameWidget`) draw the HUD.
class MergePathGame extends FlameGame<World> {
  MergePathGame({
    required this.theme,
    required this.gridSize,
    required this.onMoveRequested,
    this.goal = 0,
    this.valueScale = 1,
    this.gravity = false,
    this.onDragCue,
    this.onMergeLanded,
    this.onTileTapped,
    required Stream<BoardCommand> commands,
    this.onReady,
  }) : _commandStream = commands,
       super(world: World());

  final int gridSize;
  final int goal;

  /// Gravity level: only sideways drags.
  final bool gravity;

  /// The level's spawn base / 2: divides values for colour and juice, so
  /// effects follow a tile's tier within the level.
  final int valueScale;

  /// Tier of [value] within this level: spawn base -> 1, its double -> 2.
  double tierOf(int value) {
    final v = value / (valueScale < 1 ? 1 : valueScale);
    return v <= 1 ? 0 : math.log(v) / math.ln2;
  }

  Color colorFor(int value) => theme.colorFor(value, scale: valueScale);
  final void Function(Move move) onMoveRequested;
  final void Function(DragCue cue)? onDragCue;

  /// Called when a merging tile visibly lands, with the new value and combo.
  final void Function(int value, int combo)? onMergeLanded;

  /// Haptic / sound moments while dragging.
  void dragCue(DragCue cue) => onDragCue?.call(cue);

  /// Called once the board is mounted and listening for commands.
  final void Function()? onReady;
  final Stream<BoardCommand> _commandStream;
  StreamSubscription<BoardCommand>? _sub;

  /// Active skin. Assigning swaps it live: components read it every frame.
  GameThemeConfig theme;

  /// False while an overlay is showing.
  bool inputEnabled = true;

  /// The Hammer is raised: taps smash tiles and drags are off.
  bool hammerArmed = false;

  /// A tile was tapped while [hammerArmed].
  final void Function(Position cell)? onTileTapped;

  late final BoardComponent board;

  @override
  Color backgroundColor() => const Color(0x00000000);

  @override
  Future<void> onLoad() async {
    board = BoardComponent(gridSize: gridSize, goal: goal);
    await world.add(board);
    // Fit the board (plus a small margin) into whatever space the widget has.
    camera.viewfinder
      ..anchor = Anchor.center
      ..position = Vector2.zero()
      ..visibleGameSize = board.size * 1.06;
    _sub = _commandStream.listen(_handle);
    onReady?.call();
  }

  void _handle(BoardCommand c) {
    switch (c) {
      case SyncBoard(:final board):
        this.board.sync(board);
      case AnimateEvents(
        :final events,
        :final combo,
        :final quickMerge,
        :final blast,
        :final timeBonusMs,
        board: final after,
      ):
        board.animate(
          events,
          combo: combo,
          quickMerge: quickMerge,
          blast: blast,
          timeBonusMs: timeBonusMs,
          after: after,
        );
      case CelebrateWin(:final burst):
        board.celebrateWin(burst);
      case RejectMove(:final move):
        board.reject(move);
      case ShowHint(:final move):
        board.showHint(move);
    }
  }

  @override
  void onRemove() {
    _sub?.cancel();
    super.onRemove();
  }
}
