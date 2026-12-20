import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flutter/painting.dart';

import '../../../../core/widgets/widgets.dart' show formatTileValue;
import '../../domain/domain.dart';
import 'board_component.dart';
import 'merge_path_game.dart';
import 'spring.dart';
import 'tile_painter.dart';

/// Feedback moments during a drag, used for haptics and sound.
enum DragCue {
  /// Finger picked a tile up.
  pickUp,

  /// The drag crossed the halfway line: releasing now completes the move.
  armed,

  /// The drag fell back under the halfway line.
  disarmed,

  /// Pushing against a wall or a non-matching tile.
  blocked,
}

/// One numbered tile.
///
/// All motion runs on springs (see [stepSpring]) instead of stacked
/// tweens, so the tile always has exactly one rest position, [home]. Once a
/// drag ends the tile either commits to the neighbouring cell or springs
/// back home, keeping the finger's velocity across the hand-off. It can
/// never stop halfway between two cells.
class TileComponent extends PositionComponent
    with
        DragCallbacks,
        TapCallbacks,
        HasGameReference<MergePathGame>,
        ParentIsA<BoardComponent> {
  TileComponent({
    required this.tileId,
    required this.value,
    required this.cell,
    required super.position,
    required double size,
  }) : super(size: Vector2.all(size), anchor: Anchor.center);

  final int tileId;
  Position cell;
  int value;
  bool highlighted = false;

  /// Consumed by a merge: still drawn while it flies in, but ignores input.
  bool dying = false;

  /// Where the tile rests.
  Vector2 get home => parent.cellCenter(cell);

  // ---- Motion state ------------------------------------------------------

  final Vector2 velocity = Vector2.zero();
  SpringParams _motion = SpringParams.slide;
  double _scale = 1;
  double _scaleVel = 0;
  SpringParams _scaleSpring = SpringParams.pop;
  double _delay = 0;
  void Function()? _onArrive;
  double _arriveTimeout = 0;

  /// True while the tile is not at rest in its cell.
  bool get isMoving =>
      _dragging ||
      position.distanceToSquared(home) > 0.25 ||
      velocity.length2 > 1;

  // ---- Drag state --------------------------------------------------------

  bool _dragging = false;

  /// Finger travel since pick-up. Only this decides a move.
  final Vector2 _drag = Vector2.zero();

  /// Where the tile was (relative to home) when grabbed mid-flight. It
  /// springs to zero while dragging, so the tile doesn't jump, and a
  /// leftover slide is never mistaken for a deliberate drag.
  final Vector2 _grab = Vector2.zero();
  final Vector2 _grabVel = Vector2.zero();
  Direction? _axis;
  bool _armed = false;
  bool _bonked = false;

  /// Fraction of a cell the finger must travel before the axis locks.
  static const _slop = 0.08;

  /// Seconds of momentum projected forward when deciding to commit. A fast
  /// flick only needs a short drag, a slow drag needs to pass halfway.
  static const _projection = 0.1;

  bool get isDragging => _dragging;

  @override
  bool containsLocalPoint(Vector2 point) =>
      !dying && super.containsLocalPoint(point);

  @override
  void render(Canvas canvas) {
    final theme = game.theme;
    TilePainter.paint(
      canvas,
      size.toRect(),
      theme,
      game.colorFor(value),
      highlighted: highlighted,
    );
    _textPaintFor(theme.id)
        .render(canvas, _label, size / 2, anchor: Anchor.center);
  }

  String? _textKey;
  TextPaint? _textPaint;
  String _label = '';

  TextPaint _textPaintFor(String themeId) {
    final key = '$themeId|$value|${size.x}';
    if (key == _textKey) return _textPaint!;
    final theme = game.theme;
    _label = formatTileValue(value);
    final digits = _label.length;
    final fontSize =
        size.x *
        switch (digits) {
          <= 2 => 0.42,
          3 => 0.34,
          4 => 0.27,
          _ => 0.22,
        };
    _textKey = key;
    return _textPaint = TextPaint(
      style: TextStyle(
        fontSize: fontSize,
        fontWeight: FontWeight.w900,
        fontFamily: theme.fontFamily,
        color: theme.tileTextColor,
        shadows: theme.tileTextColor.computeLuminance() > 0.5
            ? const [
                Shadow(
                  color: Color(0x40000000),
                  offset: Offset(0, 2),
                  blurRadius: 2,
                ),
              ]
            : null,
      ),
    );
  }

  // ---- Physics -----------------------------------------------------------

  @override
  void update(double dt) {
    super.update(dt);
    // Long frames (app resumed, debugger) are clamped: the closed-form
    // spring is stable anyway, this only keeps the feel consistent.
    dt = math.min(dt, 1 / 20);
    if (_delay > 0) {
      _delay -= dt;
      if (_delay > 0) return;
    }

    if (_dragging) {
      if (!_grab.isZero()) {
        final (gx, gvx) = stepSpring(_grab.x, _grabVel.x, dt, _motion);
        final (gy, gvy) = stepSpring(_grab.y, _grabVel.y, dt, _motion);
        _grab.setValues(gx, gy);
        _grabVel.setValues(gvx, gvy);
        if (_grab.length2 < 0.01) {
          _grab.setZero();
          _grabVel.setZero();
        }
        _layout();
      }
    } else {
      final h = home;
      final (x, vx) = stepSpring(position.x - h.x, velocity.x, dt, _motion);
      final (y, vy) = stepSpring(position.y - h.y, velocity.y, dt, _motion);
      position.setValues(h.x + x, h.y + y);
      velocity.setValues(vx, vy);
      final d2 = x * x + y * y;
      if (d2 < 0.01 && vx * vx + vy * vy < 4) {
        position.setFrom(h);
        velocity.setZero();
      }
      final onArrive = _onArrive;
      if (onArrive != null) {
        _arriveTimeout -= dt;
        final near = parent.cellStride * 0.2;
        if (d2 < near * near || _arriveTimeout <= 0) {
          _onArrive = null;
          onArrive();
        }
      }
    }

    final base = _dragging ? 1.07 : 1.0;
    final (ds, vs) = stepSpring(_scale - base, _scaleVel, dt, _scaleSpring);
    if (ds.abs() < 1e-3 && vs.abs() < 1e-2) {
      _scale = base;
      _scaleVel = 0;
    } else {
      _scale = math.max(0, base + ds);
      _scaleVel = vs;
    }

    // Squash and stretch: stretch along the motion, squash across it by the
    // reciprocal so the tile's area (its "volume") is preserved.
    final speed = velocity.length;
    final k = 1 + math.min(speed / (parent.cellStride * 40), 0.1);
    if (velocity.x.abs() >= velocity.y.abs()) {
      scale.setValues(_scale * k, _scale / k);
    } else {
      scale.setValues(_scale / k, _scale * k);
    }
  }

  // ---- Drag to merge -----------------------------------------------------

  double get _zoom => game.camera.viewfinder.zoom;

  @override
  void onTapUp(TapUpEvent event) {
    if (game.hammerArmed && game.inputEnabled && !dying) {
      game.onTileTapped?.call(cell);
    }
  }

  @override
  void onDragStart(DragStartEvent event) {
    super.onDragStart(event);
    beginDrag();
  }

  @override
  void onDragUpdate(DragUpdateEvent event) => dragBy(event.canvasDelta / _zoom);

  @override
  void onDragEnd(DragEndEvent event) {
    super.onDragEnd(event);
    endDrag(event.velocity / _zoom);
  }

  @override
  void onDragCancel(DragCancelEvent event) {
    super.onDragCancel(event);
    if (_dragging) _release(Vector2.zero(), allowCommit: false);
  }

  /// Picks the tile up. Returns false if input is blocked or another tile is
  /// already being dragged.
  bool beginDrag() {
    if (!game.inputEnabled ||
        game.hammerArmed ||
        dying ||
        !parent.claimDrag(this)) {
      return false;
    }
    _dragging = true;
    _drag.setZero();
    _grab.setFrom(position - home);
    _grabVel.setFrom(velocity);
    velocity.setZero();
    _axis = null;
    _armed = false;
    _bonked = false;
    priority = 10;
    _scaleSpring = SpringParams.lift;
    game.dragCue(DragCue.pickUp);
    return true;
  }

  /// Moves the finger by [delta] in board units.
  void dragBy(Vector2 delta) {
    if (!_dragging) return;
    if (!game.inputEnabled) {
      _release(Vector2.zero(), allowCommit: false);
      return;
    }
    _drag.add(delta);
    _layout();
  }

  /// Lifts the finger with [releaseVelocity] in board units per second.
  void endDrag(Vector2 releaseVelocity) {
    if (!_dragging) return;
    _release(releaseVelocity, allowCommit: game.inputEnabled);
  }

  /// Places the tile from the raw finger offset [_drag]: axis lock,
  /// 1:1 follow towards an allowed cell, rubber band towards a blocked one.
  void _layout() {
    final stride = parent.cellStride;
    final slop = stride * _slop;
    if (_drag.length < slop) {
      _axis = null;
      position = home + _grab + _drag * 0.5;
      _setArmed(false);
      parent.showCue(cell, null);
      return;
    }
    final dir = _axis = _dominant(_drag, previous: _axis);
    final along = dir.dCol * _drag.x + dir.dRow * _drag.y;
    final allowed = parent.canMove(cell, dir);
    double shown;
    if (along <= 0) {
      shown = -rubberBand(-along, stride * 0.12);
    } else if (allowed) {
      // Follow 1:1 up to the next cell, then resist.
      shown = along <= stride
          ? along
          : stride + rubberBand(along - stride, stride * 0.12);
    } else {
      shown = rubberBand(along, stride * 0.22);
      if (!_bonked && along > stride * 0.3) {
        _bonked = true;
        game.dragCue(DragCue.blocked);
      }
    }
    position = home + _grab + Vector2(dir.dCol * shown, dir.dRow * shown);
    _setArmed(allowed && along >= stride * 0.5);
    parent.showCue(cell, dir);
  }

  /// Dominant direction with hysteresis: once locked, the other axis must
  /// be 1.5x larger to take over, which stops jitter on diagonal swipes.
  static Direction _dominant(Vector2 d, {Direction? previous}) {
    final ax = d.x.abs();
    final ay = d.y.abs();
    bool horizontal;
    if (previous == null) {
      horizontal = ax >= ay;
    } else if (previous.dCol != 0) {
      horizontal = ay <= ax * 1.5;
    } else {
      horizontal = ax > ay * 1.5;
    }
    if (horizontal) return d.x >= 0 ? Direction.right : Direction.left;
    return d.y >= 0 ? Direction.down : Direction.up;
  }

  void _setArmed(bool armed) {
    if (armed == _armed) return;
    _armed = armed;
    game.dragCue(armed ? DragCue.armed : DragCue.disarmed);
  }

  void _release(Vector2 releaseVelocity, {required bool allowCommit}) {
    _dragging = false;
    _grab.setZero();
    _grabVel.setZero();
    parent.releaseDrag(this);
    parent.showCue(cell, null);
    priority = 1;
    _scaleSpring = SpringParams.pop;

    final dir = _axis;
    final stride = parent.cellStride;
    // Only the component along the locked axis carries over; the tile is
    // on a rail, so the sideways part of a sloppy flick is discarded.
    if (dir != null) {
      final vAlong =
          dir.dCol * releaseVelocity.x + dir.dRow * releaseVelocity.y;
      velocity.setValues(dir.dCol * vAlong, dir.dRow * vAlong);
      final along = dir.dCol * _drag.x + dir.dRow * _drag.y;
      // Where momentum would carry the tile, as a fraction of a cell.
      final projected = (along + vAlong * _projection) / stride;
      final commit =
          allowCommit &&
          parent.canMove(cell, dir) &&
          projected >= 0.5 &&
          along > stride * _slop &&
          vAlong > -stride * 2;
      _drag.setZero();
      _axis = null;
      _armed = false;
      if (commit) {
        // The board will call slideTo() with the result. Until then the
        // tile keeps springing towards home, so a rejected move still ends
        // up exactly in its cell.
        _motion = SpringParams.slide;
        game.onMoveRequested(Move.inDirection(cell, dir));
        return;
      }
    } else {
      velocity.setZero();
    }
    _drag.setZero();
    _axis = null;
    _armed = false;
    _motion = SpringParams.returnHome;
  }

  // ---- Commands from the board -------------------------------------------

  /// Glides to [to] carrying the current velocity, then calls [onArrive]
  /// when close enough to read as "landed".
  ///
  /// [delay] holds the tile still first (Quick Merge ripples pairs out one
  /// after another).
  void slideTo(Position to, {void Function()? onArrive, double delay = 0}) {
    if (_dragging) {
      _dragging = false;
      parent.releaseDrag(this);
      _drag.setZero();
      _grab.setZero();
      _grabVel.setZero();
    }
    cell = to;
    _motion = SpringParams.slide;
    _delay = delay;
    if (onArrive != null) {
      _onArrive = onArrive;
      _arriveTimeout = 0.35 + delay;
    }
  }

  /// Puts the tile exactly at rest in its cell, with no animation.
  void settle() {
    position.setFrom(home);
    velocity.setZero();
    _scale = 1;
    _scaleVel = 0;
    scale.setAll(1);
  }

  /// Bulge-and-wobble when this tile absorbs a merge. Bigger values pop
  /// harder (the impulse grows with log2 of the value).
  void pop(int newValue) {
    // Merges only ever grow a tile. With fast play a slow cascade merge can
    // land after a later, bigger one, so never step the value back.
    value = math.max(value, newValue);
    final tier = game.tierOf(newValue); // spawn base -> 1, 2^10 x -> 10
    _scaleSpring = SpringParams.pop;
    _scaleVel += 4.5 + tier * 0.45;
  }

  void spawnIn({double delay = 0}) {
    _delay = delay;
    _scale = 0;
    _scaleVel = 0;
    scale.setAll(0);
    _scaleSpring = SpringParams.pop;
  }

  /// Rejected move: knock towards [towards] and wobble back on a loose
  /// spring.
  void bonk(Direction? towards) {
    final d = towards ?? Direction.right;
    final kick = parent.cellStride * 3.2;
    velocity.setValues(d.dCol * kick, d.dRow * kick);
    _motion = SpringParams.bonk;
  }

  /// Gentle breathing pulse for hints.
  void pulse() {
    _scaleSpring = SpringParams.pop;
    _scaleVel += 2.2;
  }
}
