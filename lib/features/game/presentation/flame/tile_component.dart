import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flame/events.dart';
import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';

import '../../domain/domain.dart';
import 'board_component.dart';
import 'merge_path_game.dart';
import 'tile_painter.dart';

/// One numbered tile. Owns its look and its drag gesture; the board decides
/// whether a drag becomes a move.
class TileComponent extends PositionComponent
    with
        DragCallbacks,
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

  final Vector2 _dragDelta = Vector2.zero();
  Vector2 get home => parent.cellCenter(cell);

  static const _slide = 0.12;

  @override
  void render(Canvas canvas) {
    final theme = game.theme;
    TilePainter.paint(
      canvas,
      size.toRect(),
      theme,
      theme.colorFor(value),
      highlighted: highlighted,
    );
    _textPaintFor(theme.id)
        .render(canvas, '$value', size / 2, anchor: Anchor.center);
  }

  String? _textKey;
  TextPaint? _textPaint;

  TextPaint _textPaintFor(String themeId) {
    final key = '$themeId|$value|${size.x}';
    if (key == _textKey) return _textPaint!;
    final theme = game.theme;
    final digits = '$value'.length;
    final fontSize =
        size.x * (digits <= 2 ? 0.42 : (digits == 3 ? 0.34 : 0.27));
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

  // ---- Drag to merge ------------------------------------------------------

  @override
  void onDragStart(DragStartEvent event) {
    super.onDragStart(event);
    if (!game.inputEnabled) return;
    _dragDelta.setZero();
    priority = 10;
    _clearEffects<ScaleEffect>();
    add(ScaleEffect.to(Vector2.all(1.08), EffectController(duration: 0.08)));
  }

  @override
  void onDragUpdate(DragUpdateEvent event) {
    if (!game.inputEnabled) return;
    _dragDelta.add(event.localDelta);
    final dir = _direction(threshold: 0.12);
    // Follow the finger along the dominant axis, capped at half a cell.
    final max = parent.cellStride * 0.5;
    if (dir == null) {
      position = home;
    } else {
      final along = dir.dRow != 0 ? _dragDelta.y : _dragDelta.x;
      final d = along.clamp(-max, max);
      position = home + Vector2(dir.dCol * d.abs(), dir.dRow * d.abs());
    }
    parent.showCue(cell, _direction(threshold: 0.25));
  }

  @override
  void onDragEnd(DragEndEvent event) {
    super.onDragEnd(event);
    _finishDrag();
  }

  @override
  void onDragCancel(DragCancelEvent event) {
    super.onDragCancel(event);
    _dragDelta.setZero();
    _finishDrag();
  }

  void _finishDrag() {
    priority = 1;
    parent.showCue(cell, null);
    _clearEffects<ScaleEffect>();
    add(ScaleEffect.to(Vector2.all(1), EffectController(duration: 0.08)));
    final dir = _direction(threshold: 0.25);
    _dragDelta.setZero();
    snapHome();
    if (dir != null && game.inputEnabled) {
      game.onMoveRequested(Move.inDirection(cell, dir));
    }
  }

  Direction? _direction({required double threshold}) {
    final t = parent.cellStride * threshold;
    if (_dragDelta.length < t) return null;
    if (_dragDelta.x.abs() > _dragDelta.y.abs()) {
      return _dragDelta.x > 0 ? Direction.right : Direction.left;
    }
    return _dragDelta.y > 0 ? Direction.down : Direction.up;
  }

  // ---- Animations ---------------------------------------------------------

  void _clearEffects<T extends Effect>() {
    for (final e in children.whereType<T>().toList()) {
      e.removeFromParent();
    }
  }

  void snapHome() {
    _clearEffects<MoveEffect>();
    add(
      MoveToEffect(
        home,
        EffectController(duration: 0.1, curve: Curves.easeOut),
      ),
    );
  }

  void slideTo(Position to, {void Function()? onComplete}) {
    cell = to;
    _clearEffects<MoveEffect>();
    add(
      MoveToEffect(
        home,
        EffectController(duration: _slide, curve: Curves.easeOutCubic),
        onComplete: onComplete,
      ),
    );
  }

  /// Squash-and-stretch pop used when this tile absorbs a merge.
  void pop(int newValue) {
    value = newValue;
    _clearEffects<ScaleEffect>();
    scale = Vector2.all(1);
    add(
      SequenceEffect([
        ScaleEffect.to(
          Vector2.all(1.22),
          EffectController(duration: 0.08, curve: Curves.easeOut),
        ),
        ScaleEffect.to(Vector2(0.94, 1.04), EffectController(duration: 0.07)),
        ScaleEffect.to(
          Vector2.all(1),
          EffectController(duration: 0.1, curve: Curves.elasticOut),
        ),
      ]),
    );
  }

  void spawnIn({double delay = 0}) {
    scale = Vector2.zero();
    add(
      ScaleEffect.to(
        Vector2.all(1),
        EffectController(
          duration: 0.18,
          startDelay: delay,
          curve: Curves.easeOutBack,
        ),
      ),
    );
  }

  /// Horizontal shake for a rejected move.
  void shake() {
    _clearEffects<MoveEffect>();
    position = home;
    final a = size.x * 0.07;
    add(
      SequenceEffect([
        for (final dx in [a, -2 * a, 2 * a, -2 * a, a])
          MoveByEffect(Vector2(dx, 0), EffectController(duration: 0.04)),
      ]),
    );
  }

  /// Gentle pulse for hints.
  void pulse() {
    add(
      SequenceEffect([
        ScaleEffect.to(Vector2.all(1.1), EffectController(duration: 0.25)),
        ScaleEffect.to(Vector2.all(1), EffectController(duration: 0.25)),
      ], repeatCount: 3),
    );
  }
}
