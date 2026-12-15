import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/particles.dart';

import '../../domain/domain.dart';
import 'merge_path_game.dart';
import 'tile_component.dart';

enum CueKind { merge, slide, blocked }

/// The board: background, cell slots, drag cues, tiles and juice.
/// Centred on the world origin so the camera just looks at (0, 0).
class BoardComponent extends PositionComponent
    with HasGameReference<MergePathGame> {
  BoardComponent({required this.gridSize, this.cellSize = 100, this.gap = 12})
    : super(anchor: Anchor.center) {
    size = Vector2.all(extentFor(gridSize, cellSize, gap));
  }

  static double extentFor(int n, double cell, double gap) =>
      n * cell + (n + 1) * gap;

  final int gridSize;
  final double cellSize;
  final double gap;

  final Map<int, TileComponent> _tilesById = {};
  final Map<Position, TileComponent> _tilesByCell = {};
  final _rng = math.Random();

  Position? _cueFrom;
  Direction? _cueDir;
  Move? _hint;
  double _hintTime = 0;

  double get cellStride => cellSize + gap;

  Vector2 cellCenter(Position p) => Vector2(
    gap + p.col * cellStride + cellSize / 2,
    gap + p.row * cellStride + cellSize / 2,
  );

  Rect _cellRect(Position p) => Rect.fromCenter(
    center: cellCenter(p).toOffset(),
    width: cellSize,
    height: cellSize,
  );

  @override
  void render(Canvas canvas) {
    final t = game.theme;
    final outer = RRect.fromRectAndRadius(
      size.toRect(),
      Radius.circular(gap * 2.4),
    );
    canvas.drawRRect(
      outer.shift(Offset(0, gap * 0.6)),
      Paint()
        ..color = const Color(0x1A000000)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, gap),
    );
    canvas.drawRRect(outer, Paint()..color = t.boardColor);
    final slot = Paint()..color = t.slotColor;
    for (var r = 0; r < gridSize; r++) {
      for (var c = 0; c < gridSize; c++) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            _cellRect(Position(r, c)),
            Radius.circular(cellSize * t.cornerRadius),
          ),
          slot,
        );
      }
    }
    _renderCue(canvas);
    _renderHint(canvas);
  }

  /// Directional merge cue: tints the target cell while dragging.
  void _renderCue(Canvas canvas) {
    final from = _cueFrom;
    final dir = _cueDir;
    if (from == null || dir == null) return;
    final to = from + dir;
    if (to.row < 0 || to.col < 0 || to.row >= gridSize || to.col >= gridSize) {
      return;
    }
    final kind = cueFor(from, to);
    final t = game.theme;
    final color = switch (kind) {
      CueKind.merge => t.success,
      CueKind.slide => t.info,
      CueKind.blocked => t.danger,
    };
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        _cellRect(to).inflate(gap * 0.35),
        Radius.circular(cellSize * t.cornerRadius * 1.1),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = gap * 0.45
        ..color = color.withValues(alpha: 0.9),
    );
  }

  void _renderHint(Canvas canvas) {
    final h = _hint;
    if (h == null) return;
    final a = cellCenter(h.from).toOffset();
    final b = cellCenter(h.to).toOffset();
    final alpha = 0.55 + 0.45 * math.sin(_hintTime * 6).abs();
    final paint = Paint()
      ..color = game.theme.info.withValues(alpha: alpha)
      ..strokeWidth = gap * 0.7
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    // Curved arrow like the mockups' "drag to merge" cue.
    final mid = Offset.lerp(a, b, 0.5)!;
    final normal = Offset(-(b.dy - a.dy), b.dx - a.dx) * 0.25;
    final path = Path()
      ..moveTo(a.dx, a.dy)
      ..quadraticBezierTo(mid.dx + normal.dx, mid.dy + normal.dy, b.dx, b.dy);
    canvas.drawPath(path, paint);
    canvas.drawCircle(b, gap * 0.8, Paint()..color = paint.color);
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (_hint != null) {
      _hintTime += dt;
      if (_hintTime > 3) clearHint();
    }
  }

  CueKind cueFor(Position from, Position to) {
    final a = _tilesByCell[from];
    final b = _tilesByCell[to];
    if (a == null) return CueKind.blocked;
    if (b == null) return CueKind.slide;
    return a.value == b.value ? CueKind.merge : CueKind.blocked;
  }

  void showCue(Position from, Direction? dir) {
    _cueFrom = dir == null ? null : from;
    _cueDir = dir;
  }

  // ---- Commands from the game cubit ---------------------------------------

  void sync(Board board) {
    clearHint();
    for (final t in _tilesById.values) {
      t.removeFromParent();
    }
    _tilesById.clear();
    _tilesByCell.clear();
    for (final (p, tile) in board.tiles) {
      _addTile(tile.id, tile.value, p);
    }
  }

  TileComponent _addTile(int id, int value, Position p) {
    final c = TileComponent(
      tileId: id,
      value: value,
      cell: p,
      position: cellCenter(p),
      size: cellSize,
    )..priority = 1;
    _tilesById[id] = c;
    _tilesByCell[p] = c;
    add(c);
    return c;
  }

  void animate(List<BoardEvent> events) {
    clearHint();
    for (final e in events) {
      switch (e) {
        case TileMoved(:final tileId, :final from, :final to):
          final t = _tilesById[tileId];
          if (t == null) continue;
          _tilesByCell.remove(from);
          _tilesByCell[to] = t;
          t.slideTo(to);
        case TilesMerged(
          :final consumedId,
          :final survivorId,
          :final from,
          :final at,
          :final newValue,
        ):
          final consumed = _tilesById.remove(consumedId);
          final survivor = _tilesById[survivorId];
          _tilesByCell.remove(from);
          if (consumed == null || survivor == null) continue;
          consumed.priority = 5;
          consumed.slideTo(
            at,
            onComplete: () {
              consumed.removeFromParent();
              survivor.pop(newValue);
              _burst(at, game.theme.colorFor(newValue), big: newValue >= 64);
            },
          );
        case TileSpawned(:final tileId, :final at, :final value):
          _addTile(tileId, value, at).spawnIn(delay: 0.14);
      }
    }
  }

  void reject(Position from) => _tilesByCell[from]?.shake();

  void showHint(Move move) {
    _hint = move;
    _hintTime = 0;
    _tilesByCell[move.from]?.pulse();
  }

  void clearHint() {
    _hint = null;
    _hintTime = 0;
  }

  /// Particle juice on merge.
  void _burst(Position at, Color color, {bool big = false}) {
    final count = big ? 26 : 14;
    final paint = Paint()..color = color;
    final white = Paint()..color = const Color(0xFFFFFFFF);
    add(
      ParticleSystemComponent(
        position: cellCenter(at),
        priority: 20,
        particle: Particle.generate(
          count: count,
          lifespan: big ? 0.7 : 0.5,
          generator: (i) {
            final angle = _rng.nextDouble() * math.pi * 2;
            final speed = cellSize * (1.5 + _rng.nextDouble() * 2.5);
            return AcceleratedParticle(
              speed: Vector2(math.cos(angle), math.sin(angle)) * speed,
              acceleration: Vector2(0, cellSize * 6),
              child: CircleParticle(
                radius: cellSize * (0.03 + _rng.nextDouble() * 0.04),
                paint: i.isEven ? paint : white,
              ),
            );
          },
        ),
      ),
    );
  }
}
