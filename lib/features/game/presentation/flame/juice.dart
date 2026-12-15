import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/painting.dart' show TextStyle, FontWeight, Shadow;

/// Floating "+128" / "COMBO x3" text.
///
/// It is thrown upwards and slowed by constant deceleration, like a ball at
/// the top of its arc: `y(t) = v₀t - ½at²` with `a = v₀ / life`, so it comes
/// to rest exactly as it fades out.
class ScorePopup extends PositionComponent {
  ScorePopup({
    required this.text,
    required super.position,
    required this.color,
    required this.fontSize,
    required this.rise,
    this.life = 0.75,
  }) : super(anchor: Anchor.center, priority: 30);

  final String text;
  final Color color;
  final double fontSize;

  /// Total distance travelled upwards.
  final double rise;
  final double life;

  double _t = 0;
  late final Vector2 _origin = position.clone();
  late final TextPaint _paint = TextPaint(
    style: TextStyle(
      fontSize: fontSize,
      fontWeight: FontWeight.w900,
      color: color,
      shadows: const [
        Shadow(color: Color(0x66000000), offset: Offset(0, 2), blurRadius: 3),
      ],
    ),
  );

  @override
  void update(double dt) {
    _t += dt;
    if (_t >= life) {
      removeFromParent();
      return;
    }
    // Distance covered with v₀ = 2·rise/life and a = v₀/life.
    final u = _t / life;
    position.setValues(_origin.x, _origin.y - rise * (2 * u - u * u));
    // Overshoot pop-in for the first 15% of the life.
    final s = u < 0.15 ? 0.6 + 0.6 * math.sin(u / 0.15 * math.pi / 2) : 1.0;
    scale.setAll(s > 1.2 ? 1.2 : s);
  }

  @override
  void render(Canvas canvas) {
    final u = (_t / life).clamp(0.0, 1.0);
    // Fade with ease-in: stays solid most of the time, then drops away.
    final alpha = 1 - u * u * u;
    canvas.saveLayer(
      null,
      Paint()..color = Color.fromRGBO(0, 0, 0, alpha.clamp(0.0, 1.0)),
    );
    _paint.render(canvas, text, Vector2.zero(), anchor: Anchor.center);
    canvas.restore();
  }
}

/// Expanding ring for bigger merges. The radius follows an ease-out cubic,
/// `r = R·(1-(1-u)³)`, fast at first like a real pressure wave, while the
/// stroke thins and fades.
class ShockwaveComponent extends PositionComponent {
  ShockwaveComponent({
    required super.position,
    required this.color,
    required this.maxRadius,
    this.life = 0.45,
  }) : super(anchor: Anchor.center, priority: 19);

  final Color color;
  final double maxRadius;
  final double life;
  double _t = 0;

  @override
  void update(double dt) {
    _t += dt;
    if (_t >= life) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    final u = (_t / life).clamp(0.0, 1.0);
    final inv = 1 - u;
    final r = maxRadius * (1 - inv * inv * inv);
    canvas.drawCircle(
      Offset.zero,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = maxRadius * 0.12 * inv + 1
        ..color = color.withValues(alpha: 0.8 * inv),
    );
  }
}
