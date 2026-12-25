import '../../../core/persistence/key_value_store.dart';

class AppSettings {
  const AppSettings({
    this.soundEffects = true,
    this.voice = true,
    this.music = true,
    this.haptics = true,
    this.themeId = 'pastel_gummy',
    this.seenTutorial = false,
    this.seenQuickMergeTip = false,
    this.seenTips = const {},
  });

  final bool soundEffects;

  /// Spoken callouts on great moves, wins and losses.
  final bool voice;
  final bool music;
  final bool haptics;
  final String themeId;
  final bool seenTutorial;

  /// The one-time "Quick Merge" coach mark was dismissed.
  final bool seenQuickMergeTip;

  /// One-time level mechanic explainers already shown (feature names).
  final Set<String> seenTips;

  AppSettings copyWith({
    bool? soundEffects,
    bool? voice,
    bool? music,
    bool? haptics,
    String? themeId,
    bool? seenTutorial,
    bool? seenQuickMergeTip,
    Set<String>? seenTips,
  }) => AppSettings(
    soundEffects: soundEffects ?? this.soundEffects,
    voice: voice ?? this.voice,
    music: music ?? this.music,
    haptics: haptics ?? this.haptics,
    themeId: themeId ?? this.themeId,
    seenTutorial: seenTutorial ?? this.seenTutorial,
    seenQuickMergeTip: seenQuickMergeTip ?? this.seenQuickMergeTip,
    seenTips: seenTips ?? this.seenTips,
  );

  Map<String, dynamic> toJson() => {
    'sfx': soundEffects,
    'voice': voice,
    'music': music,
    'haptics': haptics,
    'theme': themeId,
    'tutorial': seenTutorial,
    'qmTip': seenQuickMergeTip,
    'tips': seenTips.toList()..sort(),
  };

  static AppSettings fromJson(Map<String, dynamic>? j) => j == null
      ? const AppSettings()
      : AppSettings(
          soundEffects: j['sfx'] as bool? ?? true,
          voice: j['voice'] as bool? ?? true,
          music: j['music'] as bool? ?? true,
          haptics: j['haptics'] as bool? ?? true,
          themeId: j['theme'] as String? ?? 'pastel_gummy',
          seenTutorial: j['tutorial'] as bool? ?? false,
          seenQuickMergeTip: j['qmTip'] as bool? ?? false,
          seenTips: {...((j['tips'] as List?) ?? const []).cast<String>()},
        );
}

class SettingsRepository {
  SettingsRepository(this._store);
  static const _key = 'settings.v1';
  final KeyValueStore _store;

  AppSettings load() => AppSettings.fromJson(_store.getJson(_key));
  Future<void> save(AppSettings s) => _store.setJson(_key, s.toJson());
}
