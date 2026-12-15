import 'package:flutter/services.dart';

enum HapticCue { tap, move, merge, bigMerge, invalid, win, lose }

/// Haptics behind an interface so gameplay code never checks settings.
abstract interface class HapticsService {
  bool get enabled;
  set enabled(bool value);
  Future<void> play(HapticCue cue);
}

class PlatformHapticsService implements HapticsService {
  PlatformHapticsService({this.enabled = true});

  @override
  bool enabled;

  @override
  Future<void> play(HapticCue cue) async {
    if (!enabled) return;
    try {
      switch (cue) {
        case HapticCue.tap:
        case HapticCue.move:
          await HapticFeedback.selectionClick();
        case HapticCue.merge:
          await HapticFeedback.lightImpact();
        case HapticCue.bigMerge:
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
}

class NoopHapticsService implements HapticsService {
  @override
  bool enabled = false;

  final List<HapticCue> played = [];

  @override
  Future<void> play(HapticCue cue) async => played.add(cue);
}
