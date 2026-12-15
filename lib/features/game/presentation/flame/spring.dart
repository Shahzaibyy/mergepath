import 'dart:math' as math;

/// A damped harmonic oscillator `x'' + 2ζω x' + ω² x = 0`, solved in closed
/// form so a step of any length is exact. A dropped frame can't make it
/// blow up, drift or overshoot further than it should.
///
/// * [omega] (ω, rad/s) is the natural frequency: how snappy the motion is.
///   The motion settles in roughly `4 / (ζ·ω)` seconds.
/// * [zeta] (ζ) is the damping ratio. 1 is critically damped (fastest with
///   no overshoot), below 1 bounces a little. Overshoot is
///   `exp(-πζ / √(1-ζ²))`, e.g. ζ = 0.72 gives about 4%.
class SpringParams {
  const SpringParams({required this.omega, required this.zeta})
    : assert(omega > 0),
      assert(zeta > 0 && zeta <= 1);

  final double omega;
  final double zeta;

  /// Tile sliding into its cell: quick, with a tiny 4% settle bounce.
  static const slide = SpringParams(omega: 30, zeta: 0.72);

  /// Releasing a drag that did not commit: returns home a touch softer.
  static const returnHome = SpringParams(omega: 26, zeta: 0.8);

  /// "Bonk" against a wall or a non-matching tile: springy wobble.
  static const bonk = SpringParams(omega: 34, zeta: 0.28);

  /// Scale wobble for merge pops and spawns.
  static const pop = SpringParams(omega: 24, zeta: 0.42);

  /// Lift when picked up.
  static const lift = SpringParams(omega: 32, zeta: 0.9);

  /// Board shake after a big merge.
  static const shake = SpringParams(omega: 42, zeta: 0.22);
}

/// Advances one axis of a spring by [dt] seconds.
///
/// [x] is the displacement from rest and [v] the velocity. Returns the new
/// `(x, v)`.
(double, double) stepSpring(double x, double v, double dt, SpringParams p) {
  if (dt <= 0) return (x, v);
  final w = p.omega;
  final z = p.zeta;
  if (z >= 0.9999) {
    // Critically damped: x(t) = (x0 + (v0 + ωx0) t) e^{-ωt}
    final e = math.exp(-w * dt);
    final b = v + w * x;
    return ((x + b * dt) * e, (v - w * b * dt) * e);
  }
  // Under-damped: decaying sinusoid at ωd = ω√(1-ζ²).
  final wd = w * math.sqrt(1 - z * z);
  final e = math.exp(-z * w * dt);
  final c = math.cos(wd * dt);
  final s = math.sin(wd * dt);
  final nx = e * (x * c + (v + z * w * x) / wd * s);
  final nv = e * (v * c - (z * w * v + w * w * x) / wd * s);
  return (nx, nv);
}

/// iOS-style rubber band: follows 1:1 at first, then resists more and more,
/// approaching [limit] but never passing it. `f(x) = (1 - 1/(x·c/L + 1))·L`.
double rubberBand(double x, double limit, {double c = 0.55}) {
  if (x <= 0) return 0;
  return (1 - 1 / (x * c / limit + 1)) * limit;
}
