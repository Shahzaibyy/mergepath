import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum HapticCue {
  /// Menu buttons.
  tap,

  /// A tile is picked up.
  pickUp,

  /// The drag passed the halfway line: letting go now completes the move.
  armed,

  /// The drag slid back under the halfway line.
  disarmed,

  /// Pushing into a wall or a non-matching tile.
  blocked,

  /// A tile landed in an empty cell.
  slide,

  /// A move the rules refused.
  invalid,
  win,
  lose,
}

/// Haptics behind an interface so gameplay code never checks settings.
abstract interface class HapticsService {
  bool get enabled;
  set enabled(bool value);
  Future<void> play(HapticCue cue);

  /// Merge buzz. Strength follows log2([value]) (we feel intensity on a log
  /// scale, Weber-Fechner), and a [combo] streak adds extra pulses.
  Future<void> merge(int value, {int combo = 1});
}

/// Android: drives the Vibrator through `MainActivity` for crisp, strong
/// buzzes with explicit amplitudes. iOS and others: system haptics.
class PlatformHapticsService implements HapticsService {
  PlatformHapticsService({this.enabled = true});

  static const _channel = MethodChannel('merge_path/haptics');

  @override
  bool enabled;

  bool get _android => !kIsWeb && Platform.isAndroid;
  bool _nativeOk = true;
  DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);

  /// Drops buzzes closer than [gapMs] apart so they never smear together.
  bool _throttle(int gapMs) {
    final now = DateTime.now();
    if (now.difference(_last).inMilliseconds < gapMs) return true;
    _last = now;
    return false;
  }

  Future<void> _native(String method, Map<String, Object> args) async {
    try {
      final ok = await _channel.invokeMethod<bool>(method, args);
      if (ok == false) _nativeOk = false;
    } on Object {
      _nativeOk = false;
    }
  }

  Future<void> _effect(String id) => _native('effect', {'id': id});
  Future<void> _shot(int ms, int amp) =>
      _native('oneShot', {'ms': ms, 'amp': amp});
  Future<void> _wave(List<int> timings, List<int> amps) =>
      _native('waveform', {'timings': timings, 'amps': amps});

  @override
  Future<void> play(HapticCue cue) async {
    if (!enabled) return;
    if (_throttle(cue == HapticCue.disarmed ? 40 : 18)) return;
    try {
      if (_android && _nativeOk) {
        switch (cue) {
          case HapticCue.tap:
          case HapticCue.pickUp:
          case HapticCue.disarmed:
            await _effect('tick');
          case HapticCue.armed:
            await _effect('click');
          case HapticCue.blocked:
            await _shot(16, 90);
          case HapticCue.slide:
            await _shot(14, 80);
          case HapticCue.invalid:
            await _wave([0, 26, 50, 26], [0, 190, 0, 120]);
          case HapticCue.win:
            // Rising "ta-da": three pulses, each stronger.
            await _wave([0, 30, 60, 40, 60, 90], [0, 110, 0, 180, 0, 255]);
          case HapticCue.lose:
            // Falling: a strong thud, then a weak one.
            await _wave([0, 70, 90, 130], [0, 210, 0, 70]);
        }
        return;
      }
      switch (cue) {
        case HapticCue.tap:
        case HapticCue.pickUp:
        case HapticCue.disarmed:
          await HapticFeedback.selectionClick();
        case HapticCue.armed:
        case HapticCue.slide:
        case HapticCue.blocked:
          await HapticFeedback.lightImpact();
        case HapticCue.win:
          await HapticFeedback.mediumImpact();
        case HapticCue.invalid:
        case HapticCue.lose:
          await HapticFeedback.heavyImpact();
      }
    } on Object {
      // Unsupported platform: haptics are optional.
    }
  }

  /// Amplitude 0..255 for a merge that made [value].
  static int amplitudeFor(int value) {
    final tier = math.log(math.max(value, 2)) / math.ln2; // 4 -> 2, 2048 -> 11
    return (70 + tier * 17).round().clamp(70, 255);
  }

  /// Duration in ms for a merge that made [value].
  static int durationFor(int value) {
    final tier = math.log(math.max(value, 2)) / math.ln2;
    return (16 + tier * 3).round().clamp(16, 50);
  }

  @override
  Future<void> merge(int value, {int combo = 1}) async {
    if (!enabled) return;
    _last = DateTime.now();
    try {
      if (_android && _nativeOk) {
        final amp = amplitudeFor(value);
        final ms = durationFor(value);
        final pulses = combo.clamp(1, 3);
        final timings = <int>[0];
        final amps = <int>[0];
        for (var i = 0; i < pulses; i++) {
          if (i > 0) {
            timings.add(45);
            amps.add(0);
          }
          timings.add(ms);
          amps.add(math.min(255, amp + i * 25));
        }
        await _wave(timings, amps);
        return;
      }
      if (value >= 64 || combo >= 3) {
        await HapticFeedback.heavyImpact();
      } else if (value >= 16) {
        await HapticFeedback.mediumImpact();
      } else {
        await HapticFeedback.lightImpact();
      }
    } on Object {
      // Haptics are optional.
    }
  }
}

class NoopHapticsService implements HapticsService {
  @override
  bool enabled = false;

  final List<HapticCue> played = [];
  final List<int> merges = [];

  @override
  Future<void> play(HapticCue cue) async => played.add(cue);

  @override
  Future<void> merge(int value, {int combo = 1}) async => merges.add(value);
}
