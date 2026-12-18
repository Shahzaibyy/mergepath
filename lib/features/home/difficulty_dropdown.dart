import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../game/domain/domain.dart';
import '../levels/progress_repository.dart';

/// Difficulty picker on Home: a card showing the current choice that opens
/// into all three options, each with a board preview, what makes it
/// different and the stars earned there.
class DifficultyDropdown extends StatefulWidget {
  const DifficultyDropdown({
    super.key,
    required this.selected,
    required this.progress,
    required this.onChanged,
  });

  final Difficulty selected;
  final PlayerProgress progress;
  final ValueChanged<Difficulty> onChanged;

  static String blurb(Difficulty d) => switch (d) {
    Difficulty.easy => 'Small board, calm spawns. Learn the moves.',
    Difficulty.medium => 'More room, longer chains. The classic.',
    Difficulty.hard => 'Big board, 25% double spawns, deepest merges.',
  };

  @override
  State<DifficultyDropdown> createState() => _DifficultyDropdownState();
}

class _DifficultyDropdownState extends State<DifficultyDropdown> {
  bool _open = false;

  void _toggle() {
    HapticFeedback.selectionClick();
    setState(() => _open = !_open);
  }

  void _pick(Difficulty d) {
    HapticFeedback.selectionClick();
    setState(() => _open = false);
    if (d != widget.selected) widget.onChanged(d);
  }

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    final d = widget.selected;
    return Container(
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [BoxShadow(color: Color(0x1A000000), blurRadius: 12)],
      ),
      clipBehavior: Clip.antiAlias,
      child: AnimatedSize(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              button: true,
              expanded: _open,
              label: 'Difficulty: ${d.label}',
              excludeSemantics: true,
              child: InkWell(
                onTap: _toggle,
                child: _Row(
                  difficulty: d,
                  progress: widget.progress,
                  trailing: AnimatedRotation(
                    turns: _open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 260),
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: t.textSecondary,
                      size: 28,
                    ),
                  ),
                ),
              ),
            ),
            if (_open)
              for (final o in Difficulty.values)
                if (o != d) ...[
                  Divider(height: 1, color: t.slotColor),
                  Semantics(
                    button: true,
                    label: o.label,
                    excludeSemantics: true,
                    child: InkWell(
                      onTap: () => _pick(o),
                      child: _Row(
                        difficulty: o,
                        progress: widget.progress,
                        showBlurb: true,
                      ),
                    ),
                  ),
                ],
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.difficulty,
    required this.progress,
    this.trailing,
    this.showBlurb = false,
  });
  final Difficulty difficulty;
  final PlayerProgress progress;
  final Widget? trailing;
  final bool showBlurb;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    final d = difficulty;
    final color = t.accentFor(d.index);
    final max = LevelCatalog.levelsPerDifficulty * 3;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Row(
        children: [
          _GridPreview(size: d.boardSize, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      d.label.toUpperCase(),
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                        color: color,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${d.boardSize}×${d.boardSize}',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: t.textSecondary,
                      ),
                    ),
                  ],
                ),
                Text(
                  showBlurb
                      ? DifficultyDropdown.blurb(d)
                      : 'Level ${progress.currentLevel(d).number} next • '
                            '★ ${progress.starsIn(d)}/$max',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: t.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// A tiny N×N board in the difficulty's colour.
class _GridPreview extends StatelessWidget {
  const _GridPreview({required this.size, required this.color});
  final int size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    const box = 40.0;
    const gap = 2.0;
    return Container(
      width: box,
      height: box,
      padding: const EdgeInsets.all(gap),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          for (var r = 0; r < size; r++)
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(top: r == 0 ? 0 : gap),
                child: Row(
                  children: [
                    for (var c = 0; c < size; c++)
                      Expanded(
                        child: Container(
                          margin: EdgeInsets.only(left: c == 0 ? 0 : gap),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(
                              alpha: (r + c).isEven ? 0.85 : 0.55,
                            ),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
