import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/sync/providers.dart';
import '../../day/domain/time_block.dart';
import '../../day/presentation/day_formatting.dart';
import '../../day/presentation/time_block_form_screen.dart';
import '../../week/domain/weekly_summary.dart';
import 'review_routes.dart';

/// Time blocks of a week, straight from [TimeBlockRepository.watchRange].
final reviewPlanBlocksProvider =
    StreamProvider.family<List<TimeBlock>, WeekRange>(
      (ref, week) => ref
          .watch(timeBlockRepositoryProvider)
          .watchRange(week.startDate, week.endDateInclusive),
    );

/// Weekly review step 2: "Ajustar el plan" of the following week (S6, A2).
///
/// Editing reuses [TimeBlockFormScreen], which saves through
/// `TimeBlockRepository.upsert` and its validation.
class ReviewStep2Screen extends ConsumerWidget {
  const ReviewStep2Screen({super.key, required this.week});

  /// The week being reviewed; the plan shown is the one after it.
  final WeekRange week;

  Future<void> _edit(BuildContext context, TimeBlock block) =>
      Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          fullscreenDialog: true,
          builder: (_) =>
              TimeBlockFormScreen(initialDate: block.date, block: block),
        ),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nextWeek = week.shiftWeeks(1);
    final blocksAsync = ref.watch(reviewPlanBlocksProvider(nextWeek));

    Widget body;
    if (blocksAsync.hasError) {
      body = const Center(
        child: Text(
          'No se pudo cargar el plan.',
          style: TextStyle(color: ForgeColors.negative),
        ),
      );
    } else if (blocksAsync.value == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final blocks = [...blocksAsync.value!]
        ..sort((a, b) => a.startAt.compareTo(b.startAt));
      body = ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          const Text(
            'Plan de la semana siguiente',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: ForgeColors.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          if (blocks.isEmpty)
            Container(
              key: const ValueKey('plan-empty'),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: ForgeColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: ForgeColors.outline),
              ),
              child: const Text(
                'La semana siguiente no tiene bloques planificados.',
                style: TextStyle(color: ForgeColors.onSurfaceMuted),
              ),
            )
          else
            for (final block in blocks)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  key: ValueKey('plan-block-${block.id}'),
                  tileColor: ForgeColors.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: const BorderSide(color: ForgeColors.outline),
                  ),
                  title: Text(block.title),
                  subtitle: Text(
                    '${formatDayHeaderDate(block.date)} · '
                    '${formatBlockTimeRange(block.startAt, block.endAt)}',
                  ),
                  trailing: const Icon(Icons.edit_outlined),
                  onTap: () => _edit(context, block),
                ),
              ),
          const SizedBox(height: 16),
          FilledButton(
            key: const ValueKey('step2-next'),
            onPressed: () => context.push(reviewPath(week.startDate, 'done')),
            child: const Text('Siguiente'),
          ),
          const SizedBox(height: 8),
          TextButton(
            key: const ValueKey('step2-skip'),
            onPressed: () => context.push(reviewPath(week.startDate, 'done')),
            child: const Text('Omitir por ahora'),
          ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Paso 2 de 3 · Ajustar el plan')),
      body: body,
    );
  }
}
