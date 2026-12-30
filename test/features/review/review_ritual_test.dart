import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lifeforge/app/theme.dart';
import 'package:lifeforge/core/sync/providers.dart';
import 'package:lifeforge/features/areas/domain/area.dart';
import 'package:lifeforge/features/day/domain/time_block.dart';
import 'package:lifeforge/features/day/domain/time_block_repository.dart';
import 'package:lifeforge/features/goals/domain/goal.dart';
import 'package:lifeforge/features/goals/domain/goal_action.dart';
import 'package:lifeforge/features/review/domain/weekly_review.dart';
import 'package:lifeforge/features/review/domain/weekly_review_repository.dart';
import 'package:lifeforge/features/review/presentation/review_routes.dart';
import 'package:lifeforge/features/tracking/domain/time_entry.dart';

class _FakeBlocks implements TimeBlockRepository {
  _FakeBlocks(this.blocks);

  final List<TimeBlock> blocks;
  final ranges = <(DateTime, DateTime)>[];
  final upserts = <({String? id, String title})>[];

  @override
  Stream<List<TimeBlock>> watchRange(DateTime startDate, DateTime endDate) {
    ranges.add((startDate, endDate));
    return Stream.value(blocks);
  }

  @override
  Future<TimeBlock> upsert({
    String? id,
    required DateTime date,
    required DateTime startAt,
    required DateTime endAt,
    required TimeBlockKind kind,
    String? goalId,
    String? goalActionId,
    ProtectedBlockKind? protectedKind,
    required String title,
    String? note,
  }) async {
    upserts.add((id: id, title: title));
    return blocks.first;
  }

  @override
  Stream<List<TimeBlock>> watchByDate(DateTime date) => Stream.value(blocks);

  @override
  Future<void> delete(String id) async {}

  @override
  Future<List<TimeBlock>> copyDay({
    required DateTime sourceDate,
    required DateTime targetDate,
  }) async => const [];
}

class _FakeReviews implements WeeklyReviewRepository {
  _FakeReviews(this.saved, {this.failUpsert = false, this.pendingUpsert});

  final WeeklyReview? saved;
  final bool failUpsert;
  final Completer<void>? pendingUpsert;
  final upserts = <(DateTime, List<NeglectedArea>, String?)>[];
  var writes = 0;

  @override
  Stream<WeeklyReview?> watchByWeek(DateTime weekStart) => Stream.value(saved);

  @override
  Stream<List<WeeklyReview>> watchAll() => Stream.value(const []);

  @override
  Future<WeeklyReview> upsert({
    required DateTime weekStart,
    required List<NeglectedArea> neglectedAreas,
    String? lesson,
  }) async {
    writes++;
    upserts.add((weekStart, neglectedAreas, lesson));
    if (pendingUpsert != null) await pendingUpsert!.future;
    if (failUpsert) throw StateError('save failed');
    return WeeklyReview(
      id: saved?.id ?? 'r1',
      weekStart: weekStart,
      neglectedAreas: neglectedAreas,
      lesson: lesson,
      updatedAt: DateTime.utc(2026, 12, 2),
    );
  }

  @override
  Future<void> delete(String id) async {
    writes++;
  }
}

void main() {
  final today = DateTime(2026, 12, 2);
  final t0 = DateTime.utc(2026, 12, 2);
  final monday = DateTime.utc(2026, 11, 30);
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
  final nextStart = DateTime(2026, 12, 8, 10);
  final block = TimeBlock(
    id: 'b1',
    date: DateTime.utc(2026, 12, 8),
    startAt: nextStart.toUtc(),
    endAt: nextStart.add(const Duration(hours: 1)).toUtc(),
    kind: TimeBlockKind.goal,
    goalId: 'g1',
    title: 'Llamar',
    updatedAt: t0,
  );
  final saved = WeeklyReview(
    id: 'r1',
    weekStart: monday,
    neglectedAreas: const [
      NeglectedArea(areaId: 'a1', reason: NeglectReason.forgot),
    ],
    lesson: 'Agendar llamadas antes de cenar',
    updatedAt: t0,
  );

  Future<(_FakeBlocks, _FakeReviews)> pump(
    WidgetTester tester, {
    List<TimeBlock> nextBlocks = const [],
    List<TimeBlock> weekBlocks = const [],
    List<TimeEntry> weekEntries = const [],
    WeeklyReview? initialReview,
    bool useDefaultSaved = true,
    bool failUpsert = false,
    Completer<void>? pendingUpsert,
  }) async {
    final blocks = _FakeBlocks(nextBlocks);
    final reviews = _FakeReviews(
      useDefaultSaved ? saved : initialReview,
      failUpsert: failUpsert,
      pendingUpsert: pendingUpsert,
    );
    final router = GoRouter(
      initialLocation: reviewPath(monday),
      routes: [
        reviewRitualRoute(),
        GoRoute(
          path: '/week',
          builder: (_, _) => const Scaffold(body: Text('Pantalla Semana')),
        ),
      ],
    );
    addTearDown(router.dispose);
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          todayDateProvider.overrideWithValue(today),
          timeBlockRepositoryProvider.overrideWithValue(blocks),
          weeklyReviewRepositoryProvider.overrideWithValue(reviews),
          areasStreamProvider.overrideWith((ref) => Stream.value([area])),
          goalsStreamProvider.overrideWith((ref) => Stream.value([goal])),
          habitsStreamProvider.overrideWith((ref) => Stream.value(const [])),
          habitChecksStreamProvider.overrideWith(
            (ref) => Stream.value(const []),
          ),
          goalActionsStreamProvider.overrideWith(
            (ref, goalId) => Stream.value(const <GoalAction>[]),
          ),
          weeklyTimeBlocksForWeekProvider.overrideWith(
            (ref, week) => Stream.value(weekBlocks),
          ),
          weeklyTimeEntriesForWeekProvider.overrideWith(
            (ref, week) => Stream.value(weekEntries),
          ),
        ],
        child: MaterialApp.router(
          theme: buildForgeTheme(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (blocks, reviews);
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    final finder = find.byKey(ValueKey(key));
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('walks step 1 -> 2 -> 3 and finishes on Semana', (tester) async {
    final (blocks, reviews) = await pump(tester, nextBlocks: [block]);
    expect(find.text('Paso 1 de 3 · Mira tu semana'), findsOneWidget);

    await tapKey(tester, 'step1-next');
    expect(reviews.writes, 1);
    expect(find.text('Paso 2 de 3 · Ajustar el plan'), findsOneWidget);
    expect(find.byKey(const ValueKey('plan-block-b1')), findsOneWidget);
    // The plan shown is the week after the reviewed one.
    expect(blocks.ranges.last, (
      DateTime.utc(2026, 12, 7),
      DateTime.utc(2026, 12, 13),
    ));

    await tapKey(tester, 'step2-next');
    expect(find.text('Paso 3 de 3 · Cierra la revisión'), findsOneWidget);
    expect(find.text('Relaciones'), findsOneWidget);
    expect(find.text('Lo olvidé'), findsOneWidget);
    expect(find.text('Agendar llamadas antes de cenar'), findsOneWidget);

    await tapKey(tester, 'finish-review');
    expect(find.text('Pantalla Semana'), findsOneWidget);
    expect(blocks.upserts, isEmpty);
    // Steps 2 and 3 do not write again; only step 1 saved.
    expect(reviews.writes, 1);
  });

  testWidgets('"Omitir por ahora" jumps to step 3 without writing', (
    tester,
  ) async {
    final (blocks, reviews) = await pump(tester, nextBlocks: [block]);
    await tapKey(tester, 'step1-next');
    expect(reviews.writes, 1);

    await tapKey(tester, 'step2-skip');

    expect(find.text('Paso 3 de 3 · Cierra la revisión'), findsOneWidget);
    expect(blocks.upserts, isEmpty);
    expect(reviews.writes, 1);
  });

  testWidgets(
    'step 1 next saves neglected areas and lesson before navigating',
    (tester) async {
      final start = DateTime(2026, 12, 2, 10).toUtc();
      final (_, reviews) = await pump(
        tester,
        useDefaultSaved: false,
        weekBlocks: [
          TimeBlock(
            id: 'wb1',
            date: DateTime.utc(2026, 12, 2),
            startAt: start,
            endAt: start.add(const Duration(hours: 3)),
            kind: TimeBlockKind.goal,
            goalId: 'g1',
            title: 'Llamar',
            updatedAt: t0,
          ),
        ],
        weekEntries: [
          TimeEntry(
            id: 'we1',
            startedAt: start,
            endedAt: start.add(const Duration(hours: 1)),
            goalId: 'g1',
            updatedAt: t0,
          ),
        ],
      );

      await tester.tap(find.text('Falta de tiempo'));
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('weekly-lesson-field')),
        '  Bloquear llamadas en el calendario  ',
      );
      await tapKey(tester, 'step1-next');

      expect(reviews.upserts, hasLength(1));
      final (weekStart, neglected, lesson) = reviews.upserts.single;
      expect(weekStart, monday);
      expect(neglected, [
        const NeglectedArea(areaId: 'a1', reason: NeglectReason.noTime),
      ]);
      expect(lesson, 'Bloquear llamadas en el calendario');
      expect(find.text('Paso 2 de 3 · Ajustar el plan'), findsOneWidget);
    },
  );

  testWidgets('step 1 next saves empty review with null lesson', (
    tester,
  ) async {
    final (_, reviews) = await pump(tester, useDefaultSaved: false);

    await tapKey(tester, 'step1-next');

    expect(reviews.upserts, hasLength(1));
    final (weekStart, neglected, lesson) = reviews.upserts.single;
    expect(weekStart, monday);
    expect(neglected, isEmpty);
    expect(lesson, isNull);
    expect(find.text('Paso 2 de 3 · Ajustar el plan'), findsOneWidget);
  });

  testWidgets('step 1 next shows error and stays on step 1 when save fails', (
    tester,
  ) async {
    final (_, reviews) = await pump(
      tester,
      useDefaultSaved: false,
      failUpsert: true,
    );

    await tapKey(tester, 'step1-next');

    expect(reviews.upserts, hasLength(1));
    expect(find.text('No se pudo guardar la revisión.'), findsOneWidget);
    expect(find.text('Paso 1 de 3 · Mira tu semana'), findsOneWidget);
    expect(find.text('Paso 2 de 3 · Ajustar el plan'), findsNothing);
  });

  testWidgets('step 1 buttons are disabled while saving', (tester) async {
    final completer = Completer<void>();
    final (_, reviews) = await pump(
      tester,
      useDefaultSaved: false,
      pendingUpsert: completer,
    );

    final nextFinder = find.byKey(const ValueKey('step1-next'));
    await tester.ensureVisible(nextFinder);
    await tester.tap(nextFinder);
    await tester.pump();

    expect(tester.widget<FilledButton>(nextFinder).onPressed, isNull);
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('save-review-reflection')),
          )
          .onPressed,
      isNull,
    );
    expect(reviews.writes, 1);

    completer.complete();
    await tester.pumpAndSettle();
    expect(find.text('Paso 2 de 3 · Ajustar el plan'), findsOneWidget);
  });

  testWidgets('editing a block in step 2 saves through upsert', (tester) async {
    final (blocks, _) = await pump(tester, nextBlocks: [block]);
    await tapKey(tester, 'step1-next');

    await tapKey(tester, 'plan-block-b1');
    expect(find.text('Editar bloque'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('block-title-field')),
      'Llamar a mamá',
    );
    await tester.tap(find.text('Guardar cambios'));
    await tester.pumpAndSettle();

    expect(blocks.upserts, [(id: 'b1', title: 'Llamar a mamá')]);
    expect(find.text('Paso 2 de 3 · Ajustar el plan'), findsOneWidget);
  });

  testWidgets('step 2 shows an empty state without blocks', (tester) async {
    await pump(tester);
    await tapKey(tester, 'step1-next');

    expect(find.byKey(const ValueKey('plan-empty')), findsOneWidget);
    expect(find.byKey(const ValueKey('step2-skip')), findsOneWidget);
  });

  testWidgets('omits out-of-scope S7 texts across all ritual steps', (
    tester,
  ) async {
    const forbidden = ['Visible en tu resumen anual', 'Guardado automático'];
    void expectNone() {
      for (final text in forbidden) {
        expect(find.text(text), findsNothing);
      }
    }

    await pump(tester, nextBlocks: [block]);
    expect(find.text('Paso 1 de 3 · Mira tu semana'), findsOneWidget);
    expectNone();

    await tapKey(tester, 'step1-next');
    expect(find.text('Paso 2 de 3 · Ajustar el plan'), findsOneWidget);
    expectNone();

    await tapKey(tester, 'step2-next');
    expect(find.text('Paso 3 de 3 · Cierra la revisión'), findsOneWidget);
    expectNone();
  });
}
