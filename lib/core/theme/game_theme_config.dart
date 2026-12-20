import 'dart:ui';

/// How tiles are drawn by the Flame `TileComponent`.
enum TileStyle {
  /// Glossy, squishy candy tiles with a top highlight and soft drop shadow.
  gummy,

  /// Translucent fill, bright rim and diagonal sheen.
  glass,

  /// Bevelled blocks with grain lines.
  wood,

  /// Flat tiles with a coloured glow on a dark board.
  flatGlow,

  /// Thick outline and a hard shadow band.
  celShaded,

  /// Premium: overlapping dragon scales under a gold rim.
  dragon,
}

/// Which bundled sound set a theme prefers. All packs fall back to the
/// default files if a themed file is missing.
enum SoundPack { pop, chime, knock, synth, soft }

/// Everything a visual skin controls. Board, tiles, HUD widgets and cues all
/// read from one config so a theme switch stays cohesive.
class GameThemeConfig {
  const GameThemeConfig({
    required this.id,
    required this.name,
    required this.tagline,
    required this.isDark,
    required this.backgroundTop,
    required this.backgroundBottom,
    required this.surface,
    required this.boardColor,
    required this.slotColor,
    required this.textPrimary,
    required this.textSecondary,
    required this.success,
    required this.info,
    required this.warning,
    required this.danger,
    required this.tilePalette,
    required this.tileTextColor,
    required this.tileStyle,
    required this.cornerRadius,
    required this.soundPack,
    this.fontFamily,
    this.outlineColor = const Color(0xFF2B2B3A),
    this.unlockStars = 0,
    this.coinPrice = 0,
  });

  final String id;
  final String name;
  final String tagline;
  final bool isDark;

  final Color backgroundTop;
  final Color backgroundBottom;
  final Color surface;
  final Color boardColor;
  final Color slotColor;
  final Color textPrimary;
  final Color textSecondary;

  /// Accent roles used by buttons: green (play/resume), blue (hint/music),
  /// orange (restart/medium), red (undo/hard/danger).
  final Color success;
  final Color info;
  final Color warning;
  final Color danger;

  /// Tile colours indexed by log2(value) - 1, so 2 -> [0], 4 -> [1] ...
  /// Values beyond the list wrap around.
  final List<Color> tilePalette;
  final Color tileTextColor;
  final TileStyle tileStyle;

  /// Corner radius as a fraction of the tile size (0..0.5).
  final double cornerRadius;
  final SoundPack soundPack;
  final String? fontFamily;
  final Color outlineColor;

  /// Stars needed to unlock this theme for free (0 = always unlocked).
  final int unlockStars;

  /// Premium skins are bought with coins only (0 = not for sale).
  final int coinPrice;

  bool get isPremium => coinPrice > 0;

  /// Colour for [value]. [scale] divides it first, so a level whose
  /// spawns are 16s colours a 16 like a 2: colours follow the tier within
  /// the level, and the 11-colour palette never wraps mid-level.
  Color colorFor(int value, {int scale = 1}) {
    var i = 0;
    var v = scale > 1 ? value ~/ scale : value;
    while (v > 2) {
      v >>= 1;
      i++;
    }
    return tilePalette[i % tilePalette.length];
  }

  Color accentFor(int difficultyIndex) =>
      [success, warning, danger][difficultyIndex.clamp(0, 2)];
}
