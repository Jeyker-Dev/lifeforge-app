import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/sync/providers.dart';
import '../../week/domain/weekly_summary.dart';
import '../domain/weekly_review.dart';
import 'review_reflection_section.dart';

/// The saved review for the week starting on the given Monday.
final savedReviewProvider = StreamProvider.family<WeeklyReview?, DateTime>(
  (ref, weekStart) =>
      ref.watch(weeklyReviewRepositoryProvider).watchByWeek(weekStart),
);

/// Weekly review step 3: closes the review (S6, A2).
///
/// Writes nothing: the review was already saved with `upsert` in step 1.
class ReviewStep3Screen extends ConsumerWidget {
  const ReviewStep3Screen({super.key, required this.week});

  final WeekRange week;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reviewAsync = ref.watch(savedReviewProvider(week.startDate));
    final areas = ref.watch(areasStreamProvider).value ?? const [];
    final nameById = {for (final a in areas) a.id: a.name};
    final review = reviewAsync.value;
    final neglected = review?.neglectedAreas ?? const <NeglectedArea>[];
    final lesson = review?.lesson;
    final empty = neglected.isEmpty && (lesson == null || lesson.isEmpty);

    return Scaffold(
      appBar: AppBar(title: const Text('Paso 3 de 3 · Cierra la revisión')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          const Text(
            'Resumen de tu revisión',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: ForgeColors.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          if (empty)
            const Text(
              'No guardaste áreas descuidadas ni lección esta semana.',
              key: ValueKey('summary-empty'),
              style: TextStyle(color: ForgeColors.onSurfaceMuted),
            ),
          for (final n in neglected)
            ListTile(
              key: ValueKey('summary-neglected-${n.areaId}'),
              title: Text(nameById[n.areaId] ?? 'Área'),
              subtitle: Text(neglectReasonLabel(n.reason)),
            ),
          if (lesson != null && lesson.isNotEmpty)
            ListTile(
              key: const ValueKey('summary-lesson'),
              title: const Text('Lección de la semana'),
              subtitle: Text(lesson),
            ),
          const SizedBox(height: 16),
          FilledButton(
            key: const ValueKey('finish-review'),
            onPressed: () => context.go('/week'),
            child: const Text('Terminar'),
          ),
        ],
      ),
    );
  }
}
