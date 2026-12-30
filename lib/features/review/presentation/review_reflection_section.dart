import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/sync/providers.dart';
import '../../week/domain/weekly_summary.dart';
import '../domain/neglected_areas.dart';
import '../domain/weekly_review.dart';
import '../domain/weekly_review_repository.dart';

const _reasonLabels = <NeglectReason, String>{
  NeglectReason.noTime: 'Falta de tiempo',
  NeglectReason.forgot: 'Lo olvidé',
  NeglectReason.unrealisticPlan: 'Plan poco realista',
  NeglectReason.other: 'Otro',
};

/// Spanish label of a [NeglectReason].
String neglectReasonLabel(NeglectReason reason) => _reasonLabels[reason]!;

/// Builds and persists a weekly review through [repository].
///
/// Includes only neglected areas that have a selected reason and stores a blank
/// lesson as `null`. Always saves even when both are empty (S2, L14).
Future<WeeklyReview> saveWeeklyReview({
  required WeeklyReviewRepository repository,
  required DateTime weekStart,
  required List<AreaWeeklySummary> neglected,
  required Map<String, NeglectReason> reasons,
  required String lessonText,
}) {
  final lesson = lessonText.trim();
  return repository.upsert(
    weekStart: weekStart,
    neglectedAreas: [
      for (final a in neglected)
        if (reasons[a.area.id] != null)
          NeglectedArea(areaId: a.area.id, reason: reasons[a.area.id]!),
    ],
    lesson: lesson.isEmpty ? null : lesson,
  );
}

/// Neglected areas with their reason, plus the weekly lesson (S4, S5, A1).
///
/// Saves both with [WeeklyReviewRepository.upsert]. It is a plain column so
/// the review flow can place it inside its own scroll view.
class ReviewReflectionSection extends ConsumerStatefulWidget {
  const ReviewReflectionSection({super.key, this.week, this.footerBuilder});

  /// Week to review; defaults to the current week.
  final WeekRange? week;

  /// Optional builder for trailing controls below the save button.
  ///
  /// Receives whether a save is in progress and a callback that runs the same
  /// save logic as the "Guardar" button, returning `true` when it succeeds.
  final Widget Function(
    BuildContext context,
    bool saving,
    Future<bool> Function() save,
  )?
  footerBuilder;

  @override
  ConsumerState<ReviewReflectionSection> createState() =>
      _ReviewReflectionSectionState();
}

class _ReviewReflectionSectionState
    extends ConsumerState<ReviewReflectionSection> {
  final _lessonController = TextEditingController();
  final _reasons = <String, NeglectReason>{};
  bool _saving = false;

  WeekRange get _range => widget.week ?? ref.read(currentWeekRangeProvider);

  @override
  void initState() {
    super.initState();
    _prefillFromSavedReview();
  }

  Future<void> _prefillFromSavedReview() async {
    final saved = await ref
        .read(weeklyReviewRepositoryProvider)
        .watchByWeek(_range.startDate)
        .first;
    if (!mounted || saved == null) return;
    setState(() {
      for (final n in saved.neglectedAreas) {
        _reasons.putIfAbsent(n.areaId, () => n.reason);
      }
      if (_lessonController.text.isEmpty) {
        _lessonController.text = saved.lesson ?? '';
      }
    });
  }

  @override
  void dispose() {
    _lessonController.dispose();
    super.dispose();
  }

  Future<bool> _save(
    List<AreaWeeklySummary> neglected, {
    bool showSuccess = true,
  }) async {
    if (_saving) return false;
    setState(() => _saving = true);
    try {
      await saveWeeklyReview(
        repository: ref.read(weeklyReviewRepositoryProvider),
        weekStart: _range.startDate,
        neglected: neglected,
        reasons: _reasons,
        lessonText: _lessonController.text,
      );
      if (mounted && showSuccess) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Revisión guardada')));
      }
      return true;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo guardar la revisión.')),
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = ref.watch(weekSummaryProvider(_range));
    final hasPlan = summary.totalPlanned > Duration.zero;
    final neglected = findNeglectedAreas(summary);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Title('Áreas descuidadas'),
        const SizedBox(height: 8),
        if (!hasPlan)
          const _Note(
            key: ValueKey('neglected-empty-no-plan'),
            text: 'No planificaste horas esta semana.',
          )
        else if (neglected.isEmpty)
          const _Note(
            key: ValueKey('neglected-empty-none'),
            text: 'Ninguna área quedó descuidada esta semana.',
          )
        else
          for (final a in neglected)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _NeglectedAreaCard(
                summary: a,
                selected: _reasons[a.area.id],
                onSelected: (r) => setState(() => _reasons[a.area.id] = r),
              ),
            ),
        const SizedBox(height: 16),
        const _Title('Lección de la semana'),
        const SizedBox(height: 8),
        TextField(
          key: const ValueKey('weekly-lesson-field'),
          controller: _lessonController,
          maxLength: maxWeeklyLessonLength,
          maxLines: 4,
          decoration: const InputDecoration(
            hintText:
                'Una lección de esta semana... '
                '(p. ej., agendar llamadas familiares antes de cenar)',
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          key: const ValueKey('save-review-reflection'),
          onPressed: _saving ? null : () => _save(neglected),
          child: const Text('Guardar'),
        ),
        if (widget.footerBuilder != null)
          widget.footerBuilder!(
            context,
            _saving,
            () => _save(neglected, showSuccess: false),
          ),
      ],
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);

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

class _Note extends StatelessWidget {
  const _Note({super.key, required this.text});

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

class _NeglectedAreaCard extends StatelessWidget {
  const _NeglectedAreaCard({
    required this.summary,
    required this.selected,
    required this.onSelected,
  });

  final AreaWeeklySummary summary;
  final NeglectReason? selected;
  final ValueChanged<NeglectReason> onSelected;

  @override
  Widget build(BuildContext context) => Container(
    key: ValueKey('neglected-${summary.area.id}'),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: ForgeColors.surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: ForgeColors.outline),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${summary.area.name}: ${formatForgeDuration(summary.real)} de '
          '${formatForgeDuration(summary.planned)}. ¿Qué lo impidió?',
          style: const TextStyle(
            color: ForgeColors.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final reason in NeglectReason.values)
              ChoiceChip(
                key: ValueKey('reason-${summary.area.id}-${reason.wireName}'),
                label: Text(_reasonLabels[reason]!),
                selected: selected == reason,
                onSelected: (_) => onSelected(reason),
              ),
          ],
        ),
      ],
    ),
  );
}
