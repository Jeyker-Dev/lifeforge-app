import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeforge/app/theme.dart';
import 'package:lifeforge/core/sync/providers.dart';
import 'package:lifeforge/features/areas/domain/area.dart';
import 'package:lifeforge/features/day/domain/time_block.dart';
import 'package:lifeforge/features/goals/domain/goal.dart';
import 'package:lifeforge/features/review/domain/weekly_review.dart';
import 'package:lifeforge/features/review/domain/weekly_review_repository.dart';
import 'package:lifeforge/features/review/presentation/review_reflection_section.dart';
import 'package:lifeforge/features/tracking/domain/time_entry.dart';

class _FakeRepo implements WeeklyReviewRepository {
  final upserts = <(DateTime, List<NeglectedArea>, String?)>[];

  @override
  Stream<WeeklyReview?> watchByWeek(DateTime weekStart) => Stream.value(null);

  @override
  Future<WeeklyReview> upsert({
    required DateTime weekStart,
    required List<NeglectedArea> neglectedAreas,
    String? lesson,
  }) async {
    upserts.add((weekStart, neglectedAreas, lesson));
    return WeeklyReview(
      id: 'r1',
      weekStart: weekStart,
      neglectedAreas: neglectedAreas,
      lesson: lesson,
      updatedAt: DateTime.utc(2026, 12, 2),
    );
  }

  @override
  Stream<List<WeeklyReview>> watchAll() => Stream.value(const []);

  @override
  Future<void> delete(String id) async {}
}

void main() {
  final today = DateTime(2026, 12, 2);
  final t0 = DateTime.utc(2026, 12, 2);
  final start = DateTime(2026, 12, 2, 10).toUtc();

  final area = Area(
    id: 'a1',
    name: 'Relaciones',
    color: '#E07A5F',
    position: 0,
    updatedAt: t0,
  );
  final goal = Goal(
    id: 'g1',
    areaId: 'a1',
    title: 'Llamar a la familia',
    weeklyHoursTarget: 3,
    status: GoalStatus.active,
    updatedAt: t0,
  );

  TimeBlock block(Duration d) => TimeBlock(
    id: 'b1',
    date: DateTime.utc(2026, 12, 2),
    startAt: start,
    endAt: start.add(d),
    kind: TimeBlockKind.goal,
    goalId: 'g1',
    title: 'Llamar',
    updatedAt: t0,
  );

  TimeEntry entry(Duration d) => TimeEntry(
    id: 'e1',
    startedAt: start,
    endedAt: start.add(d),
    goalId: 'g1',
    updatedAt: t0,
  );

  Future<_FakeRepo> pump(
    WidgetTester tester, {
    List<TimeBlock> blocks = const [],
    List<TimeEntry> entries = const [],
  }) async {
    final repo = _FakeRepo();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          todayDateProvider.overrideWithValue(today),
          weeklyReviewRepositoryProvider.overrideWithValue(repo),
          areasStreamProvider.overrideWith((ref) => Stream.value([area])),
          goalsStreamProvider.overrideWith((ref) => Stream.value([goal])),
          weeklyTimeBlocksForWeekProvider.overrideWith(
            (ref, week) => Stream.value(blocks),
          ),
          weeklyTimeEntriesForWeekProvider.overrideWith(
            (ref, week) => Stream.value(entries),
          ),
        ],
        child: MaterialApp(
          theme: buildForgeTheme(),
          home: const Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: ReviewReflectionSection(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return repo;
  }

  testWidgets('shows a neglected area with reasons and saves the choice', (
    tester,
  ) async {
    final repo = await pump(
      tester,
      blocks: [block(const Duration(hours: 3))],
      entries: [entry(const Duration(hours: 1))],
    );

    expect(
      find.text('Relaciones: 1 h de 3 h. ¿Qué lo impidió?'),
      findsOneWidget,
    );
    for (final label in [
      'Falta de tiempo',
      'Lo olvidé',
      'Plan poco realista',
      'Otro',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(
      find.text(
        'Una lección de esta semana... '
        '(p. ej., agendar llamadas familiares antes de cenar)',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Lo olvidé'));
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('weekly-lesson-field')),
      '  Agendar llamadas  ',
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('save-review-reflection')),
    );
    await tester.tap(find.byKey(const ValueKey('save-review-reflection')));
    await tester.pumpAndSettle();

    final (weekStart, neglected, lesson) = repo.upserts.single;
    expect(weekStart, DateTime.utc(2026, 11, 30));
    expect(neglected, [
      const NeglectedArea(areaId: 'a1', reason: NeglectReason.forgot),
    ]);
    expect(lesson, 'Agendar llamadas');
  });

  testWidgets('shows no neglected areas when real reaches 50 % of planned', (
    tester,
  ) async {
    await pump(
      tester,
      blocks: [block(const Duration(hours: 2))],
      entries: [entry(const Duration(hours: 1))],
    );

    expect(find.byKey(const ValueKey('neglected-empty-none')), findsOneWidget);
    expect(find.text('Falta de tiempo'), findsNothing);
  });

  testWidgets('shows an empty state without planned hours', (tester) async {
    final repo = await pump(tester);

    expect(
      find.byKey(const ValueKey('neglected-empty-no-plan')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('save-review-reflection')));
    await tester.pumpAndSettle();
    expect(repo.upserts.single.$2, isEmpty);
    expect(repo.upserts.single.$3, isNull);
  });

  testWidgets('lesson field enforces the max length and shows the counter', (
    tester,
  ) async {
    await pump(tester);

    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('weekly-lesson-field')),
    );
    expect(field.maxLength, maxWeeklyLessonLength);

    await tester.enterText(
      find.byKey(const ValueKey('weekly-lesson-field')),
      'x' * (maxWeeklyLessonLength + 50),
    );
    await tester.pump();
    expect(
      find.text('$maxWeeklyLessonLength/$maxWeeklyLessonLength'),
      findsOneWidget,
    );
  });
}
