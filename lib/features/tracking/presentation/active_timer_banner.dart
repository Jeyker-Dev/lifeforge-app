import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../day/domain/time_block.dart';
import '../../day/presentation/day_formatting.dart';
import '../../goals/domain/goal.dart';
import '../domain/running_timer.dart';
import 'tracking_formatting.dart';

/// Card shown on "Hoy" when a local stopwatch is running without a visible
/// timeline block (S3).
class ActiveTimerBanner extends StatelessWidget {
  const ActiveTimerBanner({
    super.key,
    required this.timer,
    required this.nowUtc,
    this.goal,
    this.block,
    required this.onStop,
  });

  final RunningTimer timer;
  final DateTime nowUtc;
  final Goal? goal;
  final TimeBlock? block;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final label = block?.title ?? goal?.title ?? 'Tiempo libre';
    final elapsed = nowUtc.toUtc().difference(timer.startedAt.toUtc());

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ForgeColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ForgeColors.primary, width: 1.5),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: ForgeColors.primary,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        'EN CURSO',
                        style: TextStyle(
                          color: ForgeColors.onPrimary,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Desde ${formatTimeOfDay24(timer.startedAt)}',
                      style: const TextStyle(
                        color: ForgeColors.onSurfaceMuted,
                        fontSize: 12,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  label,
                  style: const TextStyle(
                    color: ForgeColors.onSurface,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  formatElapsedStopwatch(elapsed),
                  style: const TextStyle(
                    color: ForgeColors.primary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
            onPressed: onStop,
            icon: const Icon(Icons.stop_circle_outlined, size: 18),
            label: const Text('Terminar'),
          ),
        ],
      ),
    );
  }
}
