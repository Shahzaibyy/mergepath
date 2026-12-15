import 'dart:ui';

import '../../../../core/theme/game_theme_config.dart';

/// Draws one tile in the active theme's style. Pure canvas code, so skins
/// need no image assets (sprites can replace this later per theme).
abstract final class TilePainter {
  static Color _shade(Color c, double amount) =>
      Color.lerp(c, const Color(0xFF000000), amount)!.withValues(alpha: c.a);

  static Color _tint(Color c, double amount) =>
      Color.lerp(c, const Color(0xFFFFFFFF), amount)!.withValues(alpha: c.a);

  static void paint(
    Canvas canvas,
    Rect rect,
    GameThemeConfig theme,
    Color base, {
    bool highlighted = false,
  }) {
    final r = Radius.circular(rect.shortestSide * theme.cornerRadius);
    final rr = RRect.fromRectAndRadius(rect, r);
    switch (theme.tileStyle) {
      case TileStyle.gummy:
        _gummy(canvas, rect, rr, r, base);
      case TileStyle.glass:
        _glass(canvas, rect, rr, r, base);
      case TileStyle.wood:
        _wood(canvas, rect, rr, r, base);
      case TileStyle.flatGlow:
        _glow(canvas, rect, rr, base);
      case TileStyle.celShaded:
        _cel(canvas, rect, rr, r, base, theme.outlineColor);
    }
    if (highlighted) {
      canvas.drawRRect(
        rr.inflate(rect.width * 0.04),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = rect.width * 0.05
          ..color = const Color(0xFFFFFFFF),
      );
    }
  }

  static void _gummy(Canvas c, Rect rect, RRect rr, Radius r, Color base) {
    final depth = rect.height * 0.08;
    // Soft drop shadow + darker "side" for a squishy 3D look.
    c.drawRRect(
      rr.shift(Offset(0, depth * 1.4)),
      Paint()
        ..color = _shade(base, 0.5).withValues(alpha: 0.25)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, depth),
    );
    c.drawRRect(
      rr.shift(Offset(0, depth)),
      Paint()..color = _shade(base, 0.18),
    );
    c.drawRRect(
      rr,
      Paint()
        ..shader = Gradient.linear(rect.topCenter, rect.bottomCenter, [
          _tint(base, 0.18),
          base,
        ]),
    );
    // Glossy highlight in the top-left.
    final gloss = Rect.fromLTWH(
      rect.left + rect.width * 0.12,
      rect.top + rect.height * 0.08,
      rect.width * 0.32,
      rect.height * 0.12,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(gloss, Radius.circular(gloss.height)),
      Paint()..color = const Color(0x99FFFFFF),
    );
  }

  static void _glass(Canvas c, Rect rect, RRect rr, Radius r, Color base) {
    c.drawRRect(
      rr.shift(Offset(0, rect.height * 0.05)),
      Paint()
        ..color = const Color(0x22000000)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, rect.height * 0.06),
    );
    c.drawRRect(
      rr,
      Paint()
        ..shader = Gradient.linear(rect.topLeft, rect.bottomRight, [
          _tint(base, 0.35),
          base,
        ]),
    );
    final sheen = Path()
      ..moveTo(rect.left, rect.top + rect.height * 0.55)
      ..lineTo(rect.left + rect.width * 0.55, rect.top)
      ..lineTo(rect.left + rect.width * 0.8, rect.top)
      ..lineTo(rect.left, rect.top + rect.height * 0.8)
      ..close();
    c.save();
    c.clipRRect(rr);
    c.drawPath(sheen, Paint()..color = const Color(0x33FFFFFF));
    c.restore();
    c.drawRRect(
      rr.deflate(1),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = rect.width * 0.035
        ..color = const Color(0xCCFFFFFF),
    );
  }

  static void _wood(Canvas c, Rect rect, RRect rr, Radius r, Color base) {
    final depth = rect.height * 0.07;
    c.drawRRect(
      rr.shift(Offset(depth * 0.6, depth)),
      Paint()..color = const Color(0x55000000),
    );
    c.drawRRect(rr, Paint()..color = base);
    c.save();
    c.clipRRect(rr);
    final grain = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = rect.width * 0.012
      ..color = _shade(base, 0.12);
    for (var i = 1; i < 6; i++) {
      final y = rect.top + rect.height * i / 6;
      final path = Path()
        ..moveTo(rect.left, y)
        ..quadraticBezierTo(
          rect.center.dx,
          y + (i.isEven ? 1 : -1) * rect.height * 0.04,
          rect.right,
          y,
        );
      c.drawPath(path, grain);
    }
    c.restore();
    // Bevel: light top-left edge, dark bottom-right edge.
    final inset = rect.width * 0.06;
    c.drawRRect(
      rr.deflate(inset / 2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = inset
        ..shader = Gradient.linear(
          rect.topLeft,
          rect.bottomRight,
          [
            const Color(0x55FFFFFF),
            const Color(0x00000000),
            const Color(0x44000000),
          ],
          [0, 0.5, 1],
        ),
    );
  }

  static void _glow(Canvas c, Rect rect, RRect rr, Color base) {
    c.drawRRect(
      rr,
      Paint()
        ..color = base.withValues(alpha: 0.55)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, rect.width * 0.12),
    );
    c.drawRRect(rr, Paint()..color = base);
  }

  static void _cel(
    Canvas c,
    Rect rect,
    RRect rr,
    Radius r,
    Color base,
    Color outline,
  ) {
    final stroke = rect.width * 0.06;
    c.drawRRect(rr.shift(Offset(0, stroke)), Paint()..color = outline);
    c.drawRRect(rr, Paint()..color = base);
    // Hard-edged shadow band on the bottom third.
    c.save();
    c.clipRRect(rr);
    c.drawRect(
      Rect.fromLTRB(
        rect.left,
        rect.top + rect.height * 0.68,
        rect.right,
        rect.bottom,
      ),
      Paint()..color = _shade(base, 0.16),
    );
    c.drawCircle(
      Offset(rect.left + rect.width * 0.25, rect.top + rect.height * 0.22),
      rect.width * 0.07,
      Paint()..color = const Color(0xCCFFFFFF),
    );
    c.restore();
    c.drawRRect(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = outline,
    );
  }
}
