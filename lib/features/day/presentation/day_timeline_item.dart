import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../areas/domain/area.dart';
import '../../goals/domain/goal.dart';
import '../../tracking/presentation/tracking_formatting.dart';
import '../domain/time_block.dart';
import 'day_formatting.dart';

enum _BlockMenuAction { edit, delete }

/// Single vertical timeline row displaying a planned [TimeBlock].
class DayTimelineItem extends StatelessWidget {
  const DayTimelineItem({
    super.key,
    required this.block,
    required this.area,
    required this.goal,
    required this.isLast,
    required this.onEdit,
    required this.onDelete,
    this.isRunning = false,
    this.canStartTimer = false,
    this.elapsed,
    this.onStartTimer,
    this.onStopTimer,
  });

  final TimeBlock block;
  final Area? area;
  final Goal? goal;
  final bool isLast;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final bool isRunning;
  final bool canStartTimer;
  final Duration? elapsed;
  final VoidCallback? onStartTimer;
  final VoidCallback? onStopTimer;

  Color get _accentColor {
    if (block.kind == TimeBlockKind.protected) {
      return ForgeColors.protectedTime;
    }
    return area == null ? ForgeColors.primary : parseForgeHexColor(area!.color);
  }

  IconData get _nodeIcon {
    if (block.kind == TimeBlockKind.goal) {
      return Icons.flag_outlined;
    }
    return switch (block.protectedKind) {
      ProtectedBlockKind.rest => Icons.coffee_outlined,
      ProtectedBlockKind.sleep => Icons.bedtime_outlined,
      ProtectedBlockKind.buffer => Icons.hourglass_empty_outlined,
      null => Icons.shield_outlined,
    };
  }

  @override
  Widget build(BuildContext context) {
    final accent = _accentColor;
    final badgeLabel = block.kind == TimeBlockKind.protected
        ? protectedBlockKindLabel(block.protectedKind!)
        : (area?.name ?? 'Meta');
    final note = block.note?.trim();

    return Stack(
      children: [
        if (!isLast)
          Positioned(
            left: 15,
            top: 36,
            bottom: 4,
            child: Container(width: 2, color: ForgeColors.outline),
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _TimelineNode(icon: _nodeIcon, color: accent),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: onEdit,
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: ForgeColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isRunning
                            ? ForgeColors.primary
                            : ForgeColors.outlineControl,
                        width: isRunning ? 1.5 : 1,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                formatBlockTimeRange(
                                  block.startAt,
                                  block.endAt,
                                ),
                                style: const TextStyle(
                                  color: ForgeColors.onSurfaceMuted,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                            if (isRunning) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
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
                              const SizedBox(width: 6),
                            ],
                            _KindBadge(label: badgeLabel, color: accent),
                            PopupMenuButton<_BlockMenuAction>(
                              tooltip: 'Opciones de ${block.title}',
                              icon: const Icon(
                                Icons.more_vert,
                                size: 20,
                                color: ForgeColors.onSurfaceMuted,
                              ),
                              color: ForgeColors.surfaceHigh,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 32,
                                minHeight: 32,
                              ),
                              onSelected: (action) {
                                if (action == _BlockMenuAction.edit) {
                                  onEdit();
                                } else {
                                  onDelete();
                                }
                              },
                              itemBuilder: (context) => const [
                                PopupMenuItem(
                                  value: _BlockMenuAction.edit,
                                  child: Row(
                                    children: [
                                      Icon(Icons.edit_outlined, size: 20),
                                      SizedBox(width: 12),
                                      Text('Editar'),
                                    ],
                                  ),
                                ),
                                PopupMenuItem(
                                  value: _BlockMenuAction.delete,
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.delete_outline,
                                        size: 20,
                                        color: ForgeColors.negative,
                                      ),
                                      SizedBox(width: 12),
                                      Text(
                                        'Eliminar',
                                        style: TextStyle(
                                          color: ForgeColors.negative,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          block.title,
                          style: const TextStyle(
                            color: ForgeColors.onSurface,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (goal != null && goal!.title != block.title) ...[
                          const SizedBox(height: 2),
                          Text(
                            goal!.title,
                            style: const TextStyle(
                              color: ForgeColors.onSurfaceMuted,
                              fontSize: 13,
                            ),
                          ),
                        ],
                        if (note != null && note.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            note,
                            style: const TextStyle(
                              color: ForgeColors.onSurfaceMuted,
                              fontSize: 14,
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Text(
                              isRunning && elapsed != null
                                  ? '${formatElapsedStopwatch(elapsed!)} / ${formatBlockDuration(block.startAt, block.endAt)}'
                                  : formatBlockDuration(
                                      block.startAt,
                                      block.endAt,
                                    ),
                              style: TextStyle(
                                color: isRunning
                                    ? ForgeColors.primary
                                    : ForgeColors.onSurfaceMuted,
                                fontSize: 12,
                                fontWeight: isRunning
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            if (block.pendingSync) ...[
                              const SizedBox(width: 10),
                              const Text(
                                'pendiente de sincronizar',
                                style: TextStyle(
                                  color: ForgeColors.warning,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                            const Spacer(),
                            if (isRunning && onStopTimer != null)
                              FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(0, 36),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                  ),
                                ),
                                onPressed: onStopTimer,
                                icon: const Icon(
                                  Icons.stop_circle_outlined,
                                  size: 16,
                                ),
                                label: const Text('Terminar'),
                              )
                            else if (canStartTimer && onStartTimer != null)
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 36),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                ),
                                onPressed: onStartTimer,
                                icon: const Icon(Icons.play_arrow, size: 16),
                                label: const Text('Empezar'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _TimelineNode extends StatelessWidget {
  const _TimelineNode({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: ForgeColors.surface,
        shape: BoxShape.circle,
        border: Border.all(color: color.withValues(alpha: 0.7)),
      ),
      child: Icon(icon, size: 16, color: color),
    );
  }
}

class _KindBadge extends StatelessWidget {
  const _KindBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(radius: 3.5, backgroundColor: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
