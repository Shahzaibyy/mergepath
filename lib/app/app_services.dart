import 'dart:async';

import '../core/ads/ad_service.dart';
import '../core/persistence/key_value_store.dart';
import '../core/services/audio_service.dart';
import '../core/services/haptics_service.dart';
import '../core/services/voice_service.dart';
import '../features/game/data/game_session_repository.dart';
import '../features/leaderboard/data/score_repository.dart';
import '../features/levels/progress_repository.dart';
import '../features/settings/data/settings_repository.dart';

/// Composition root: every service and repository the app uses.
/// Game data is local; only the ad SDK uses the network.
class AppServices {
  AppServices({
    required this.store,
    required this.audio,
    required this.haptics,
    required this.ads,
    VoiceService? voice,
  }) : voice = voice ?? NoopVoiceService(),
       settings = SettingsRepository(store),
       progress = ProgressRepository(store),
       scores = ScoreRepository(store),
       sessions = GameSessionRepository(store);

  final KeyValueStore store;
  final AudioService audio;
  final HapticsService haptics;
  final AdService ads;
  final VoiceService voice;
  final SettingsRepository settings;
  final ProgressRepository progress;
  final ScoreRepository scores;
  final GameSessionRepository sessions;

  static Future<AppServices> production() async {
    final audio = FlameAudioService();
    final voice = AssetVoiceService();
    return AppServices(
      store: await SharedPrefsKeyValueStore.create(),
      audio: audio,
      haptics: PlatformHapticsService(),
      voice: voice,
      // Music pauses under full-screen ads (AdMob policy: the ad's own
      // audio must not fight the app's).
      ads: AdMobAdService(
        onFullScreen: (showing) {
          if (showing) voice.stop();
          unawaited(showing ? audio.pauseMusic() : audio.resumeMusic());
        },
      ),
    );
  }

  /// In-memory, silent services for tests.
  factory AppServices.test() => AppServices(
    store: InMemoryKeyValueStore(),
    audio: SilentAudioService(),
    haptics: NoopHapticsService(),
    ads: FakeAdService(),
  );
}
