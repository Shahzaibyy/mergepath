import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:merge_path/features/game/presentation/flame/spring.dart';

/// Reference: semi-implicit Euler with a tiny step.
(double, double) _euler(double x, double v, double t, SpringParams p) {
  const h = 1e-5;
  for (var i = 0; i < (t / h).round(); i++) {
    v += (-2 * p.zeta * p.omega * v - p.omega * p.omega * x) * h;
    x += v * h;
  }
  return (x, v);
}

void main() {
  for (final p in const [
    SpringParams.slide,
    SpringParams.returnHome,
    SpringParams.bonk,
    SpringParams.lift,
    SpringParams(omega: 20, zeta: 1),
  ]) {
    test('closed form matches numeric ODE (ω=${p.omega}, ζ=${p.zeta})', () {
      final (x, v) = stepSpring(1, -3, 0.05, p);
      final (ex, ev) = _euler(1, -3, 0.05, p);
      expect(x, closeTo(ex, 1e-3));
      expect(v, closeTo(ev, 1e-2));
    });
  }

  test('one long step equals many short steps (frame-rate independent)', () {
    const p = SpringParams.slide;
    final (a, av) = stepSpring(112, 900, 0.1, p);
    var x = 112.0;
    var v = 900.0;
    for (var i = 0; i < 10; i++) {
      (x, v) = stepSpring(x, v, 0.01, p);
    }
    expect(x, closeTo(a, 1e-6));
    expect(v, closeTo(av, 1e-6));
  });

  test('settles from a full cell away in well under half a second', () {
    var x = 112.0;
    var v = 0.0;
    var t = 0.0;
    while ((x.abs() > 0.1 || v.abs() > 2) && t < 2) {
      (x, v) = stepSpring(x, v, 1 / 60, SpringParams.slide);
      t += 1 / 60;
    }
    expect(t, lessThan(0.4));
  });

  test('overshoot matches exp(-πζ/√(1-ζ²))', () {
    const p = SpringParams.slide;
    var x = -1.0;
    var v = 0.0;
    var peak = 0.0;
    for (var i = 0; i < 2000; i++) {
      (x, v) = stepSpring(x, v, 0.0005, p);
      peak = math.max(peak, x);
    }
    final z = p.zeta;
    expect(peak, closeTo(math.exp(-math.pi * z / math.sqrt(1 - z * z)), 1e-3));
  });

  test('rubber band is 1:1 near zero and never passes the limit', () {
    expect(rubberBand(0, 30), 0);
    expect(rubberBand(1, 30), closeTo(0.55, 0.05));
    expect(rubberBand(10000, 30), lessThan(30));
    expect(rubberBand(-5, 30), 0);
  });
}
