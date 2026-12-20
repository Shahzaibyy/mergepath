import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_services.dart';
import '../../features/game/presentation/flame/tile_painter.dart';
import '../services/haptics_service.dart';
import '../theme/app_theme.dart';
import '../theme/game_theme_config.dart';

/// Light tick on button presses; respects the Vibration setting.
void _tick(BuildContext context) {
  try {
    unawaited(context.read<AppServices>().haptics.play(HapticCue.tap));
  } on Object {
    // No services above this widget (isolated widget tests).
  }
}

/// Tile label: full digits up to 9999, then 16K, 64K ... 1M. Powers of two
/// from 16384 up are exact multiples of 1024, so "K" here means 1024.
String formatTileValue(int v) {
  if (v < 10000) return '$v';
  if (v < 1 << 20) return '${v >> 10}K';
  return '${v >> 20}M';
}

/// "1 coin", "40 coins".
String coinsLabel(int n) => '${formatNumber(n)} coin${n == 1 ? '' : 's'}';

/// Theme gradient with a few floating confetti dots, as in the mockups.
class GameBackground extends StatelessWidget {
  const GameBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [t.backgroundTop, t.backgroundBottom],
        ),
      ),
      child: Stack(
        children: [
          Positioned.fill(child: CustomPaint(painter: _ConfettiPainter(t))),
          Positioned.fill(child: child),
        ],
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.t);
  final GameThemeConfig t;

  static const _dots = [
    (0.08, 0.12, 0),
    (0.86, 0.18, 1),
    (0.2, 0.42, 2),
    (0.92, 0.5, 3),
    (0.12, 0.78, 1),
    (0.8, 0.86, 0),
    (0.55, 0.06, 2),
    (0.6, 0.94, 3),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final colors = [t.info, t.danger, t.success, t.warning];
    for (final (x, y, c) in _dots) {
      canvas.drawCircle(
        Offset(x * size.width, y * size.height),
        3.5,
        Paint()..color = colors[c].withValues(alpha: 0.45),
      );
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}

/// The chunky 3D pill button used for Play, Resume, Undo, Hint etc.
class ChunkyButton extends StatefulWidget {
  const ChunkyButton({
    super.key,
    required this.label,
    required this.color,
    this.onPressed,
    this.icon,
    this.badge,
    this.height = 56,
    this.expand = true,
    this.textColor = Colors.white,
    this.vertical = false,
    this.glow = false,
    this.leading,
  });

  /// Drawn before the label instead of [icon], e.g. a coin.
  final Widget? leading;

  /// Icon above a small label: fits three buttons in one row on a phone.
  final bool vertical;

  /// Soft halo in the button colour, e.g. "Quick Merge is ready".
  final bool glow;

  final String label;
  final Color color;
  final VoidCallback? onPressed;
  final IconData? icon;
  final String? badge;
  final double height;
  final bool expand;
  final Color textColor;

  @override
  State<ChunkyButton> createState() => _ChunkyButtonState();
}

class _ChunkyButtonState extends State<ChunkyButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final base = enabled ? widget.color : Colors.grey.shade400;
    final depth = widget.height * 0.1;
    final shadow = Color.lerp(base, Colors.black, 0.22)!;
    final Widget content = widget.vertical
        ? Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (widget.icon != null)
                Icon(
                  widget.icon,
                  color: widget.textColor,
                  size: widget.height * 0.4,
                ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  widget.label.toUpperCase(),
                  maxLines: 1,
                  style: TextStyle(
                    color: widget.textColor,
                    fontWeight: FontWeight.w900,
                    fontSize: widget.height * 0.21,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
          )
        : Row(
            mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (widget.leading != null) ...[
                widget.leading!,
                const SizedBox(width: 6),
              ] else if (widget.icon != null) ...[
                Icon(
                  widget.icon,
                  color: widget.textColor,
                  size: widget.height * 0.4,
                ),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  widget.label.toUpperCase(),
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: widget.textColor,
                    fontWeight: FontWeight.w900,
                    fontSize: widget.height * 0.3,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ],
          );
    final button = GestureDetector(
      onTapDown: enabled ? (_) => setState(() => _down = true) : null,
      onTapCancel: enabled ? () => setState(() => _down = false) : null,
      onTapUp: enabled ? (_) => setState(() => _down = false) : null,
      onTap: widget.onPressed == null
          ? null
          : () {
              _tick(context);
              widget.onPressed!();
            },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 70),
        height: widget.height,
        margin: EdgeInsets.only(top: _down ? depth : 0),
        padding: EdgeInsets.symmetric(horizontal: widget.vertical ? 6 : 18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.height / 2.4),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color.lerp(base, Colors.white, 0.15)!, base],
          ),
          boxShadow: [
            if (widget.glow && enabled)
              BoxShadow(
                color: base.withValues(alpha: 0.55),
                blurRadius: 16,
                spreadRadius: 1,
              ),
            BoxShadow(color: shadow, offset: Offset(0, _down ? 0 : depth)),
          ],
        ),
        child: content,
      ),
    );
    return Semantics(
      button: true,
      label: widget.label,
      child: SizedBox(
        height: widget.height + depth,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(bottom: depth, child: button),
            if (widget.badge != null)
              Positioned(
                right: 6,
                top: -8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFD43B),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                  child: Text(
                    widget.badge!,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF5A4300),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Small round icon button (top bars).
class RoundIconButton extends StatelessWidget {
  const RoundIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.color,
    this.iconColor,
    this.tooltip,
    this.size = 44,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final Color? color;
  final Color? iconColor;
  final String? tooltip;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    final bg = color ?? t.surface;
    return Tooltip(
      message: tooltip ?? '',
      child: Material(
        color: bg,
        shape: const CircleBorder(),
        elevation: 2,
        shadowColor: Colors.black26,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(
              icon,
              size: size * 0.5,
              color:
                  iconColor ?? (color == null ? t.textPrimary : Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}

/// Segmented Easy / Medium / Hard pills.
class PillTabs<T> extends StatelessWidget {
  const PillTabs({
    super.key,
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.colorOf,
    required this.onChanged,
  });

  final List<T> values;
  final T selected;
  final String Function(T) labelOf;
  final Color Function(T) colorOf;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(30),
        boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 8)],
      ),
      child: Row(
        children: [
          for (final v in values)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(v),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: v == selected ? colorOf(v) : Colors.transparent,
                    borderRadius: BorderRadius.circular(26),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    labelOf(v).toUpperCase(),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      color: v == selected ? Colors.white : t.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// White rounded card with a coloured ribbon title, used by every modal.
class ModalCard extends StatelessWidget {
  const ModalCard({
    super.key,
    required this.title,
    required this.color,
    required this.child,
    this.onClose,
    this.icon,
  });

  final String title;
  final Color color;
  final Widget child;
  final VoidCallback? onClose;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                margin: const EdgeInsets.only(top: 24),
                padding: const EdgeInsets.fromLTRB(20, 44, 20, 20),
                decoration: BoxDecoration(
                  color: t.surface,
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x33000000),
                      blurRadius: 24,
                      offset: Offset(0, 10),
                    ),
                  ],
                ),
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.85 - 24,
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: SingleChildScrollView(child: child),
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: Center(
                  child: ChunkyButton(
                    label: title,
                    icon: icon,
                    color: color,
                    expand: false,
                    height: 46,
                    onPressed: () {},
                  ),
                ),
              ),
              if (onClose != null)
                Positioned(
                  top: 32,
                  right: 8,
                  child: IconButton(
                    icon: Icon(Icons.close_rounded, color: t.textSecondary),
                    onPressed: onClose,
                    tooltip: 'Close',
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows [child] as a themed modal over a dimmed background.
Future<T?> showGameModal<T>(BuildContext context, Widget child) {
  final theme = GameThemeScope.of(context);
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: Colors.black.withValues(alpha: 0.35),
    transitionDuration: const Duration(milliseconds: 220),
    // Material gives dialog text its default style (no debug underline).
    pageBuilder: (_, _, _) => GameThemeScope(
      theme: theme,
      child: Material(type: MaterialType.transparency, child: child),
    ),
    transitionBuilder: (_, anim, _, w) => ScaleTransition(
      scale: CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
      child: FadeTransition(opacity: anim, child: w),
    ),
  );
}

/// Label / value chip ("SCORE 1,380").
class StatChip extends StatelessWidget {
  const StatChip({
    super.key,
    required this.label,
    required this.value,
    this.icon,
  });
  final String label;
  final String value;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 6)],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 16, color: t.warning),
            const SizedBox(width: 6),
          ],
          Text(
            label.toUpperCase(),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: t.textSecondary,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: t.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

/// A static tile drawn with the same painter as the Flame board, so logos
/// and previews always match the active skin.
class MiniTile extends StatelessWidget {
  const MiniTile({
    super.key,
    required this.value,
    this.size = 56,
    this.theme,
    this.angle = 0,
    this.scale = 1,
  });
  final int value;
  final double size;
  final GameThemeConfig? theme;
  final double angle;

  /// Colour scale of the level the value belongs to (spawn base / 2).
  final int scale;

  @override
  Widget build(BuildContext context) {
    final t = theme ?? GameThemeScope.of(context);
    return Transform.rotate(
      angle: angle,
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _MiniTilePainter(t, value, scale),
          child: Center(
            child: Text(
              formatTileValue(value),
              maxLines: 1,
              style: TextStyle(
                color: t.tileTextColor,
                fontWeight: FontWeight.w900,
                fontSize:
                    size *
                    switch (formatTileValue(value).length) {
                      <= 2 => 0.42,
                      3 => 0.32,
                      _ => 0.26,
                    },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniTilePainter extends CustomPainter {
  _MiniTilePainter(this.t, this.value, this.scale);
  final GameThemeConfig t;
  final int value;
  final int scale;

  @override
  void paint(Canvas canvas, Size size) => TilePainter.paint(
    canvas,
    Offset.zero & size,
    t,
    t.colorFor(value, scale: scale),
  );

  @override
  bool shouldRepaint(_MiniTilePainter old) =>
      old.t != t || old.value != value || old.scale != scale;
}

/// "KING / TILE" wordmark.
class GameLogo extends StatelessWidget {
  const GameLogo({super.key, this.fontSize = 44});
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    TextStyle style(Color c) => TextStyle(
      fontSize: fontSize,
      height: 1,
      fontWeight: FontWeight.w900,
      letterSpacing: 2,
      color: c,
      shadows: [
        Shadow(
          color: Color.lerp(c, Colors.black, 0.35)!,
          offset: const Offset(0, 4),
        ),
      ],
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('KING', style: style(t.warning)),
        Text('TILE', style: style(t.danger)),
      ],
    );
  }
}

/// Section title used by full screens with a back button.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({super.key, required this.title, this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(
        children: [
          RoundIconButton(
            icon: Icons.arrow_back_rounded,
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: Text(
              title.toUpperCase(),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: t.textPrimary,
              ),
            ),
          ),
          SizedBox(width: 44, child: trailing),
        ],
      ),
    );
  }
}

String formatNumber(int n) {
  final s = '$n';
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

/// Win-streak progress: one flame per consecutive win, e.g. 3 of 5 lit.
/// Lit pips pop in with an elastic overshoot as the count grows.
class StreakPips extends StatelessWidget {
  const StreakPips({
    super.key,
    required this.count,
    required this.total,
    this.size = 22,
  });
  final int count;
  final int total;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return Semantics(
      label: 'Win streak $count of $total',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < total; i++)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: size * 0.08),
              child: TweenAnimationBuilder<double>(
                key: ValueKey('pip$i-${i < count}'),
                tween: Tween(begin: i < count ? 0.4 : 1, end: 1),
                duration: Duration(milliseconds: 380 + i * 60),
                curve: Curves.elasticOut,
                builder: (_, v, child) =>
                    Transform.scale(scale: v, child: child),
                child: Container(
                  width: size,
                  height: size,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i < count ? t.warning : t.slotColor,
                    boxShadow: i < count
                        ? [
                            BoxShadow(
                              color: t.warning.withValues(alpha: 0.5),
                              blurRadius: size * 0.4,
                            ),
                          ]
                        : null,
                  ),
                  child: Icon(
                    Icons.local_fire_department_rounded,
                    size: size * 0.7,
                    color: i < count ? Colors.white : t.textSecondary,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// An image from assets/images/, falling back to [fallback] text (an
/// emoji) if the file can't be loaded, e.g. in widget tests.
class GameImage extends StatelessWidget {
  const GameImage(this.name, {super.key, this.size = 24, this.fallback = ''});
  final String name;
  final double size;
  final String fallback;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/images/$name.png',
    width: size,
    height: size,
    filterQuality: FilterQuality.medium,
    errorBuilder: (_, _, _) => SizedBox.square(
      dimension: size,
      child: FittedBox(child: Text(fallback)),
    ),
  );
}

class CoinIcon extends StatelessWidget {
  const CoinIcon({super.key, this.size = 22});
  final double size;

  @override
  Widget build(BuildContext context) =>
      GameImage('coin', size: size, fallback: '🪙');
}

/// Wallet chip. The number rolls up or down when it changes, so every
/// reward is something the player sees land.
class CoinChip extends StatelessWidget {
  const CoinChip({super.key, required this.coins, this.onTap});
  final int coins;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return Semantics(
      label: 'Coins $coins',
      button: onTap != null,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(6, 5, 12, 5),
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: BorderRadius.circular(20),
            boxShadow: const [
              BoxShadow(color: Color(0x14000000), blurRadius: 6),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CoinIcon(size: 24),
              const SizedBox(width: 6),
              TweenAnimationBuilder<double>(
                tween: Tween(end: coins.toDouble()),
                duration: const Duration(milliseconds: 700),
                curve: Curves.easeOutCubic,
                builder: (_, v, _) => Text(
                  formatNumber(v.round()),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: t.textPrimary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              if (onTap != null) ...[
                const SizedBox(width: 4),
                Icon(Icons.add_circle_rounded, size: 18, color: t.success),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
