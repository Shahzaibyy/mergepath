import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/widgets/widgets.dart' show formatNumber, CoinIcon;
import 'rescue_catalog.dart';

/// Character art (Microsoft Fluent Emoji 3D, MIT), falling back to the
/// emoji if the file is missing.
class CharacterImage extends StatelessWidget {
  const CharacterImage(this.task, {super.key, this.size = 48});
  final RescueTask task;
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/characters/${task.id}.png',
    width: size,
    height: size,
    filterQuality: FilterQuality.medium,
    errorBuilder: (_, _, _) => SizedBox.square(
      dimension: size,
      child: FittedBox(child: Text(task.emoji)),
    ),
  );
}

Widget _world(String name, double size, {double opacity = 1}) {
  final img = Image.asset(
    'assets/world/$name.png',
    width: size,
    height: size,
    filterQuality: FilterQuality.medium,
    errorBuilder: (_, _, _) => SizedBox.square(dimension: size),
  );
  return opacity >= 1 ? img : Opacity(opacity: opacity, child: img);
}

/// A scenery piece: image [name] centred at ([x], [y]) as fractions of the
/// scene, [size] as a fraction of its width.
class _Prop {
  const _Prop(this.name, this.x, this.y, this.size);
  final String name;
  final double x;
  final double y;
  final double size;
}

/// Landmarks on the far hills (behind) and props on the near hill.
const Map<String, (List<_Prop>, List<_Prop>)> _scenery = {
  'meadow': (
    [
      _Prop('castle', 0.24, 0.40, 0.24),
      _Prop('tree', 0.06, 0.47, 0.14),
      _Prop('tree', 0.44, 0.48, 0.12),
    ],
    [
      _Prop('tulip', 0.50, 0.66, 0.07),
      _Prop('sunflower', 0.95, 0.62, 0.09),
      _Prop('blossom', 0.43, 0.68, 0.06),
      _Prop('herb', 0.30, 0.64, 0.06),
    ],
  ),
  'village': (
    [
      _Prop('houses', 0.16, 0.42, 0.22),
      _Prop('house', 0.40, 0.44, 0.15),
      _Prop('hut', 0.03, 0.48, 0.11),
    ],
    [
      _Prop('wood', 0.47, 0.67, 0.08),
      _Prop('seedling', 0.95, 0.63, 0.07),
      _Prop('tree', 0.52, 0.58, 0.12),
    ],
  ),
  'forest': (
    [
      _Prop('pine', 0.05, 0.40, 0.18),
      _Prop('pine', 0.20, 0.37, 0.22),
      _Prop('pine', 0.36, 0.42, 0.17),
      _Prop('pine', 0.50, 0.44, 0.14),
    ],
    [
      _Prop('mushroom', 0.47, 0.67, 0.07),
      _Prop('leaf', 0.30, 0.66, 0.05),
      _Prop('rock', 0.95, 0.64, 0.08),
      _Prop('camping', 0.53, 0.60, 0.11),
    ],
  ),
  'peak': (
    [
      _Prop('snow_capped_mountain', 0.24, 0.30, 0.48),
      _Prop('mountain', 0.52, 0.40, 0.24),
      _Prop('pine', 0.04, 0.46, 0.12),
    ],
    [_Prop('rock', 0.48, 0.66, 0.09), _Prop('rock', 0.95, 0.63, 0.06)],
  ),
};

/// The living rescue world for one area, used full-bleed on Home and on
/// the Rescue screen.
///
/// Everything follows [safety] (saved / total): storm clouds, lightning,
/// rain and a high flood at 0; sun, butterflies, a drained valley and a
/// rainbow at 1. Waiting characters float on lifebuoys calling for help;
/// tapping one calls [onCharacterTap]. Saved ones play by the shelter.
class RescueWorld extends StatefulWidget {
  const RescueWorld({
    super.key,
    required this.area,
    required this.rescued,
    this.locked = false,
    this.nextId,
    this.coins = 0,
    this.onCharacterTap,
    this.topInset = 0,
    this.bottomInset = 0,
  });

  final RescueArea area;
  final Set<String> rescued;
  final bool locked;

  /// The character the story asks for next: gets a price tag and a glow.
  final String? nextId;
  final int coins;
  final void Function(RescueTask task)? onCharacterTap;

  /// Space at the top covered by a HUD; the sky extends under it but the
  /// scenery starts below.
  final double topInset;

  /// Space at the bottom covered by a card: water and ground continue under
  /// it, but the characters stay above it.
  final double bottomInset;

  @override
  State<RescueWorld> createState() => _RescueWorldState();
}

class _RescueWorldState extends State<RescueWorld>
    with SingleTickerProviderStateMixin {
  static const _loop = 24.0; // seconds per animation loop
  late final AnimationController _time = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 24),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _time.stop();
    } else if (!_time.isAnimating) {
      _time.repeat();
    }
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tasks = widget.area.tasks;
    final saved = tasks.where((t) => widget.rescued.contains(t.id)).length;
    final target = tasks.isEmpty ? 1.0 : saved / tasks.length;
    return ClipRect(
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: target),
        duration: const Duration(milliseconds: 1600),
        curve: Curves.easeInOutCubic,
        builder: (context, safety, _) => LayoutBuilder(
          builder: (context, box) => AnimatedBuilder(
            animation: _time,
            builder: (context, _) => _scene(
              box.maxWidth,
              box.maxHeight,
              safety,
              _time.value * _loop,
            ),
          ),
        ),
      ),
    );
  }

  Widget _scene(double w, double fullH, double safety, double t) {
    final top = widget.topInset;
    final h = fullH - top - widget.bottomInset; // scenery height
    final storm = 1 - safety;
    final area = widget.area;
    final (far, near) = _scenery[area.id] ?? (const <_Prop>[], const <_Prop>[]);
    final charSize = math.min(w * 0.16, h * 0.17);
    final waterTop = top + h * (0.66 + 0.42 * safety);
    final tasks = area.tasks;

    Widget at(double cx, double cy, double size, Widget child) => Positioned(
      left: cx - size / 2,
      top: cy - size / 2,
      width: size,
      height: size,
      child: child,
    );

    Widget prop(_Prop p) =>
        at(p.x * w, top + p.y * h, p.size * w, _world(p.name, p.size * w));

    // Lightning: a double flash once per 7 seconds while it storms.
    final phase = t % 7;
    final flash =
        storm > 0.5 && (phase < 0.08 || (phase > 0.18 && phase < 0.24))
        ? 0.35 * storm
        : 0.0;

    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        Positioned.fill(
          child: CustomPaint(
            painter: _SkyPainter(area: area, safety: safety, top: top),
          ),
        ),
        // Sun, turning slowly; brighter as the storm passes.
        at(
          w * 0.86,
          top + h * (0.16 - 0.06 * safety),
          w * 0.24,
          Transform.rotate(
            angle: t / _loop * 2 * math.pi,
            child: _world('sun', w * 0.24, opacity: 0.25 + 0.75 * safety),
          ),
        ),
        if (safety > 0.97)
          at(
            w * 0.5,
            top + h * 0.2,
            w * 0.62,
            _world(
              'rainbow',
              w * 0.62,
              opacity: ((safety - 0.97) / 0.03).clamp(0, 1),
            ),
          ),
        Positioned.fill(
          child: CustomPaint(
            painter: _HillPainter(
              area: area,
              top: top,
              bottom: widget.bottomInset,
              far: true,
            ),
          ),
        ),
        for (final p in far) prop(p),
        Positioned.fill(
          child: CustomPaint(
            painter: _HillPainter(
              area: area,
              top: top,
              bottom: widget.bottomInset,
              far: false,
            ),
          ),
        ),
        // Shelter on the near hill.
        at(w * 0.78, top + h * 0.47, w * 0.36, _world('shelter', w * 0.36)),
        for (final p in near) prop(p),
        // Saved characters play in front of the shelter.
        for (var i = 0; i < tasks.length; i++)
          if (widget.rescued.contains(tasks[i].id))
            _savedCharacter(tasks[i], i, w, top, h, charSize * 0.82, t),
        // Flood water.
        Positioned.fill(
          child: CustomPaint(
            painter: _WaterPainter(waterTop: waterTop, time: t),
          ),
        ),
        // Waiting characters ride lifebuoys on the flood.
        for (var i = 0; i < tasks.length; i++)
          if (!widget.rescued.contains(tasks[i].id))
            _waitingCharacter(tasks[i], i, w, waterTop, charSize, t, top, h),
        // Clouds drift across; stormy ones darken the sky.
        for (var i = 0; i < 4; i++) _cloud(i, w, top, h, storm, t),
        if (safety > 0.45) ..._critters(w, top, h, safety, t),
        if (storm > 0.05)
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _RainPainter(storm: storm, time: t),
              ),
            ),
          ),
        if (flash > 0)
          Positioned.fill(
            child: IgnorePointer(
              child: ColoredBox(color: Colors.white.withValues(alpha: flash)),
            ),
          ),
        if (widget.locked)
          Positioned.fill(
            child: ColoredBox(
              color: Colors.black.withValues(alpha: 0.5),
              child: const Center(
                child: Icon(Icons.lock_rounded, color: Colors.white, size: 64),
              ),
            ),
          ),
      ],
    );
  }

  Widget _waitingCharacter(
    RescueTask task,
    int i,
    double w,
    double waterTop,
    double size,
    double t,
    double top0,
    double h0,
  ) {
    final isNext = task.id == widget.nextId && !widget.locked;
    final bob = math.sin(t * 2.2 + i * 1.7) * size * 0.07;
    final tilt = math.sin(t * 1.6 + i) * 0.08;
    final cx = w * (0.1 + i * 0.13);
    final cy = math.min(waterTop, top0 + h0 * 0.97) - size * 0.08 + bob;
    final pulse = 0.5 + 0.5 * math.sin(t * 5);
    final canPay = widget.coins >= task.cost;
    return AnimatedPositioned(
      key: ValueKey('wait-${task.id}'),
      duration: const Duration(milliseconds: 600),
      left: cx - size * 0.7,
      top: cy + size * 0.55 - (size * 1.22 + 22),
      width: size * 1.4,
      height: size * 1.22 + 22,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onCharacterTap == null
            ? null
            : () => widget.onCharacterTap!(task),
        child: Semantics(
          button: true,
          label: 'Rescue ${task.name}',
          child: Column(
            children: [
              // Speech bubble: HELP!, or the price for the next one.
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: isNext && canPay
                      ? const Color(0xFF3CCB6E)
                      : Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: const [
                    BoxShadow(color: Color(0x33000000), blurRadius: 4),
                  ],
                ),
                child: isNext
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CoinIcon(size: 13),
                          const SizedBox(width: 2),
                          Text(
                            formatNumber(task.cost),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              color: canPay
                                  ? Colors.white
                                  : const Color(0xFF5A4300),
                            ),
                          ),
                        ],
                      )
                    : const Text(
                        'HELP!',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFFE53950),
                        ),
                      ),
              ),
              Expanded(
                child: Transform.rotate(
                  angle: tilt,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (isNext)
                        Container(
                          width: size * 1.1,
                          height: size * 1.1,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFFFFD54F)
                                    .withValues(alpha: 0.4 + 0.4 * pulse),
                                blurRadius: 14 + 10 * pulse,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                        ),
                      Positioned(bottom: 0, child: _world('buoy', size * 1.05)),
                      Positioned(
                        bottom: size * 0.28,
                        child: CharacterImage(task, size: size * 0.9),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _savedCharacter(
    RescueTask task,
    int i,
    double w,
    double top,
    double h,
    double size,
    double t,
  ) {
    final cx = w * (0.58 + (i % 2) * 0.17 + (i ~/ 2) * 0.08);
    final cy = top + h * (0.66 + (i ~/ 2) * 0.1);
    // Happy hops at different rhythms.
    final hop = math.max(0.0, math.sin(t * 3 + i * 2.1)) * size * 0.18;
    final heart = (t * 0.6 + i * 0.25) % 1.0;
    return Positioned(
      key: ValueKey('saved-${task.id}'),
      left: cx - size / 2,
      top: cy - size / 2 - hop,
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          CharacterImage(task, size: size),
          Positioned(
            right: -size * 0.1,
            top: -size * 0.25 - heart * size * 0.6,
            child: Opacity(
              opacity: 1 - heart,
              child: _world('heart', size * 0.35),
            ),
          ),
        ],
      ),
    );
  }

  Widget _cloud(int i, double w, double top, double h, double storm, double t) {
    final speed = 0.018 + i * 0.006;
    final x = ((t * speed + i * 0.31) % 1.5 - 0.25) * w;
    final y = top + h * (0.02 + (i % 3) * 0.06);
    final size = w * (0.3 + (i % 2) * 0.08);
    final name = storm > 0.6
        ? (i.isEven ? 'cloud_storm' : 'cloud_rain')
        : storm > 0.2
        ? (i.isEven ? 'cloud_rain' : 'cloud')
        : 'cloud';
    return Positioned(
      left: x,
      top: y,
      width: size,
      height: size * 0.75,
      child: IgnorePointer(
        child: FittedBox(
          fit: BoxFit.cover,
          child: _world(
            name,
            size,
            opacity: 0.55 + 0.45 * math.max(storm, 0.4),
          ),
        ),
      ),
    );
  }

  /// Butterflies and a bird come back as the area recovers.
  List<Widget> _critters(
    double w,
    double top,
    double h,
    double safety,
    double t,
  ) {
    final a = ((safety - 0.45) / 0.55).clamp(0.0, 1.0);
    Widget fly(String name, double x, double y, double size, double flap) =>
        Positioned(
          left: x,
          top: y,
          child: IgnorePointer(
            child: Transform.scale(
              scaleX: 0.85 + 0.15 * math.sin(t * flap),
              child: _world(name, size, opacity: a),
            ),
          ),
        );
    return [
      fly(
        'butterfly',
        ((t * 0.035) % 1.2 - 0.1) * w,
        top + h * (0.5 + 0.06 * math.sin(t * 1.3)),
        w * 0.08,
        14,
      ),
      fly(
        'butterfly',
        (1.1 - (t * 0.028 + 0.4) % 1.2) * w,
        top + h * (0.58 + 0.05 * math.sin(t * 1.7 + 2)),
        w * 0.065,
        16,
      ),
      fly(
        'bird',
        ((t * 0.05 + 0.6) % 1.4 - 0.2) * w,
        top + h * (0.12 + 0.03 * math.sin(t)),
        w * 0.09,
        6,
      ),
    ];
  }
}

class _SkyPainter extends CustomPainter {
  _SkyPainter({required this.area, required this.safety, required this.top});
  final RescueArea area;
  final double safety;
  final double top;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final t = Color.lerp(Color(area.skyTop), const Color(0xFF6EC6FF), safety)!;
    final b = Color.lerp(
      Color(area.skyBottom),
      const Color(0xFFE3F6FF),
      safety,
    )!;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [t, b],
        ).createShader(rect),
    );
    // Warm glow behind the sun.
    if (safety > 0.1) {
      canvas.drawCircle(
        Offset(size.width * 0.86, top + (size.height - top) * 0.14),
        size.width * 0.3,
        Paint()
          ..color = const Color(0xFFFFE082).withValues(alpha: 0.35 * safety)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 40),
      );
    }
  }

  @override
  bool shouldRepaint(_SkyPainter old) =>
      old.safety != safety || old.area != area || old.top != top;
}

class _HillPainter extends CustomPainter {
  _HillPainter({
    required this.area,
    required this.top,
    required this.bottom,
    required this.far,
  });
  final RescueArea area;
  final double top;
  final double bottom;
  final bool far;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height - top - bottom;
    final ground = Color(area.ground);
    if (far) {
      final c = Color.lerp(ground, Color(area.skyBottom), 0.45)!;
      canvas.drawPath(
        Path()
          ..moveTo(0, top + h * 0.48)
          ..quadraticBezierTo(w * 0.2, top + h * 0.36, w * 0.42, top + h * 0.47)
          ..quadraticBezierTo(w * 0.7, top + h * 0.58, w, top + h * 0.44)
          ..lineTo(w, size.height)
          ..lineTo(0, size.height)
          ..close(),
        Paint()..color = c,
      );
      return;
    }
    final path = Path()
      ..moveTo(0, top + h * 0.62)
      ..quadraticBezierTo(w * 0.3, top + h * 0.56, w * 0.55, top + h * 0.6)
      ..quadraticBezierTo(w * 0.8, top + h * 0.64, w, top + h * 0.54)
      ..lineTo(w, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color.lerp(ground, Colors.white, 0.12)!, ground],
        ).createShader(Rect.fromLTWH(0, top + h * 0.5, w, h * 0.5)),
    );
    // A dirt path leading to the shelter.
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.5, size.height)
        ..quadraticBezierTo(w * 0.62, top + h * 0.75, w * 0.78, top + h * 0.6)
        ..lineTo(w * 0.84, top + h * 0.6)
        ..quadraticBezierTo(w * 0.72, top + h * 0.8, w * 0.68, size.height)
        ..close(),
      Paint()..color = const Color(0xFFD7B98E).withValues(alpha: 0.7),
    );
  }

  @override
  bool shouldRepaint(_HillPainter old) =>
      old.area != area ||
      old.top != top ||
      old.bottom != bottom ||
      old.far != far;
}

class _WaterPainter extends CustomPainter {
  _WaterPainter({required this.waterTop, required this.time});
  final double waterTop;
  final double time;

  @override
  void paint(Canvas canvas, Size size) {
    if (waterTop >= size.height) return;
    final w = size.width;
    Path wave(double amp, double speed, double offset) {
      final p = Path()..moveTo(0, size.height);
      for (var x = 0.0; x <= w + 6; x += 6) {
        p.lineTo(
          x,
          waterTop +
              offset +
              math.sin(x / w * 5 * math.pi + time * speed) * amp,
        );
      }
      return p
        ..lineTo(w, size.height)
        ..close();
    }

    canvas.drawPath(
      wave(5, 1.3, -4),
      Paint()..color = const Color(0xFF5DADE2).withValues(alpha: 0.55),
    );
    final rect = Rect.fromLTWH(0, waterTop, w, size.height - waterTop);
    canvas.drawPath(
      wave(4, -1.8, 2),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xCC2E86C1), Color(0xEE1B4F72)],
        ).createShader(rect),
    );
    // Foam glints.
    final foam = Paint()..color = Colors.white.withValues(alpha: 0.5);
    for (var i = 0; i < 9; i++) {
      final x = ((i * 0.13 + time * 0.02 * (i.isEven ? 1 : -1)) % 1.0) * w;
      final y = waterTop + 10 + (i % 3) * 14;
      if (y > size.height) continue;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x, y), width: 18, height: 3),
          const Radius.circular(2),
        ),
        foam,
      );
    }
  }

  @override
  bool shouldRepaint(_WaterPainter old) =>
      old.waterTop != waterTop || old.time != time;
}

class _RainPainter extends CustomPainter {
  _RainPainter({required this.storm, required this.time});
  final double storm;
  final double time;

  @override
  void paint(Canvas canvas, Size size) {
    final drops = (110 * storm).round();
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.5)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < drops; i++) {
      final x = ((i * 73.13) % 997) / 997 * size.width;
      final speed = 0.9 + (i % 5) * 0.15;
      final y =
          (((i * 151.7) % 1000) / 1000 + time * speed * 0.9) %
          1.0 *
          size.height;
      canvas.drawLine(Offset(x, y), Offset(x - 4, y + 12), paint);
    }
  }

  @override
  bool shouldRepaint(_RainPainter old) =>
      old.storm != storm || old.time != time;
}
