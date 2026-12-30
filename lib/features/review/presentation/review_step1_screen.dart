import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/sync/providers.dart';
import '../../goals/domain/goal.dart';
import '../../habits/domain/habit.dart';
import '../../habits/domain/habit_check.dart';
import '../../home/presentation/area_ring_card.dart';
import '../../week/domain/weekly_summary.dart';
import '../domain/weekly_achievements.dart';
import 'review_reflection_section.dart';
import 'review_routes.dart';

/// Weekly review step 1: "Mira tu semana" (S1, S3, A3).
class ReviewStep1Screen extends ConsumerWidget {
  const ReviewStep1Screen({super.key, this.week});

  /// Week to review; defaults to the current week.
  final WeekRange? week;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final WeekRange range = week ?? ref.watch(currentWeekRangeProvider);
    final goalsAsync = ref.watch(goalsStreamProvider);
    final habitsAsync = ref.watch(habitsStreamProvider);
    final checksAsync = ref.watch(habitChecksStreamProvider);
    final blocksAsync = ref.watch(weeklyTimeBlocksForWeekProvider(range));
    final entriesAsync = ref.watch(weeklyTimeEntriesForWeekProvider(range));
    final areasAsync = ref.watch(areasStreamProvider);

    final all = [
      areasAsync,
      goalsAsync,
      habitsAsync,
      checksAsync,
      blocksAsync,
      entriesAsync,
    ];
    final hasError = all.any((a) => a.hasError);
    final isLoading = all.any((a) => a.value == null);

    Widget body;
    if (hasError) {
      body = const Center(
        child: Text(
          'No se pudo cargar tu semana.',
          style: TextStyle(color: ForgeColors.negative),
        ),
      );
    } else if (isLoading) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final summary = ref.watch(weekSummaryProvider(range));
      final achievements = computeWeeklyAchievements(
        summary: summary,
        goals: goalsAsync.value ?? const <Goal>[],
        habits: habitsAsync.value ?? const <Habit>[],
        checks: checksAsync.value ?? const <HabitCheck>[],
      );
      body = _Step1Body(
        range: range,
        summary: summary,
        achievements: achievements,
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Paso 1 de 3 · Mira tu semana')),
      body: body,
    );
  }
}

class _Step1Body extends StatelessWidget {
  const _Step1Body({
    required this.range,
    required this.summary,
    required this.achievements,
  });

  final WeekRange range;
  final WeeklySummary summary;
  final List<WeeklyAchievement> achievements;

  @override
  Widget build(BuildContext context) {
    final hasPlan = summary.totalPlanned > Duration.zero;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Text(
          'Forjaste ${formatForgeDuration(summary.totalReal)} esta semana',
          style: const TextStyle(
            color: ForgeColors.onSurface,
            fontSize: 24,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          hasPlan
              ? '${summary.realToPlannedPercent} % de lo que planificaste'
              : 'No planificaste horas esta semana',
          style: const TextStyle(
            color: ForgeColors.onSurfaceMuted,
            fontSize: 15,
          ),
        ),
        const SizedBox(height: 24),
        const _SectionTitle('Balance por áreas'),
        const SizedBox(height: 8),
        if (summary.areas.isEmpty)
          const _EmptyCard('Aún no tienes áreas activas.')
        else
          LayoutBuilder(
            builder: (context, constraints) {
              const spacing = 8.0;
              final columns = constraints.maxWidth >= 560 ? 5 : 3;
              final width =
                  (constraints.maxWidth - spacing * (columns - 1)) / columns;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  for (final area in summary.areas)
                    SizedBox(
                      width: width,
                      child: AreaRingCard(
                        key: ValueKey('review-ring-${area.area.id}'),
                        summary: area,
                      ),
                    ),
                ],
              );
            },
          ),
        const SizedBox(height: 24),
        Row(
          children: [
            const Expanded(child: _SectionTitle('Logros de la semana')),
            Container(
              key: const ValueKey('wins-counter'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: ForgeColors.surfaceHigh,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                achievements.length == 1
                    ? '1 victoria'
                    : '${achievements.length} victorias',
                style: const TextStyle(
                  color: ForgeColors.primary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (achievements.isEmpty)
          const _EmptyCard('Aún no hay logros esta semana.')
        else
          for (final a in achievements)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _AchievementTile(achievement: a),
            ),
        const SizedBox(height: 24),
        ReviewReflectionSection(
          week: range,
          footerBuilder: (context, saving, save) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 24),
              FilledButton(
                key: const ValueKey('step1-next'),
                onPressed: saving
                    ? null
                    : () async {
                        final saved = await save();
                        if (!saved || !context.mounted) return;
                        context.push(reviewPath(range.startDate, 'plan'));
                      },
                child: const Text('Siguiente: ajustar el plan'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      fontSize: 18,
      fontWeight: FontWeight.w600,
      color: ForgeColors.onSurface,
    ),
  );
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: ForgeColors.surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: ForgeColors.outline),
    ),
    child: Text(
      text,
      style: const TextStyle(color: ForgeColors.onSurfaceMuted),
    ),
  );
}

class _AchievementTile extends StatelessWidget {
  const _AchievementTile({required this.achievement});

  final WeeklyAchievement achievement;

  @override
  Widget build(BuildContext context) {
    final icon = switch (achievement.kind) {
      AchievementKind.goalHoursReached => Icons.schedule,
      AchievementKind.habitStreak => Icons.local_fire_department,
      AchievementKind.goalCompleted => Icons.emoji_events,
    };
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ForgeColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ForgeColors.outline),
      ),
      child: Row(
        children: [
          Icon(icon, color: ForgeColors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  achievement.title,
                  style: const TextStyle(
                    color: ForgeColors.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  achievement.detail,
                  style: const TextStyle(
                    color: ForgeColors.onSurfaceMuted,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
