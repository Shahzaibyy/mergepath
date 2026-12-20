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
      case TileStyle.dragon:
        _dragon(canvas, rect, rr, base);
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

  static const _goldLight = Color(0xFFFFE9A6);
  static const _gold = Color(0xFFE0A93B);
  static const _goldDark = Color(0xFF8A5A12);

  /// Dragon scale: a domed body, rows of overlapping scales (each a
  /// half-disc with a darker lower edge, offset by half a scale on odd
  /// rows like real scales), a gold rim and a gem at the top.
  static void _dragon(Canvas c, Rect rect, RRect rr, Color base) {
    final w = rect.width;
    c.drawRRect(
      rr.shift(Offset(0, w * 0.06)),
      Paint()
        ..color = const Color(0x88000000)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.05),
    );
    c.drawRRect(
      rr,
      Paint()
        ..shader = Gradient.radial(
          Offset(rect.left + w * 0.35, rect.top + w * 0.3),
          w * 0.9,
          [_tint(base, 0.28), base, _shade(base, 0.35)],
          [0, 0.55, 1],
        ),
    );
    c.save();
    c.clipRRect(rr);
    final s = w / 4.2; // scale width
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.018
      ..color = _shade(base, 0.4).withValues(alpha: 0.55);
    final shine = Paint()..color = _tint(base, 0.35).withValues(alpha: 0.22);
    var row = 0;
    for (var y = rect.top - s * 0.2; y < rect.bottom + s; y += s * 0.55) {
      final offset = row.isOdd ? s / 2 : 0.0;
      for (var x = rect.left - s + offset; x < rect.right + s; x += s) {
        final arc = Rect.fromCenter(
          center: Offset(x + s / 2, y),
          width: s,
          height: s,
        );
        c.drawArc(arc.deflate(s * 0.18), 0.4, 2.3, false, shine);
        c.drawArc(arc, 0, 3.14159, false, edge);
      }
      row++;
    }
    c.restore();
    // Gold rim with a light top edge and a dark bottom edge.
    c.drawRRect(
      rr.deflate(w * 0.025),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.05
        ..shader = Gradient.linear(
          rect.topLeft,
          rect.bottomRight,
          [_goldLight, _gold, _goldDark],
          [0, 0.45, 1],
        ),
    );
    // Gem on the top edge.
    final g = w * 0.07;
    final gem = Path()
      ..moveTo(rect.center.dx, rect.top - g * 0.2)
      ..lineTo(rect.center.dx + g, rect.top + g)
      ..lineTo(rect.center.dx, rect.top + g * 2.2)
      ..lineTo(rect.center.dx - g, rect.top + g)
      ..close();
    c.drawPath(gem, Paint()..color = _gold);
    c.drawPath(
      gem,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.012
        ..color = _goldDark,
    );
    // Gloss.
    final gloss = Rect.fromLTWH(
      rect.left + w * 0.14,
      rect.top + w * 0.12,
      w * 0.3,
      w * 0.1,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(gloss, Radius.circular(gloss.height)),
      Paint()..color = const Color(0x55FFFFFF),
    );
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
