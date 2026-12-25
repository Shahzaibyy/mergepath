import 'dart:math' as math;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/ads/banner_slot.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';
import '../game/domain/domain.dart';
import 'progress_cubit.dart';
import 'progress_repository.dart';

/// Level Map: the levels of one difficulty as stops on a winding path,
/// Level 1 at the bottom, plus the win-streak card with the Streak Level.
class LevelMapScreen extends StatefulWidget {
  const LevelMapScreen({super.key, this.initial});
  final Difficulty? initial;

  @override
  State<LevelMapScreen> createState() => _LevelMapScreenState();
}

class _LevelMapScreenState extends State<LevelMapScreen> {
  late Difficulty _d =
      widget.initial ?? context.read<ProgressCubit>().state.lastDifficulty;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToCurrent());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Centres the current level in the viewport.
  void _scrollToCurrent({bool animate = false}) {
    if (!mounted || !_scroll.hasClients) return;
    final p = context.read<ProgressCubit>().state;
    final index = p.currentLevel(_d).number - 1;
    final pos = _scroll.position;
    final target = (_PathLayout.offsetOf(index) - pos.viewportDimension / 2)
        .clamp(0.0, pos.maxScrollExtent);
    if (animate) {
      _scroll.animateTo(
        target,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
      );
    } else {
      _scroll.jumpTo(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return Scaffold(
      body: GameBackground(
        child: SafeArea(
          child: BlocBuilder<ProgressCubit, PlayerProgress>(
            builder: (context, p) {
              return Column(
                children: [
                  ScreenHeader(
                    title: 'Level Map',
                    trailing: Text(
                      '★${p.totalStars}',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        color: t.warning,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: PillTabs<Difficulty>(
                      values: Difficulty.values,
                      selected: _d,
                      labelOf: (d) => d.label,
                      colorOf: (d) => t.accentFor(d.index),
                      onChanged: (d) {
                        setState(() => _d = d);
                        context.read<ProgressCubit>().selectDifficulty(d);
                        WidgetsBinding.instance.addPostFrameCallback(
                          (_) => _scrollToCurrent(animate: true),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: StreakCard(progress: p),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: _PathMap(
                      difficulty: _d,
                      progress: p,
                      controller: _scroll,
                    ),
                  ),
                  const BannerSlot(),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Win streak 3/5 and the Streak Level node: locked with a progress ring
/// until the streak is complete, then glowing and playable.
class StreakCard extends StatelessWidget {
  const StreakCard({super.key, required this.progress});
  final PlayerProgress progress;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    final unlocked = progress.streakUnlocked;
    final mode = progress.nextStreakMode;
    final need = StreakLevels.winsNeeded;
    final (title, detail, icon) = switch (mode) {
      GameMode.timeAttack => (
        'Time Attack',
        'Reach 512 on a 4×4 Hard board in '
            '${StreakLevels.timeAttackSeconds ~/ 60}:00',
        Icons.timer_rounded,
      ),
      _ => (
        'One Big Block',
        'Merge a 5×5 board down to a single 1024',
        Icons.view_module_rounded,
      ),
    };
    void play() => Navigator.pushNamed(
      context,
      Routes.game,
      arguments: progress.nextStreakLevel,
    );
    return Semantics(
      button: unlocked,
      label: unlocked
          ? 'Streak level: $title, unlocked'
          : 'Streak level: $title, locked, ${progress.winStreak} of $need wins',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: unlocked ? play : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: unlocked ? t.warning : t.surface.withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(
                color: unlocked
                    ? t.warning.withValues(alpha: 0.45)
                    : const Color(0x14000000),
                blurRadius: unlocked ? 18 : 8,
              ),
            ],
          ),
          child: Row(
            children: [
              _StreakNode(
                count: progress.winStreak,
                total: need,
                unlocked: unlocked,
                icon: icon,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      unlocked ? 'STREAK LEVEL UNLOCKED' : 'STREAK LEVEL',
                      style: TextStyle(
                        fontSize: 11,
                        letterSpacing: 0.8,
                        fontWeight: FontWeight.w900,
                        color: unlocked ? Colors.white70 : t.textSecondary,
                      ),
                    ),
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        color: unlocked ? Colors.white : t.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      unlocked
                          ? detail
                          : 'Win $need levels in a row • '
                                '${progress.winStreak}/$need',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: unlocked ? Colors.white : t.textSecondary,
                      ),
                    ),
                    if (!unlocked) ...[
                      const SizedBox(height: 6),
                      StreakPips(
                        count: progress.winStreak,
                        total: need,
                        size: 18,
                      ),
                    ],
                  ],
                ),
              ),
              if (unlocked)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    'PLAY',
                    style: TextStyle(
                      color: t.warning,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StreakNode extends StatelessWidget {
  const _StreakNode({
    required this.count,
    required this.total,
    required this.unlocked,
    required this.icon,
  });
  final int count;
  final int total;
  final bool unlocked;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return SizedBox.square(
      dimension: 58,
      child: Stack(
        alignment: Alignment.center,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(end: count / total),
            duration: const Duration(milliseconds: 600),
            curve: Curves.easeOutBack,
            builder: (_, v, _) => CircularProgressIndicator(
              value: v.clamp(0.0, 1.0),
              strokeWidth: 5,
              strokeCap: StrokeCap.round,
              backgroundColor: unlocked ? Colors.white30 : t.slotColor,
              color: unlocked ? Colors.white : t.warning,
              constraints: const BoxConstraints.tightFor(width: 58, height: 58),
            ),
          ),
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: unlocked ? Colors.white : t.slotColor,
            ),
            child: Icon(
              unlocked ? icon : Icons.lock_rounded,
              color: unlocked ? t.warning : t.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Geometry of the winding path. Nodes sit on a sine wave,
/// `x = A·sin(i·π/2.5)`, so every 5 levels make one full S-bend.
abstract final class _PathLayout {
  static const spacing = 104.0;
  static const padTop = 56.0;
  static const padBottom = 72.0;

  static double height(int n) => padTop + padBottom + (n - 1) * spacing;

  /// Distance of node [i] from the bottom of the scroll content (the
  /// scroll offset that puts it at the bottom edge, since the view is
  /// reversed).
  static double offsetOf(int i) => padBottom + i * spacing;

  static Offset centre(int i, int n, double width) {
    final amp = math.min(width * 0.28, 120.0);
    final x = width / 2 + amp * math.sin(i * math.pi / 2.5);
    final y = height(n) - offsetOf(i);
    return Offset(x, y);
  }
}

class _PathMap extends StatelessWidget {
  const _PathMap({
    required this.difficulty,
    required this.progress,
    required this.controller,
  });
  final Difficulty difficulty;
  final PlayerProgress progress;
  final ScrollController controller;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    final levels = LevelCatalog.levelsFor(difficulty);
    final current = progress.currentLevel(difficulty);
    final done = levels.where(progress.isCompleted).length;
    final n = levels.length;
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        return SingleChildScrollView(
          controller: controller,
          reverse: true,
          child: SizedBox(
            width: w,
            height: _PathLayout.height(n),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _PathPainter(
                      count: n,
                      reached: done,
                      done: t.success,
                      todo: t.slotColor,
                    ),
                  ),
                ),
                for (var world = 1; world < LevelCatalog.worlds; world++)
                  _WorldBanner.at(
                    world,
                    _PathLayout.centre(
                      world * LevelCatalog.levelsPerWorld,
                      n,
                      w,
                    ).dy,
                    _PathLayout.spacing,
                  ),
                for (final l in levels)
                  _positioned(
                    _PathLayout.centre(l.number - 1, n, w),
                    _LevelNode(
                      level: l,
                      stars: progress.starsFor(l),
                      unlocked: progress.isUnlocked(l),
                      isCurrent: l == current && !progress.isCompleted(l),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  static Widget _positioned(Offset c, Widget child) => Positioned(
    left: c.dx - _LevelNode.width / 2,
    top: c.dy - _LevelNode.diameter / 2,
    width: _LevelNode.width,
    child: child,
  );
}

/// "World 2 · Stone Keep" between the last level of one world and the
/// first of the next.
class _WorldBanner extends StatelessWidget {
  const _WorldBanner(this.world);

  /// Banner for 0-based [world], centred half a step below [firstNodeY].
  static Widget at(int world, double firstNodeY, double spacing) => Positioned(
    left: 0,
    right: 0,
    top: firstNodeY + spacing / 2 - 16,
    child: Center(child: _WorldBanner(world)),
  );

  final int world;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: t.warning,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 6,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Text(
        'WORLD ${world + 1} • ${LevelCatalog.worldNames[world].toUpperCase()}',
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w900,
          fontSize: 12,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}

/// The road: solid up to the last completed level, dashed beyond it.
class _PathPainter extends CustomPainter {
  _PathPainter({
    required this.count,
    required this.reached,
    required this.done,
    required this.todo,
  });
  final int count;
  final int reached;
  final Color done;
  final Color todo;

  @override
  void paint(Canvas canvas, Size size) {
    // Sample the sine finely so the road is smooth between nodes.
    const steps = 18;
    Offset at(double i) {
      final a = math.min(size.width * 0.28, 120.0);
      final x = size.width / 2 + a * math.sin(i * math.pi / 2.5);
      final y = size.height - _PathLayout.offsetOf(0) - i * _PathLayout.spacing;
      return Offset(x, y);
    }

    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 14
      ..color = todo;
    final lit = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 14
      ..color = done;
    final dash = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3
      ..color = done.withValues(alpha: 0.5);

    for (var seg = 0; seg < count - 1; seg++) {
      final path = Path();
      for (var k = 0; k <= steps; k++) {
        final p = at(seg + k / steps);
        k == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      // Segment seg leads from level seg+1 to seg+2: lit once seg+1 is done.
      final finished = seg < reached;
      canvas.drawPath(path, finished ? lit : base);
      if (!finished) {
        // Dashes along the unfinished road: every other sample.
        for (var k = 0; k < steps; k += 3) {
          canvas.drawLine(at(seg + k / steps), at(seg + (k + 1) / steps), dash);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_PathPainter old) =>
      old.count != count ||
      old.reached != reached ||
      old.done != done ||
      old.todo != todo;
}

class _LevelNode extends StatelessWidget {
  const _LevelNode({
    required this.level,
    required this.stars,
    required this.unlocked,
    required this.isCurrent,
  });

  static const diameter = 64.0;
  static const width = 120.0;

  final LevelConfig level;
  final int stars;
  final bool unlocked;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    final color = !unlocked
        ? t.slotColor
        : (isCurrent ? t.warning : (stars > 0 ? t.success : t.info));
    final fg = unlocked ? Colors.white : t.textSecondary;
    final node = Container(
      width: diameter,
      height: diameter,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        border: Border.all(
          color: unlocked ? Colors.white : Colors.transparent,
          width: 3,
        ),
        boxShadow: [
          if (unlocked)
            BoxShadow(
              color: Color.lerp(color, Colors.black, 0.25)!,
              offset: const Offset(0, 4),
            ),
          if (isCurrent)
            BoxShadow(color: t.warning.withValues(alpha: 0.5), blurRadius: 18),
        ],
      ),
      alignment: Alignment.center,
      child: unlocked
          ? Text(
              '${level.number}',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w900,
                color: fg,
              ),
            )
          : Icon(Icons.lock_rounded, color: fg),
    );
    return Semantics(
      button: unlocked,
      label: 'Level ${level.number}${unlocked ? '' : ', locked'}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: unlocked
            ? () => Navigator.pushNamed(context, Routes.game, arguments: level)
            : null,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            isCurrent ? _Breathe(child: node) : node,
            const SizedBox(height: 4),
            if (stars > 0)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < 3; i++)
                    Icon(
                      Icons.star_rounded,
                      size: 16,
                      color: i < stars ? const Color(0xFFFFC93C) : t.slotColor,
                    ),
                ],
              ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: level.spike
                    ? t.danger
                    : t.surface.withValues(alpha: 0.9),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                isCurrent && level.spike
                    ? 'PLAY • 🔥 HARD'
                    : '${isCurrent ? 'PLAY • ' : ''}${mapLabel(level)}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: level.spike
                      ? Colors.white
                      : isCurrent
                      ? t.warning
                      : t.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A slow breathing scale on the current node: `1 + 0.05·sin(2πt/1.6s)`.
/// Off when the system asks for reduced motion.
class _Breathe extends StatefulWidget {
  const _Breathe({required this.child});
  final Widget child;

  @override
  State<_Breathe> createState() => _BreatheState();
}

class _BreatheState extends State<_Breathe>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, child) => Transform.scale(
      scale: 1 + 0.05 * math.sin(_c.value * 2 * math.pi),
      child: child,
    ),
    child: widget.child,
  );
}

/// Map label: the goal plus the level's twist, so the next challenge is
/// visible before it starts.
String mapLabel(LevelConfig level) {
  final goal = formatTileValue(level.goal);
  if (level.spike) return '🔥 HARD • $goal';
  final feature = LevelCatalog.twistFor(level.number).feature;
  if (level.gravity) return '⬇ Cascade • $goal';
  return switch (level.goalKind) {
    GoalKind.clearIce => '🧊 Clear the ice',
    GoalKind.makeTiles => 'Make ${level.goalCount}× $goal',
    GoalKind.reach => switch (feature) {
      LevelFeature.moves when level.hasMoveLimit =>
        '👣 $goal in ${level.moveLimit}',
      LevelFeature.bigBoard || LevelFeature.smallBoard =>
        '${level.boardSize}×${level.boardSize} • $goal',
      LevelFeature.crowded => '🧱 Crowded • $goal',
      _ when level.walls.isNotEmpty => '🪨 Goal $goal',
      _ => 'Goal $goal',
    },
  };
}
