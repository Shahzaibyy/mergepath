import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_services.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';
import '../game/domain/domain.dart';
import 'data/score_repository.dart';

/// 11 - Leaderboard: difficulty pills, podium for the top 3 and ranked rows.
/// Offline, so it ranks the player's own best runs on this device.
class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key, this.initial});
  final Difficulty? initial;

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  late Difficulty _d = widget.initial ?? Difficulty.medium;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    final entries = context.read<AppServices>().scores.top(_d);
    return Scaffold(
      body: GameBackground(
        child: SafeArea(
          child: Column(
            children: [
              const ScreenHeader(title: 'Leaderboard'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: PillTabs<Difficulty>(
                  values: Difficulty.values,
                  selected: _d,
                  labelOf: (d) => d.label,
                  colorOf: (d) => t.accentFor(d.index),
                  onChanged: (d) => setState(() => _d = d),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Your best runs on this device',
                style: TextStyle(color: t.textSecondary, fontSize: 12),
              ),
              const SizedBox(height: 12),
              if (entries.isEmpty)
                Expanded(child: _Empty(difficulty: _d))
              else ...[
                _Podium(entries: entries.take(3).toList()),
                const SizedBox(height: 12),
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: (entries.length - 3).clamp(0, 100),
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, i) =>
                        _Row(rank: i + 4, entry: entries[i + 3]),
                  ),
                ),
                _BestBar(entry: entries.first),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Podium extends StatelessWidget {
  const _Podium({required this.entries});
  final List<ScoreEntry> entries;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    // Display order: 2nd, 1st, 3rd.
    final order = [1, 0, 2];
    final heights = [92.0, 124.0, 72.0];
    final colors = [t.info, t.warning, t.danger];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var slot = 0; slot < 3; slot++)
            Expanded(
              child: Builder(
                builder: (_) {
                  final idx = order[slot];
                  final e = idx < entries.length ? entries[idx] : null;
                  return Column(
                    children: [
                      if (idx == 0)
                        Icon(
                          Icons.emoji_events_rounded,
                          color: t.warning,
                          size: 30,
                        ),
                      if (e != null) ...[
                        MiniTile(value: e.maxTile, size: 40),
                        const SizedBox(height: 4),
                        Text(
                          'Lv ${e.level}',
                          style: TextStyle(
                            fontSize: 11,
                            color: t.textSecondary,
                          ),
                        ),
                      ],
                      const SizedBox(height: 4),
                      Container(
                        height: heights[slot],
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          color: colors[slot],
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(16),
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '#${idx + 1}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 18,
                              ),
                            ),
                            Text(
                              e == null ? '-' : formatNumber(e.score),
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.rank, required this.entry});
  final int rank;
  final ScoreEntry entry;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    final d = entry.at;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 32,
            child: Text(
              '$rank',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                color: t.textSecondary,
              ),
            ),
          ),
          MiniTile(value: entry.maxTile, size: 30),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Level ${entry.level} • ${d.day}/${d.month}/${d.year}',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: t.textPrimary,
              ),
            ),
          ),
          if (entry.won)
            Icon(Icons.check_circle_rounded, color: t.success, size: 18),
          const SizedBox(width: 8),
          Text(
            formatNumber(entry.score),
            style: TextStyle(fontWeight: FontWeight.w900, color: t.textPrimary),
          ),
        ],
      ),
    );
  }
}

class _BestBar extends StatelessWidget {
  const _BestBar({required this.entry});
  final ScoreEntry entry;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: t.info,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          const Text(
            'YOUR BEST',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900),
          ),
          const Spacer(),
          Text(
            formatNumber(entry.score),
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
              fontSize: 18,
            ),
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.difficulty});
  final Difficulty difficulty;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.emoji_events_outlined, size: 64, color: t.textSecondary),
          const SizedBox(height: 8),
          Text(
            'No ${difficulty.label} runs yet.\nPlay a level to set a record!',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: t.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
