import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/particles.dart';

import '../../../../core/widgets/widgets.dart' show formatNumber;
import '../../application/callouts.dart';
import '../../domain/domain.dart';
import 'juice.dart';
import 'merge_path_game.dart';
import 'spring.dart';
import 'tile_component.dart';

enum CueKind { merge, slide, blocked }

/// The board: background, cell slots, drag cues, tiles and juice.
/// Centred on the world origin so the camera just looks at (0, 0).
class BoardComponent extends PositionComponent
    with HasGameReference<MergePathGame> {
  BoardComponent({
    required this.gridSize,
    this.goal = 0,
    this.cellSize = 100,
    this.gap = 12,
  }) : super(anchor: Anchor.center) {
    size = Vector2.all(extentFor(gridSize, cellSize, gap));
  }

  static double extentFor(int n, double cell, double gap) =>
      n * cell + (n + 1) * gap;

  final int gridSize;

  /// Level goal; tiles one merge away from it glow.
  final int goal;
  final double cellSize;
  final double gap;

  final Map<int, TileComponent> _tilesById = {};

  /// Rocks and ice on screen (cells not listed are open).
  final Map<Position, int> _walls = {};
  final Map<Position, TileComponent> _tilesByCell = {};

  /// Every tile this board created and has not removed yet, including ones
  /// still waiting to be mounted and ones flying into a merge. Flame adds
  /// children on the next tick, so `children` alone misses a tile spawned
  /// in the same frame as an undo, which used to leave a ghost tile.
  final Set<TileComponent> _owned = {};
  final _rng = math.Random();

  Position? _cueFrom;
  Direction? _cueDir;
  Move? _hint;
  double _hintTime = 0;
  double _clock = 0;
  double _idle = 0;
  TileComponent? _activeDrag;

  // Board shake: a 2D spring on the board's offset from the origin.
  final Vector2 _shakeVel = Vector2.zero();

  double get cellStride => cellSize + gap;

  /// How long the player has been idle before the board nudges a pair.
  static const idleNudgeAfter = 12.0;

  Vector2 cellCenter(Position p) => Vector2(
    gap + p.col * cellStride + cellSize / 2,
    gap + p.row * cellStride + cellSize / 2,
  );

  Rect _cellRect(Position p) => Rect.fromCenter(
    center: cellCenter(p).toOffset(),
    width: cellSize,
    height: cellSize,
  );

  /// Tiles currently on the board (excludes tiles flying into a merge).
  Iterable<TileComponent> get tiles => _tilesById.values;

  TileComponent? tileAt(Position p) => _tilesByCell[p];

  /// True while any tile is still moving or being dragged.
  bool get isAnimating => _owned.any((t) => t.isMoving || t.dying);

  // ---- Drag ownership: one finger moves one tile at a time ---------------

  bool claimDrag(TileComponent t) {
    if (_activeDrag != null && _activeDrag != t) return false;
    _activeDrag = t;
    _idle = 0;
    clearHint();
    return true;
  }

  void releaseDrag(TileComponent t) {
    if (_activeDrag == t) _activeDrag = null;
  }

  bool _inBounds(Position p) =>
      p.row >= 0 && p.col >= 0 && p.row < gridSize && p.col < gridSize;

  /// Whether the tile at [from] may move one step in [dir].
  bool canMove(Position from, Direction dir) {
    final to = from + dir;
    if (!_inBounds(to)) return false;
    return cueFor(from, to) != CueKind.blocked;
  }

  CueKind cueFor(Position from, Position to) {
    if ((_walls[to] ?? Wall.open) != Wall.open) return CueKind.blocked;
    if (game.gravity && from.row != to.row) return CueKind.blocked;
    final a = _tilesByCell[from];
    final b = _tilesByCell[to];
    if (a == null) return CueKind.blocked;
    if (b == null) return CueKind.slide;
    if (a.value == b.value) return CueKind.merge;
    // Gravity: it hops onto that stack if there is room above.
    if (game.gravity) {
      for (var r = to.row - 1; r >= 0; r--) {
        final p = Position(r, to.col);
        if ((_walls[p] ?? Wall.open) != Wall.open) break;
        if (_tilesByCell[p] == null) return CueKind.slide;
      }
    }
    return CueKind.blocked;
  }

  void showCue(Position from, Direction? dir) {
    _cueFrom = dir == null ? null : from;
    _cueDir = dir;
  }

  // ---- Rendering ---------------------------------------------------------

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
    for (final e in _walls.entries) {
      _renderWall(canvas, _cellRect(e.key), e.value);
    }
    _renderNearGoal(canvas);
    _renderCue(canvas);
    _renderHint(canvas);
  }

  /// Rocks: a domed grey stone with a few darker pits. Ice: a translucent
  /// block with frost streaks; a cracked block once it has one hit left on
  /// a two-hit board, so progress is visible.
  void _renderWall(Canvas canvas, Rect rect, int wall) {
    final w = rect.width;
    final rr = RRect.fromRectAndRadius(
      rect.deflate(w * 0.04),
      Radius.circular(w * 0.22),
    );
    if (wall == Wall.rock) {
      canvas.drawRRect(
        rr.shift(Offset(0, w * 0.05)),
        Paint()..color = const Color(0xFF4A4F57),
      );
      canvas.drawRRect(
        rr,
        Paint()
          ..shader = Gradient.radial(
            rect.topLeft + Offset(w * 0.35, w * 0.3),
            w * 0.9,
            [const Color(0xFFB9BEC6), const Color(0xFF7C838E)],
          ),
      );
      final pit = Paint()..color = const Color(0x55333840);
      canvas.drawCircle(
        rect.topLeft + Offset(w * 0.68, w * 0.36),
        w * 0.07,
        pit,
      );
      canvas.drawCircle(
        rect.topLeft + Offset(w * 0.34, w * 0.66),
        w * 0.05,
        pit,
      );
      canvas.drawCircle(
        rect.topLeft + Offset(w * 0.62, w * 0.7),
        w * 0.04,
        pit,
      );
      canvas.drawRRect(
        rr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.03
          ..color = const Color(0x66FFFFFF),
      );
      return;
    }
    final strong = wall >= 2;
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = Gradient.linear(rect.topLeft, rect.bottomRight, [
          Color(strong ? 0xEEDFF6FF : 0xCCE6F7FF),
          Color(strong ? 0xEE8FD0F5 : 0xCCA9DDF7),
        ]),
    );
    final frost = Paint()
      ..color = const Color(0xAAFFFFFF)
      ..strokeWidth = w * 0.05
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      rect.topLeft + Offset(w * 0.22, w * 0.3),
      rect.topLeft + Offset(w * 0.42, w * 0.18),
      frost,
    );
    canvas.drawLine(
      rect.topLeft + Offset(w * 0.2, w * 0.48),
      rect.topLeft + Offset(w * 0.5, w * 0.3),
      frost..strokeWidth = w * 0.035,
    );
    if (!strong) {
      // Cracks: it will break on the next merge beside it.
      final crack = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.025
        ..color = const Color(0xCC4A90B8);
      canvas.drawPath(
        Path()
          ..moveTo(rect.left + w * 0.55, rect.top + w * 0.15)
          ..lineTo(rect.left + w * 0.48, rect.top + w * 0.45)
          ..lineTo(rect.left + w * 0.66, rect.top + w * 0.6)
          ..lineTo(rect.left + w * 0.58, rect.top + w * 0.86),
        crack,
      );
    }
    canvas.drawRRect(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * (strong ? 0.06 : 0.04)
        ..color = const Color(0xFFFFFFFF),
    );
  }

  /// A soft breathing halo under tiles that are one merge from the goal.
  void _renderNearGoal(Canvas canvas) {
    if (goal < 4) return;
    final half = goal ~/ 2;
    final breathe = 0.5 + 0.5 * math.sin(_clock * 3.2);
    for (final tile in _tilesById.values) {
      if (tile.value != half || tile.isDragging) continue;
      final rect = Rect.fromCenter(
        center: tile.position.toOffset(),
        width: cellSize,
        height: cellSize,
      ).inflate(gap * (0.3 + 0.25 * breathe));
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          rect,
          Radius.circular(cellSize * game.theme.cornerRadius * 1.15),
        ),
        Paint()
          ..color = const Color(0xFFFFC93C)
              .withValues(alpha: 0.35 + 0.35 * breathe)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, gap * 0.6),
      );
    }
  }

  /// Directional cue: outlines the target cell while dragging.
  void _renderCue(Canvas canvas) {
    final from = _cueFrom;
    final dir = _cueDir;
    if (from == null || dir == null) return;
    final to = from + dir;
    if (!_inBounds(to)) return;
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
    dt = math.min(dt, 1 / 20);
    _clock += dt;

    // Shake spring: the board rests at the origin.
    final (x, vx) = stepSpring(position.x, _shakeVel.x, dt, SpringParams.shake);
    final (y, vy) = stepSpring(position.y, _shakeVel.y, dt, SpringParams.shake);
    position.setValues(x, y);
    _shakeVel.setValues(vx, vy);

    if (_hint != null) {
      final before = _hintTime;
      _hintTime += dt;
      // Re-pulse the hinted tile once per second.
      if (before.floor() != _hintTime.floor()) {
        _tilesByCell[_hint!.from]?.pulse();
      }
      if (_hintTime > 4) clearHint();
    }

    if (game.inputEnabled && _activeDrag == null) {
      _idle += dt;
      if (_idle >= idleNudgeAfter) {
        _idle = 0;
        _nudgePair();
      }
    } else {
      _idle = 0;
    }
  }

  /// After a long idle, gently wiggle one pair that can merge.
  void _nudgePair() {
    for (final e in _tilesByCell.entries) {
      for (final d in const [Direction.right, Direction.down]) {
        final other = _tilesByCell[e.key + d];
        if (other != null && other.value == e.value.value) {
          e.value.pulse();
          other.pulse();
          return;
        }
      }
    }
  }

  /// Kicks the board in a random direction; [strength] in cell fractions.
  void shake(double strength) {
    final a = _rng.nextDouble() * math.pi * 2;
    final kick = cellStride * strength * 40;
    _shakeVel.add(Vector2(math.cos(a), math.sin(a)) * kick);
  }

  // ---- Commands from the game cubit ---------------------------------------

  void sync(Board board) {
    clearHint();
    _animSerial++;
    // Effects still queued from earlier moves belong to the old board.
    for (final timer in children.whereType<TimerComponent>().toList()) {
      timer.removeFromParent();
    }
    _activeDrag = null;
    _cueFrom = null;
    // Remove every tile child, including ones still flying into a merge, so
    // nothing can be left behind on top of the new board.
    for (final t in _owned) {
      t.removeFromParent();
    }
    _owned.clear();
    _tilesById.clear();
    _tilesByCell.clear();
    _walls.clear();
    for (final p in board.positions) {
      final w = board.wallAt(p);
      if (w != Wall.open) _walls[p] = w;
    }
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
    _owned.add(c);
    add(c);
    return c;
  }

  /// Seconds between pairs in a Quick Merge ripple.
  static const rippleStep = 0.055;

  /// Seconds between gravity waves (fall, chain merge, fall...).
  static const cascadeStep = 0.2;

  void animate(
    List<BoardEvent> events, {
    int combo = 0,
    bool quickMerge = false,
    bool blast = false,
    int timeBonusMs = 0,
    Board? after,
  }) {
    clearHint();
    _idle = 0;
    final serial = ++_animSerial;
    var merges = 0;
    var shattered = 0;
    // Gravity cascades: each wave waits for the one before to land.
    var wave = 0.0;
    for (final e in events) {
      switch (e) {
        case CascadeStep():
          wave += cascadeStep;
        case IceCracked(:final at, :final hitsLeft):
          _after(wave + 0.16, () {
            if (hitsLeft <= 0) {
              _walls.remove(at);
            } else {
              _walls[at] = hitsLeft;
            }
            _burst(at, const Color(0xFFBDE8FF), hitsLeft <= 0 ? 6 : 3);
            if (hitsLeft <= 0) {
              add(
                ShockwaveComponent(
                  position: cellCenter(at),
                  color: const Color(0xFFE6F7FF),
                  maxRadius: cellSize * 0.9,
                  life: 0.35,
                ),
              );
            }
          });
        case TileMoved(:final tileId, :final from, :final to):
          final t = _tilesById[tileId];
          if (t == null) continue;
          if (_tilesByCell[from] == t) _tilesByCell.remove(from);
          _tilesByCell[to] = t;
          t.slideTo(to, delay: wave);
        case TilesMerged(
          :final consumedId,
          :final survivorId,
          :final from,
          :final at,
          :final newValue,
          :final points,
        ):
          final consumed = _tilesById.remove(consumedId);
          final survivor = _tilesById[survivorId];
          if (_tilesByCell[from] == consumed) _tilesByCell.remove(from);
          if (consumed == null || survivor == null) {
            if (consumed != null) _discard(consumed);
            continue;
          }
          consumed
            ..dying = true
            ..priority = 5;
          if (consumed.isDragging) releaseDrag(consumed);
          // Events arrive sorted outwards from the biggest tile, so a fixed
          // step reads as a wave travelling across the board.
          final delay = wave + (quickMerge ? merges * rippleStep : 0.0);
          merges++;
          consumed.slideTo(
            at,
            delay: delay,
            onArrive: () {
              _discard(consumed);
              if (!survivor.isMounted) return;
              survivor.pop(newValue);
              _celebrate(
                at,
                newValue,
                points,
                quickMerge
                    ? 1
                    : (wave > 0 ? (wave / cascadeStep).ceil() + 1 : combo),
              );
            },
          );
        case TileSpawned(:final tileId, :final at, :final value):
          _addTile(tileId, value, at).spawnIn(delay: 0.12 + wave);
        case TileRemoved(:final tileId, :final at):
          final t = _tilesById.remove(tileId);
          if (_tilesByCell[at] == t) _tilesByCell.remove(at);
          if (t == null) continue;
          t.dying = true;
          // Shatters go off after the merge wave has landed.
          final delay = wave + merges * rippleStep + 0.12 + shattered * 0.05;
          shattered++;
          _after(delay, () {
            _discard(t);
            _shatter(at, game.colorFor(t.value));
          });
      }
    }
    if (after != null) {
      // Safety net: once everything has landed, make sure the screen shows
      // exactly [after]. Skipped if a newer move has started since.
      _after(wave + merges * rippleStep + 0.7, () {
        if (serial == _animSerial && !_matches(after)) sync(after);
      });
    }
    if (blast) {
      add(
        ShockwaveComponent(
          position: size / 2,
          color: game.theme.warning,
          maxRadius: size.x * 0.75,
          life: 0.6,
        ),
      );
      add(
        ScorePopup(
          text: 'BLAST!',
          position: size / 2,
          color: game.theme.warning,
          fontSize: cellSize * 0.6,
          rise: cellSize * 0.7,
          life: 1.1,
        ),
      );
      shake(0.05);
      _after(merges * rippleStep + 0.15, () => shake(0.04));
      return;
    }
    if (quickMerge && merges == 0 && shattered > 0) {
      // Hammer smash.
      shake(0.03);
      return;
    }
    if (quickMerge && merges > 0) {
      add(
        ShockwaveComponent(
          position: size / 2,
          color: game.theme.info,
          maxRadius: size.x * 0.62,
          life: 0.35 + merges * rippleStep,
        ),
      );
      add(
        ScorePopup(
          text: merges == 1 ? 'QUICK MERGE' : 'QUICK MERGE x$merges',
          position: size / 2,
          color: game.theme.info,
          fontSize: cellSize * 0.34,
          rise: cellSize * 0.6,
          life: 1.0,
        ),
      );
      shake(0.006 * math.min(merges, 6));
    }
    if (timeBonusMs > 0) {
      add(
        ScorePopup(
          text: '+${timeBonusMs ~/ 1000}s',
          position: Vector2(size.x / 2, cellSize * 0.4),
          color: game.theme.success,
          fontSize: cellSize * 0.32,
          rise: cellSize * 0.5,
        ),
      );
    }
  }

  int _animSerial = 0;

  /// Whether the tiles at rest on screen are exactly [board]'s tiles.
  bool _matches(Board board) {
    if (_owned.length != board.tiles.length) return false;
    for (final (p, tile) in board.tiles) {
      final c = _tilesByCell[p];
      if (c == null || c.tileId != tile.id || c.value != tile.value) {
        return false;
      }
      if (c.cell != p || c.isMoving) return false;
    }
    return true;
  }

  /// Runs [f] after [seconds] of game time (paused with the game).
  void _after(double seconds, void Function() f) {
    if (seconds <= 0) {
      f();
      return;
    }
    add(TimerComponent(period: seconds, removeOnFinish: true, onTick: f));
  }

  /// A tile explodes: shards in its colour plus a white flash ring.
  void _shatter(Position at, Color color) {
    _burst(at, color, 6);
    add(
      ShockwaveComponent(
        position: cellCenter(at),
        color: const Color(0xFFFFFFFF),
        maxRadius: cellSize * 0.8,
        life: 0.3,
      ),
    );
  }

  /// End of a won level: the leftover tiles pop one after another, each
  /// throwing a "+1" coin, like fireworks after the finale.
  void celebrateWin(List<Position> burst) {
    clearHint();
    _animSerial++; // the burst changes the board on purpose
    for (var i = 0; i < burst.length; i++) {
      final at = burst[i];
      _after(0.35 + i * 0.11, () {
        final t = _tilesByCell.remove(at);
        if (t != null) {
          _tilesById.remove(t.tileId);
          _discard(t);
          _shatter(at, game.colorFor(t.value));
        }
        add(
          ScorePopup(
            text: '+1 🪙',
            position: cellCenter(at),
            color: const Color(0xFFFFA000),
            fontSize: cellSize * 0.32,
            rise: cellSize * 1.1,
            life: 0.9,
          ),
        );
        game.onMergeLanded?.call(2, 1);
      });
    }
    _after(0.2, () => shake(0.02));
  }

  void _discard(TileComponent t) {
    _owned.remove(t);
    t.removeFromParent();
  }

  void reject(Move move) {
    final t = _tilesByCell[move.from];
    t?.bonk(move.direction);
  }

  void showHint(Move move) {
    _hint = move;
    _hintTime = 0;
    _tilesByCell[move.from]?.pulse();
  }

  void clearHint() {
    _hint = null;
    _hintTime = 0;
  }

  // ---- Juice -------------------------------------------------------------

  void _celebrate(Position at, int value, int scoreGained, int combo) {
    game.onMergeLanded?.call(value, combo);
    final color = game.colorFor(value);
    // Effects scale with the tile's tier within the level (spawn base = 1),
    // so a late level with big numbers isn't a constant earthquake.
    final tier = game.tierOf(value);
    _burst(at, color, tier);
    if (tier >= 5) {
      add(
        ShockwaveComponent(
          position: cellCenter(at),
          color: color,
          maxRadius: cellSize * (0.8 + tier * 0.08),
        ),
      );
    }
    if (tier >= 6) shake(0.012 * (tier - 5).clamp(1, 5));
    if (scoreGained > 0) {
      add(
        ScorePopup(
          text: '+${formatNumber(scoreGained)}',
          position: cellCenter(at) - Vector2(0, cellSize * 0.35),
          color: game.theme.textPrimary,
          fontSize: cellSize * 0.3,
          rise: cellSize * 0.9,
        ),
      );
    }
    if (combo >= 2) {
      add(
        ScorePopup(
          text: '${comboWord(combo)} x$combo',
          position: size / 2,
          color: game.theme.warning,
          fontSize: cellSize * (0.38 + math.min(combo, 6) * 0.03),
          rise: cellSize * 0.5,
          life: 0.9,
        ),
      );
    }
  }

  /// Particle burst on merge: count and speed grow with the tile's tier.
  void _burst(Position at, Color color, double tier) {
    final count = (8 + tier * 2.2).round();
    final paint = Paint()..color = color;
    final white = Paint()..color = const Color(0xFFFFFFFF);
    final gravity = cellSize * 7;
    add(
      ParticleSystemComponent(
        position: cellCenter(at),
        priority: 20,
        particle: Particle.generate(
          count: count,
          lifespan: 0.4 + tier * 0.03,
          generator: (i) {
            final angle = _rng.nextDouble() * math.pi * 2;
            final speed =
                cellSize * (1.4 + _rng.nextDouble() * (1.6 + tier * 0.15));
            return AcceleratedParticle(
              speed: Vector2(math.cos(angle), math.sin(angle)) * speed,
              acceleration: Vector2(0, gravity),
              child: CircleParticle(
                radius: cellSize * (0.025 + _rng.nextDouble() * 0.04),
                paint: i.isEven ? paint : white,
              ),
            );
          },
        ),
      ),
    );
  }
}
