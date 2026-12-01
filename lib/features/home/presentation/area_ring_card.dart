import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../week/domain/weekly_summary.dart';

/// Grid section displaying weekly progress rings for each active life area (S6).
class AreaRingsSection extends StatelessWidget {
  const AreaRingsSection({super.key, required this.areas});

  final List<AreaWeeklySummary> areas;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'ÁREAS DE VIDA',
            style: TextStyle(
              color: ForgeColors.onSurfaceMuted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              const spacing = 8.0;
              final columns = constraints.maxWidth >= 560 ? 5 : 3;
              final cardWidth =
                  (constraints.maxWidth - spacing * (columns - 1)) / columns;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  for (final summary in areas)
                    SizedBox(
                      width: cardWidth,
                      child: AreaRingCard(
                        key: ValueKey('area-ring-${summary.area.id}'),
                        summary: summary,
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Progress ring card for a single [AreaWeeklySummary] (solid real arc, dashed
/// planned arc, percentage, area name, and `real / target` hours).
class AreaRingCard extends StatelessWidget {
  const AreaRingCard({super.key, required this.summary});

  final AreaWeeklySummary summary;

  @override
  Widget build(BuildContext context) {
    final areaColor = parseForgeHexColor(summary.area.color);
    final realLabel = formatForgeDuration(summary.real);
    final targetLabel = formatForgeDuration(summary.target);

    return Semantics(
      label:
          '${summary.area.name}: ${summary.realToTargetPercent}%, '
          '$realLabel de $targetLabel',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        decoration: BoxDecoration(
          color: ForgeColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: ForgeColors.outline),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 56,
              height: 56,
              child: CustomPaint(
                painter: _AreaRingPainter(
                  color: areaColor,
                  realRatio: summary.realToTargetRatio,
                  plannedRatio: summary.plannedToTargetRatio,
                ),
                child: Center(
                  child: Text(
                    '${summary.realToTargetPercent}%',
                    style: const TextStyle(
                      color: ForgeColors.onSurface,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              summary.area.name,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: ForgeColors.onSurface,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '$realLabel / $targetLabel',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: ForgeColors.onSurfaceMuted,
                fontSize: 12,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AreaRingPainter extends CustomPainter {
  const _AreaRingPainter({
    required this.color,
    required this.realRatio,
    required this.plannedRatio,
  });

  final Color color;
  final double realRatio;
  final double plannedRatio;

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 5.0;
    const startAngle = -math.pi / 2;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = ForgeColors.outline
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, trackPaint);

    if (plannedRatio > 0) {
      final plannedPaint = Paint()
        ..color = color.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      final totalSweep = 2 * math.pi * plannedRatio;
      const dashStep = 0.24;
      const dashAngle = 0.12;
      for (var offset = 0.0; offset < totalSweep; offset += dashStep) {
        final sweep = math.min(dashAngle, totalSweep - offset);
        canvas.drawArc(rect, startAngle + offset, sweep, false, plannedPaint);
      }
    }

    if (realRatio > 0) {
      final realPaint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        rect,
        startAngle,
        2 * math.pi * realRatio,
        false,
        realPaint,
      );
    }
  }

  @override
  bool shouldRepaint(_AreaRingPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.realRatio != realRatio ||
      oldDelegate.plannedRatio != plannedRatio;
}
