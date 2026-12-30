import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lifeforge/app/theme.dart';
import 'package:lifeforge/core/db/app_database.dart';
import 'package:lifeforge/core/db/database_provider.dart';
import 'package:lifeforge/core/network/providers.dart';
import 'package:lifeforge/core/sync/providers.dart';
import 'package:lifeforge/core/sync/sync_exceptions.dart';
import 'package:lifeforge/features/areas/data/drift_area_repository.dart';
import 'package:lifeforge/features/auth/domain/auth.dart';
import 'package:lifeforge/features/day/data/drift_time_block_repository.dart';
import 'package:lifeforge/features/day/domain/time_block.dart';
import 'package:lifeforge/features/goals/data/drift_goal_repository.dart';
import 'package:lifeforge/features/goals/domain/goal.dart';
import 'package:lifeforge/features/tracking/data/drift_time_entry_repository.dart';
import 'package:lifeforge/features/week/presentation/week_screen.dart';

import '../../fakes.dart';

void main() {
  // Wednesday 2026-12-02 inside Monday 2026-11-30 .. Sunday 2026-12-06 week.
  final today = DateTime(2026, 12, 2);

  Future<void> pumpWeek(
    WidgetTester tester,
    AppDatabase db, {
    DateTime? todayOverride,
    GoRouter? router,
  }) async {
    final store = InMemoryTokenStore(
      const AuthTokens(accessToken: 'a', refreshToken: 'r'),
    );
    final areasRemote = FakeAreasRemote()
      ..putError = const SyncNetworkException()
      ..pullError = const SyncNetworkException();
    final goalsRemote = FakeGoalsRemote()
      ..putError = const SyncNetworkException()
      ..pullError = const SyncNetworkException();
    final actionsRemote = FakeGoalActionsRemote()
      ..putError = const SyncNetworkException()
      ..pullError = const SyncNetworkException();
    final blocksRemote = FakeTimeBlocksRemote()
      ..putError = const SyncNetworkException()
      ..pullError = const SyncNetworkException();
    final entriesRemote = FakeTimeEntriesRemote()
      ..putError = const SyncNetworkException()
      ..pullError = const SyncNetworkException();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStoreProvider.overrideWithValue(store),
          authGatewayProvider.overrideWithValue(FakeAuthGateway()),
          appDatabaseProvider.overrideWithValue(db),
          areasRemoteProvider.overrideWithValue(areasRemote),
          goalsRemoteProvider.overrideWithValue(goalsRemote),
          goalActionsRemoteProvider.overrideWithValue(actionsRemote),
          timeBlocksRemoteProvider.overrideWithValue(blocksRemote),
          timeEntriesRemoteProvider.overrideWithValue(entriesRemote),
          habitsRemoteProvider.overrideWithValue(
            FakeHabitsRemote()
              ..putError = const SyncNetworkException()
              ..pullError = const SyncNetworkException(),
          ),
          habitChecksRemoteProvider.overrideWithValue(
            FakeHabitChecksRemote()
              ..putError = const SyncNetworkException()
              ..pullError = const SyncNetworkException(),
          ),
          todayDateProvider.overrideWithValue(todayOverride ?? today),
          connectivityStreamProvider.overrideWith(
            (ref) => const Stream.empty(),
          ),
        ],
        child: router == null
            ? MaterialApp(theme: buildForgeTheme(), home: const WeekScreen())
            : MaterialApp.router(
                theme: buildForgeTheme(),
                routerConfig: router,
              ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'renders weekly summary, POR ÁREA, and POR META grouped by area with real repository data (S6, A1)',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final areaRepo = DriftAreaRepository(db);
      final goalRepo = DriftGoalRepository(db);
      final blockRepo = DriftTimeBlockRepository(db);
      final entryRepo = DriftTimeEntryRepository(db);

      final salud = await areaRepo.create(name: 'Salud', color: '#E07A5F');
      final carrera = await areaRepo.create(name: 'Carrera', color: '#D4A373');
      await (db.update(db.areas)..where((a) => a.id.equals(salud.id))).write(
        const AreasCompanion(position: Value(0)),
      );
      await (db.update(db.areas)..where((a) => a.id.equals(carrera.id))).write(
        const AreasCompanion(position: Value(1)),
      );

      final gRun = await goalRepo.upsert(
        areaId: salud.id,
        title: 'Correr 10 km',
        metricCurrent: 2,
        metricTarget: 10,
        metricUnit: 'km',
        weeklyHoursTarget: 4,
      );
      final gJob = await goalRepo.upsert(
        areaId: carrera.id,
        title: 'Conseguir trabajo',
        metricCurrent: 1,
        metricTarget: 5,
        metricUnit: 'entrevistas',
        weeklyHoursTarget: 6,
      );
      // Completed goal with no activity this week should not appear in POR META.
      await goalRepo.upsert(
        areaId: carrera.id,
        title: 'Armar CV',
        metricCurrent: 1,
        metricTarget: 1,
        metricUnit: 'cv',
        weeklyHoursTarget: 2,
        status: GoalStatus.completed,
      );

      // Planned goal blocks in current week (2026-11-30 .. 2026-12-06):
      // Salud: 3 h, Carrera: 5 h -> total planned 8 h.
      await blockRepo.upsert(
        date: DateTime(2026, 11, 30),
        startAt: DateTime(2026, 11, 30, 7, 0).toUtc(),
        endAt: DateTime(2026, 11, 30, 10, 0).toUtc(),
        kind: TimeBlockKind.goal,
        goalId: gRun.id,
        title: 'Fondo largo',
      );
      await blockRepo.upsert(
        date: DateTime(2026, 12, 2),
        startAt: DateTime(2026, 12, 2, 9, 0).toUtc(),
        endAt: DateTime(2026, 12, 2, 14, 0).toUtc(),
        kind: TimeBlockKind.goal,
        goalId: gJob.id,
        title: 'Práctica',
      );
      // Protected block must NOT count toward planned goal hours.
      await blockRepo.upsert(
        date: DateTime(2026, 12, 2),
        startAt: DateTime(2026, 12, 2, 14, 0).toUtc(),
        endAt: DateTime(2026, 12, 2, 15, 0).toUtc(),
        kind: TimeBlockKind.protected,
        protectedKind: ProtectedBlockKind.rest,
        title: 'Almuerzo',
      );

      // Real entries in current week:
      // Salud: 2 h, Carrera: 4 h -> total real 6 h (6 / 8 = 75%).
      await entryRepo.create(
        startedAt: DateTime(2026, 11, 30, 7, 0).toUtc(),
        endedAt: DateTime(2026, 11, 30, 9, 0).toUtc(),
        goalId: gRun.id,
      );
      await entryRepo.create(
        startedAt: DateTime(2026, 12, 2, 9, 0).toUtc(),
        endedAt: DateTime(2026, 12, 2, 13, 0).toUtc(),
        goalId: gJob.id,
      );

      await pumpWeek(tester, db);

      // Week header (Monday 30 Nov to Sunday 6 Dec 2026, ISO week 49).
      expect(find.text('30 nov – 6 dic 2026'), findsOneWidget);
      expect(find.text('Semana 49'), findsOneWidget);

      // Weekly summary: planned vs real and active-only target (4 + 6 = 10 h).
      expect(find.text('75%'), findsOneWidget);
      expect(find.text('Real: 6 h'), findsOneWidget);
      expect(find.text('Plan: 8 h'), findsOneWidget);
      expect(find.text('Objetivo sem.: 10 h'), findsOneWidget);

      // POR ÁREA rows.
      expect(find.text('POR ÁREA'), findsOneWidget);
      expect(find.text('2 áreas'), findsOneWidget);
      expect(find.text('2 h / 4 h obj'), findsOneWidget);
      expect(find.text('Planificado: 3 h'), findsOneWidget);
      expect(find.text('4 h / 6 h obj'), findsOneWidget);
      expect(find.text('Planificado: 5 h'), findsOneWidget);

      // POR META grouped under each area (scroll into view in ListView).
      await tester.scrollUntilVisible(find.text('POR META'), 200);
      await tester.pumpAndSettle();

      expect(find.text('POR META'), findsOneWidget);
      expect(find.text('2 metas'), findsOneWidget);
      expect(find.text('SALUD'), findsOneWidget);
      expect(find.text('Correr 10 km'), findsOneWidget);
      expect(find.text('Meta sem: 4 h'), findsOneWidget);
      expect(find.text('Real: 2 h'), findsOneWidget);
      expect(find.text('Plan: 3 h'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('Conseguir trabajo'), 200);
      await tester.pumpAndSettle();

      expect(find.text('CARRERA'), findsOneWidget);
      expect(find.text('Conseguir trabajo'), findsOneWidget);
      expect(find.text('Meta sem: 6 h'), findsOneWidget);
      expect(find.text('Real: 4 h'), findsOneWidget);
      expect(find.text('Plan: 5 h'), findsOneWidget);
      expect(find.text('Armar CV'), findsNothing);

      // Excluded Stitch mock artifacts must NOT exist.
      expect(find.text('Planificar semana'), findsNothing);
      expect(find.text('Sin bloques ni registros esta semana'), findsNothing);
      expect(find.text('Día pico'), findsNothing);
    },
  );

  testWidgets(
    'week selector arrows shift Monday-to-Sunday weeks and Esta semana resets to current week (A1)',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final areaRepo = DriftAreaRepository(db);
      final goalRepo = DriftGoalRepository(db);
      final blockRepo = DriftTimeBlockRepository(db);
      final entryRepo = DriftTimeEntryRepository(db);

      final salud = await areaRepo.create(name: 'Salud', color: '#E07A5F');
      final gRun = await goalRepo.upsert(
        areaId: salud.id,
        title: 'Correr 10 km',
        metricCurrent: 0,
        metricTarget: 10,
        metricUnit: 'km',
        weeklyHoursTarget: 3,
      );

      // Previous week (2026-11-23 .. 2026-11-29): 1 h planned, 30 min real.
      await blockRepo.upsert(
        date: DateTime(2026, 11, 24),
        startAt: DateTime(2026, 11, 24, 8, 0).toUtc(),
        endAt: DateTime(2026, 11, 24, 9, 0).toUtc(),
        kind: TimeBlockKind.goal,
        goalId: gRun.id,
        title: 'Trote previo',
      );
      await entryRepo.create(
        startedAt: DateTime(2026, 11, 24, 8, 0).toUtc(),
        endedAt: DateTime(2026, 11, 24, 8, 30).toUtc(),
        goalId: gRun.id,
      );

      // Next week (2026-12-07 .. 2026-12-13): 2 h planned, 0 h real.
      await blockRepo.upsert(
        date: DateTime(2026, 12, 8),
        startAt: DateTime(2026, 12, 8, 8, 0).toUtc(),
        endAt: DateTime(2026, 12, 8, 10, 0).toUtc(),
        kind: TimeBlockKind.goal,
        goalId: gRun.id,
        title: 'Trote futuro',
      );

      await pumpWeek(tester, db);
      expect(find.text('30 nov – 6 dic 2026'), findsOneWidget);
      expect(find.text('Real: 0 h'), findsWidgets);

      // Go to previous week.
      await tester.tap(find.byTooltip('Semana anterior'));
      await tester.pumpAndSettle();

      expect(find.text('23 – 29 nov 2026'), findsOneWidget);
      expect(find.text('Semana 48'), findsOneWidget);
      expect(find.text('Real: 30 min'), findsWidgets);
      expect(find.text('Plan: 1 h'), findsWidgets);

      // Go forward twice to next week.
      await tester.tap(find.byTooltip('Semana siguiente'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Semana siguiente'));
      await tester.pumpAndSettle();

      expect(find.text('7 – 13 dic 2026'), findsOneWidget);
      expect(find.text('Semana 50'), findsOneWidget);
      expect(find.text('Plan: 2 h'), findsWidgets);

      // Tap Esta semana to jump back to current week.
      await tester.tap(find.text('Esta semana'));
      await tester.pumpAndSettle();

      expect(find.text('30 nov – 6 dic 2026'), findsOneWidget);
      expect(find.text('Semana 49'), findsOneWidget);
    },
  );

  testWidgets(
    'renders Semana cleanly on 360px wide viewport without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final areaRepo = DriftAreaRepository(db);
      final goalRepo = DriftGoalRepository(db);
      final area = await areaRepo.create(
        name: 'Relaciones personales',
        color: '#D98C9B',
      );
      await goalRepo.upsert(
        areaId: area.id,
        title: 'Llamar a mis padres todas las semanas sin falta',
        metricCurrent: 0,
        metricTarget: 4,
        metricUnit: 'llamadas',
        weeklyHoursTarget: 1.5,
      );

      await pumpWeek(tester, db);

      expect(tester.takeException(), isNull);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byTooltip('Revisar semana'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byTooltip('Cerrar sesión'),
        ),
        findsOneWidget,
      );
      expect(find.text('Relaciones personales'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Llamar a mis padres todas las semanas sin falta'),
        200,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.text('Llamar a mis padres todas las semanas sin falta'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'AppBar review IconButton sits before logout and navigates to /review/<monday>',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      String? pushedLocation;
      final router = GoRouter(
        initialLocation: '/week',
        routes: [
          GoRoute(path: '/week', builder: (_, _) => const WeekScreen()),
          GoRoute(
            path: '/review/:weekStart',
            builder: (_, state) {
              pushedLocation = state.uri.path;
              return Scaffold(body: Text('Review ${state.uri.path}'));
            },
          ),
        ],
      );
      addTearDown(router.dispose);

      await pumpWeek(tester, db, router: router);

      final reviewButton = find.descendant(
        of: find.byType(AppBar),
        matching: find.byKey(const ValueKey('start-review')),
      );
      final logoutButton = find.descendant(
        of: find.byType(AppBar),
        matching: find.byTooltip('Cerrar sesión'),
      );

      expect(reviewButton, findsOneWidget);
      expect(tester.widget<IconButton>(reviewButton).tooltip, 'Revisar semana');
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byTooltip('Revisar semana'),
        ),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(reviewButton).dx,
        lessThan(tester.getTopLeft(logoutButton).dx),
      );

      await tester.tap(reviewButton);
      await tester.pumpAndSettle();

      expect(pushedLocation, '/review/2026-11-30');
      expect(find.text('Review /review/2026-11-30'), findsOneWidget);

      router.pop();
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Semana anterior'));
      await tester.pumpAndSettle();

      await tester.tap(reviewButton);
      await tester.pumpAndSettle();

      expect(pushedLocation, '/review/2026-11-23');
      expect(find.text('Review /review/2026-11-23'), findsOneWidget);
    },
  );

  testWidgets('Revisar semana text does not exist in the screen body', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    await pumpWeek(tester, db);

    expect(
      find.descendant(
        of: find.byType(ListView),
        matching: find.text('Revisar semana'),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(ListView),
        matching: find.byKey(const ValueKey('start-review')),
      ),
      findsNothing,
    );
    expect(find.text('Revisar semana'), findsNothing);
  });
}
