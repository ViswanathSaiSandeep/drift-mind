import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../analytics/provider/usage_provider.dart';

class FocusTab extends ConsumerWidget {
  const FocusTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final focusStatsAsync = ref.watch(focusStatsProvider);
    final focusScoreAsync = ref.watch(focusScoreProvider);
    final sotAsync = ref.watch(totalScreenTimeProvider);
    final unlocksAsync = ref.watch(unlockCountProvider);

    final score = focusScoreAsync.value ?? 85;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Focus Mindset'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () {
              ref.invalidate(focusStatsProvider);
              ref.invalidate(focusScoreProvider);
              ref.invalidate(totalScreenTimeProvider);
              ref.invalidate(unlockCountProvider);
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: focusStatsAsync.when(
        data: (stats) {
          final interruptions = stats['interruptions'] as int? ?? 0;
          final longestMs = stats['longestSessionMs'] as int? ?? (30 * 60 * 1000);
          final longestDuration = Duration(milliseconds: longestMs);
          final sot = sotAsync.value ?? Duration.zero;
          final unlocks = unlocksAsync.value ?? 12;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            physics: const BouncingScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Local AI Focus Inference',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 20),
                _buildFocusRing(context, score),
                const SizedBox(height: 32),
                Row(
                  children: [
                    Expanded(
                      child: _buildStatTile(
                        context,
                        'App Switches',
                        '$interruptions',
                        Icons.bolt_rounded,
                        interruptions > 10 ? Colors.orange : Colors.green,
                        'Last 2 hours',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildStatTile(
                        context,
                        'Longest Flow',
                        '${longestDuration.inMinutes}m',
                        Icons.timer_outlined,
                        Colors.blue,
                        'Continuous session',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _buildStatTile(
                        context,
                        'Device Unlocks',
                        '$unlocks',
                        Icons.lock_open_rounded,
                        unlocks > 40 ? Colors.amber.shade800 : Colors.purple,
                        'Daily session unlocks',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildStatTile(
                        context,
                        'Daily Usage',
                        '${sot.inHours}h ${sot.inMinutes % 60}m',
                        Icons.screen_search_desktop_outlined,
                        Colors.teal,
                        'Total screen time',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                _buildAdviceCard(context, score, interruptions, longestDuration.inMinutes, sot),
              ],
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Focus analysis failed: $e')),
      ),
    );
  }

  Widget _buildFocusRing(BuildContext context, int score) {
    final theme = Theme.of(context);
    final Color scoreColor = score >= 85
        ? const Color(0xFF10B981)
        : score >= 65
            ? Colors.amber.shade700
            : const Color(0xFFF43F5E);

    String tierLabel;
    if (score >= 85) {
      tierLabel = 'Focus Master';
    } else if (score >= 65) {
      tierLabel = 'Balanced Flow';
    } else if (score >= 45) {
      tierLabel = 'Moderate Focus';
    } else {
      tierLabel = 'High Distraction Risk';
    }

    return Center(
      child: Column(
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                height: 220,
                width: 220,
                child: CircularProgressIndicator(
                  value: score / 100.0,
                  strokeWidth: 18,
                  strokeCap: StrokeCap.round,
                  backgroundColor: scoreColor.withValues(alpha: 0.15),
                  color: scoreColor,
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$score%',
                    style: theme.textTheme.displayLarge?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: scoreColor,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: scoreColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      tierLabel,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: scoreColor,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatTile(
      BuildContext context, String title, String value, IconData icon, Color color, String subtitle) {
    return Card(
      elevation: 0,
      color: color.withValues(alpha: 0.08),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: color.withValues(alpha: 0.2), width: 1),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 20),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              value,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: color,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAdviceCard(
      BuildContext context, int score, int interruptions, int longestMins, Duration sot) {
    final theme = Theme.of(context);

    String localAiAdviceText;
    if (score >= 85) {
      localAiAdviceText =
          'Local AI evaluation: Optimal cognitive retention! You sustained a $longestMins-minute unbroken deep focus block with minimal app switching ($interruptions interruptions).';
    } else if (score >= 65) {
      localAiAdviceText =
          'Local AI evaluation: Stable focus balance. Consider enabling App Lock for your top used apps to extend your continuous flow blocks beyond $longestMins minutes.';
    } else {
      localAiAdviceText =
          'Local AI evaluation: Frequent context switching detected ($interruptions interruptions in the last 2 hours). Set up 20-minute focus sessions to build deep concentration habits.';
    }

    return Card(
      elevation: 0,
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.psychology_rounded, color: theme.colorScheme.primary, size: 28),
                const SizedBox(width: 12),
                Text(
                  'Local AI Focus Insight',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              localAiAdviceText,
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}
