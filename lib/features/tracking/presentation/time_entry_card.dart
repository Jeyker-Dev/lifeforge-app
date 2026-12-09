import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../areas/domain/area.dart';
import '../../day/domain/time_block.dart';
import '../../day/presentation/day_formatting.dart';
import '../../goals/domain/goal.dart';
import '../domain/time_entry.dart';

/// Immutable logged time entry card with logical deletion only (S4 / ADR-002).
class TimeEntryCard extends StatelessWidget {
  const TimeEntryCard({
    super.key,
    required this.entry,
    this.area,
    this.goal,
    this.block,
    required this.onDelete,
  });

  final TimeEntry entry;
  final Area? area;
  final Goal? goal;
  final TimeBlock? block;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final accent = area == null
        ? ForgeColors.onSurfaceMuted
        : parseForgeHexColor(area!.color);
    final title = block?.title ?? goal?.title ?? 'Tiempo libre';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: ForgeColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ForgeColors.outline),
      ),
      child: Row(
        children: [
          CircleAvatar(radius: 5, backgroundColor: accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: ForgeColors.onSurface,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Text(
                      '${formatBlockTimeRange(entry.startedAt, entry.endedAt)} · ${formatBlockDuration(entry.startedAt, entry.endedAt)}',
                      style: const TextStyle(
                        color: ForgeColors.onSurfaceMuted,
                        fontSize: 12,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (area != null) ...[
                      const SizedBox(width: 8),
                      Text(
                        area!.name,
                        style: TextStyle(
                          color: accent,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ],
                ),
                if (entry.pendingSync)
                  const Text(
                    'pendiente de sincronizar',
                    style: TextStyle(color: ForgeColors.warning, fontSize: 11),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Eliminar registro',
            icon: const Icon(
              Icons.delete_outline,
              color: ForgeColors.onSurfaceMuted,
              size: 20,
            ),
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}
