import 'dart:async';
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
    this.onDragCue,
    this.onMergeLanded,
    required Stream<BoardCommand> commands,
    this.onReady,
  }) : _commandStream = commands,
       super(world: World());

  final int gridSize;
  final int goal;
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
      case AnimateEvents(:final events, :final scoreGained, :final combo):
        board.animate(events, scoreGained: scoreGained, combo: combo);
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
