import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeforge/app/theme.dart';
import 'package:lifeforge/core/db/app_database.dart';
import 'package:lifeforge/core/db/database_provider.dart';
import 'package:lifeforge/core/sync/providers.dart';
import 'package:lifeforge/core/sync/sync_exceptions.dart';
import 'package:lifeforge/features/areas/data/drift_area_repository.dart';
import 'package:lifeforge/features/day/data/drift_time_block_repository.dart';
import 'package:lifeforge/features/day/domain/time_block.dart';
import 'package:lifeforge/features/day/presentation/day_timeline_item.dart';
import 'package:lifeforge/features/goals/data/drift_goal_action_repository.dart';
import 'package:lifeforge/features/goals/data/drift_goal_repository.dart';
import 'package:lifeforge/features/goals/domain/goal.dart';
import 'package:lifeforge/features/goals/domain/goal_action.dart';
import 'package:lifeforge/features/home/presentation/area_ring_card.dart';
import 'package:lifeforge/features/home/presentation/home_screen.dart';
import 'package:lifeforge/features/tracking/data/drift_running_timer_repository.dart';
import 'package:lifeforge/features/tracking/data/drift_time_entry_repository.dart';
import 'package:lifeforge/features/tracking/presentation/time_entry_card.dart';

import '../../fakes.dart';

void main() {
  final today = DateTime(2026, 11, 30);

  Future<void> pumpHoy(
    WidgetTester tester,
    AppDatabase db, {
    DateTime Function()? clock,
    FakeLocalNotificationClient? notifications,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          todayDateProvider.overrideWithValue(today),
          if (clock != null) nowUtcProvider.overrideWithValue(clock),
          if (notifications != null)
            localNotificationClientProvider.overrideWithValue(notifications),
          areasRemoteProvider.overrideWithValue(
            FakeAreasRemote()..putError = const SyncNetworkException(),
          ),
          goalsRemoteProvider.overrideWithValue(
            FakeGoalsRemote()..putError = const SyncNetworkException(),
          ),
          goalActionsRemoteProvider.overrideWithValue(
            FakeGoalActionsRemote()..putError = const SyncNetworkException(),
          ),
          timeBlocksRemoteProvider.overrideWithValue(
            FakeTimeBlocksRemote()..putError = const SyncNetworkException(),
          ),
          timeEntriesRemoteProvider.overrideWithValue(
            FakeTimeEntriesRemote()..putError = const SyncNetworkException(),
          ),
          habitsRemoteProvider.overrideWithValue(
            FakeHabitsRemote()..putError = const SyncNetworkException(),
          ),
          habitChecksRemoteProvider.overrideWithValue(
            FakeHabitChecksRemote()..putError = const SyncNetworkException(),
          ),
          connectivityStreamProvider.overrideWith(
            (ref) => const Stream.empty(),
          ),
        ],
        child: MaterialApp(theme: buildForgeTheme(), home: const HomeScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('renders Hoy header, empty timeline state, and block count', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    await pumpHoy(tester, db);

    expect(find.text('Hoy'), findsWidgets);
    expect(find.text('Lunes 30 de noviembre'), findsOneWidget);
    expect(find.text('LÍNEA DEL DÍA'), findsOneWidget);
    expect(find.text('0 bloques'), findsOneWidget);
    expect(find.text('Tu día se forja aquí.'), findsOneWidget);
  });

  testWidgets(
    'renders goal, protected, and midnight-crossing blocks in timeline order (S1, A4)',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final areaRepo = DriftAreaRepository(db);
      final goalRepo = DriftGoalRepository(db);
      final blockRepo = DriftTimeBlockRepository(db);

      final carrera = await areaRepo.create(name: 'Carrera', color: '#D4A373');
      final goal = await goalRepo.upsert(
        areaId: carrera.id,
        title: 'Conseguir trabajo',
        metricCurrent: 1,
        metricTarget: 5,
        metricUnit: 'entrevistas',
        weeklyHoursTarget: 6,
      );

      await blockRepo.upsert(
        date: today,
        startAt: DateTime(2026, 11, 30, 23, 0).toUtc(),
        endAt: DateTime(2026, 12, 1, 7, 0).toUtc(),
        kind: TimeBlockKind.protected,
        protectedKind: ProtectedBlockKind.sleep,
        title: 'Dormir',
      );
      await blockRepo.upsert(
        date: today,
        startAt: DateTime(2026, 11, 30, 9, 0).toUtc(),
        endAt: DateTime(2026, 11, 30, 10, 30).toUtc(),
        kind: TimeBlockKind.goal,
        goalId: goal.id,
        title: 'Aplicar a ofertas',
        note: 'Enviar CV actualizado',
      );
      await blockRepo.upsert(
        date: today,
        startAt: DateTime(2026, 11, 30, 11, 0).toUtc(),
        endAt: DateTime(2026, 11, 30, 11, 15).toUtc(),
        kind: TimeBlockKind.protected,
        protectedKind: ProtectedBlockKind.buffer,
        title: 'Margen',
      );

      await pumpHoy(tester, db);

      expect(find.text('3 bloques'), findsOneWidget);
      expect(find.text('09:00 – 10:30'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(DayTimelineItem),
          matching: find.text('Carrera'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(AreaRingCard),
          matching: find.text('Carrera'),
        ),
        findsOneWidget,
      );
      expect(find.text('Aplicar a ofertas'), findsOneWidget);
      expect(find.text('Enviar CV actualizado'), findsOneWidget);
      expect(find.text('1 h 30 min'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('11:00 – 11:15'), 200);
      expect(find.text('11:00 – 11:15'), findsOneWidget);
      expect(find.text('15 min'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('Dormir'), 200);
      expect(find.text('23:00 – 07:00 (+1 d)'), findsOneWidget);
      expect(find.text('Sueño'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Aplicar a ofertas')).dy,
        lessThan(tester.getTopLeft(find.text('Dormir')).dy),
      );
    },
  );

  testWidgets('creates, edits, and deletes a block with confirmation', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final areaRepo = DriftAreaRepository(db);
    final goalRepo = DriftGoalRepository(db);
    final actionRepo = DriftGoalActionRepository(db);
    final blockRepo = DriftTimeBlockRepository(db);

    final salud = await areaRepo.create(name: 'Salud', color: '#E07A5F');
    final goal = await goalRepo.upsert(
      areaId: salud.id,
      title: 'Correr 10 km',
      metricCurrent: 2,
      metricTarget: 10,
      metricUnit: 'km',
      weeklyHoursTarget: 4,
    );
    await actionRepo.upsert(
      goalId: goal.id,
      title: 'Trote suave',
      kind: GoalActionKind.task,
    );
    await db.delete(db.syncOutbox).go();

    await pumpHoy(tester, db);

    // Create via FAB.
    await tester.tap(find.byTooltip('Nuevo bloque'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('block-goal-dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Correr 10 km').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('block-action-dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trote suave').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Guardar bloque'));
    await tester.tap(find.text('Guardar bloque'));
    await tester.pumpAndSettle();

    expect(find.text('1 bloque'), findsOneWidget);
    expect(find.text('Trote suave'), findsOneWidget);

    // Edit by tapping the block card.
    await tester.tap(find.text('Trote suave'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('block-title-field')),
      'Trote en parque',
    );
    await tester.ensureVisible(find.text('Guardar cambios'));
    await tester.tap(find.text('Guardar cambios'));
    await tester.pumpAndSettle();

    expect(find.text('Trote en parque'), findsOneWidget);

    // Cancel delete keeps block.
    await tester.tap(find.byTooltip('Opciones de Trote en parque'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    expect(find.text('Trote en parque'), findsOneWidget);

    // Confirm delete removes block and enqueues outbox.
    await tester.tap(find.byTooltip('Opciones de Trote en parque'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
    await tester.pumpAndSettle();

    expect(find.text('Trote en parque'), findsNothing);
    expect(find.text('0 bloques'), findsOneWidget);
    expect(await blockRepo.watchByDate(today).first, isEmpty);
  });

  testWidgets(
    'Copiar día copies independent blocks from chosen day and reports conflicts (S2, A2)',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final blockRepo = DriftTimeBlockRepository(db);
      final yesterday = DateTime(2026, 11, 29);

      final source = await blockRepo.upsert(
        date: yesterday,
        startAt: DateTime(2026, 11, 29, 8, 0).toUtc(),
        endAt: DateTime(2026, 11, 29, 9, 0).toUtc(),
        kind: TimeBlockKind.protected,
        protectedKind: ProtectedBlockKind.rest,
        title: 'Desayuno tranquilo',
      );
      await db.delete(db.syncOutbox).go();

      await pumpHoy(tester, db);

      await tester.tap(find.text('Copiar día').first);
      await tester.pumpAndSettle();
      // DatePicker defaults to yesterday (29); tap OK.
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(find.text('Desayuno tranquilo'), findsOneWidget);
      expect(find.text('1 bloque'), findsOneWidget);
      final todayBlocks = await blockRepo.watchByDate(today).first;
      expect(todayBlocks, hasLength(1));
      expect(todayBlocks.single.id, isNot(source.id));

      // Now add an overlapping block on the day before yesterday (28) and try
      // copying it onto today (which already has 08:00-09:00).
      final day28 = DateTime(2026, 11, 28);
      await blockRepo.upsert(
        date: day28,
        startAt: DateTime(2026, 11, 28, 8, 30).toUtc(),
        endAt: DateTime(2026, 11, 28, 9, 30).toUtc(),
        kind: TimeBlockKind.protected,
        protectedKind: ProtectedBlockKind.buffer,
        title: 'Bloque conflictivo',
      );

      await tester.tap(find.text('Copiar día').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('28'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(find.text('No se pudo copiar el día'), findsOneWidget);
      expect(find.textContaining('Bloque conflictivo'), findsOneWidget);
      expect(find.textContaining('08:30 – 09:30'), findsOneWidget);
      await tester.tap(find.text('Entendido'));
      await tester.pumpAndSettle();

      expect(await blockRepo.watchByDate(today).first, hasLength(1));
    },
  );

  testWidgets('Áreas button in AppBar opens AreasScreen', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final areaRepo = DriftAreaRepository(db);
    await areaRepo.create(name: 'Salud', color: '#E07A5F');

    await pumpHoy(tester, db);

    await tester.tap(find.byTooltip('Áreas'));
    await tester.pumpAndSettle();

    expect(find.text('Áreas'), findsOneWidget);
    expect(find.text('Salud'), findsOneWidget);
  });

  testWidgets(
    'navigates between days and shows SnackBar when source day is empty',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final blockRepo = DriftTimeBlockRepository(db);
      await blockRepo.upsert(
        date: DateTime(2026, 11, 29),
        startAt: DateTime(2026, 11, 29, 10, 0).toUtc(),
        endAt: DateTime(2026, 11, 29, 11, 0).toUtc(),
        kind: TimeBlockKind.protected,
        protectedKind: ProtectedBlockKind.rest,
        title: 'Paseo dominical',
      );

      await pumpHoy(tester, db);

      await tester.tap(find.byTooltip('Día anterior'));
      await tester.pumpAndSettle();

      expect(find.text('Domingo 29 de noviembre'), findsOneWidget);
      expect(find.text('Paseo dominical'), findsOneWidget);
      expect(find.text('Volver a hoy'), findsOneWidget);

      await tester.tap(find.text('Volver a hoy'));
      await tester.pumpAndSettle();

      expect(find.text('Lunes 30 de noviembre'), findsOneWidget);
      expect(find.text('Paseo dominical'), findsNothing);

      // Copying from an empty day (2026-11-28) shows SnackBar.
      await tester.tap(find.text('Copiar día').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('28'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(
        find.text('El día elegido no tiene bloques para copiar.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Empezar starts local timer with no outbox, Terminar creates entry and updates Forjaste hoy (S3)',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      var clock = DateTime(2026, 11, 30, 9, 0).toUtc();

      final areaRepo = DriftAreaRepository(db);
      final goalRepo = DriftGoalRepository(db);
      final blockRepo = DriftTimeBlockRepository(db);
      final timerRepo = DriftRunningTimerRepository(db, clock: () => clock);
      final entryRepo = DriftTimeEntryRepository(db);

      final carrera = await areaRepo.create(name: 'Carrera', color: '#D4A373');
      final goal = await goalRepo.upsert(
        areaId: carrera.id,
        title: 'Conseguir trabajo',
        metricCurrent: 0,
        metricTarget: 5,
        metricUnit: 'entrevistas',
        weeklyHoursTarget: 6,
      );
      final block = await blockRepo.upsert(
        date: today,
        startAt: DateTime(2026, 11, 30, 9, 0).toUtc(),
        endAt: DateTime(2026, 11, 30, 10, 0).toUtc(),
        kind: TimeBlockKind.goal,
        goalId: goal.id,
        title: 'Aplicar a ofertas',
      );
      await db.delete(db.syncOutbox).go();

      await pumpHoy(tester, db, clock: () => clock);

      expect(find.text('Forjaste 0 h 0 min hoy'), findsOneWidget);
      expect(find.text('Empezar'), findsOneWidget);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -160));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Empezar'));
      await tester.pumpAndSettle();

      expect(find.text('EN CURSO'), findsOneWidget);
      expect(find.text('Terminar'), findsOneWidget);
      expect(await timerRepo.getActive(), isNotNull);
      expect(await db.select(db.syncOutbox).get(), isEmpty);
      expect(await entryRepo.watchAll().first, isEmpty);

      // Advance 45 minutes and tap Terminar.
      clock = clock.add(const Duration(minutes: 45));
      await tester.tap(find.text('Terminar'));
      await tester.pumpAndSettle();

      expect(await timerRepo.getActive(), isNull);
      expect(find.text('EN CURSO'), findsNothing);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 160));
      await tester.pumpAndSettle();
      expect(find.text('Forjaste 0 h 45 min hoy'), findsOneWidget);

      final entries = await entryRepo.watchAll().first;
      expect(entries, hasLength(1));
      expect(entries.single.goalId, goal.id);
      expect(entries.single.blockId, block.id);
      expect(
        entries.single.endedAt.difference(entries.single.startedAt),
        const Duration(minutes: 45),
      );
      final outbox = await db.select(db.syncOutbox).get();
      expect(outbox.map((o) => (o.entity, o.entityId)), [
        ('time_entry', entries.single.id),
      ]);
    },
  );

  testWidgets(
    'restores pre-existing Drift running timer after restart without block and finishes it (S3)',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final started = DateTime(2026, 11, 30, 10, 0).toUtc();
      var clock = started.add(const Duration(minutes: 30));

      final timerRepo = DriftRunningTimerRepository(db, clock: () => started);
      final entryRepo = DriftTimeEntryRepository(db);
      await timerRepo.start();

      await pumpHoy(tester, db, clock: () => clock);

      expect(find.text('EN CURSO'), findsOneWidget);
      expect(find.text('Tiempo libre'), findsOneWidget);
      expect(find.text('Terminar'), findsOneWidget);

      await tester.tap(find.text('Terminar'));
      await tester.pumpAndSettle();

      expect(find.text('Forjaste 0 h 30 min hoy'), findsOneWidget);
      final entries = await entryRepo.watchAll().first;
      expect(entries, hasLength(1));
      expect(entries.single.blockId, isNull);
      expect(entries.single.goalId, isNull);
    },
  );

  testWidgets(
    'offers end-time adjustment when exceeding planned block or >= 3h unblocked (S4)',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      var clock = DateTime(2026, 11, 30, 9, 0).toUtc();

      final areaRepo = DriftAreaRepository(db);
      final goalRepo = DriftGoalRepository(db);
      final blockRepo = DriftTimeBlockRepository(db);
      final timerRepo = DriftRunningTimerRepository(db, clock: () => clock);
      final entryRepo = DriftTimeEntryRepository(db);

      final salud = await areaRepo.create(name: 'Salud', color: '#E07A5F');
      final goal = await goalRepo.upsert(
        areaId: salud.id,
        title: 'Entrenar',
        metricCurrent: 0,
        metricTarget: 5,
        metricUnit: 'sesiones',
        weeklyHoursTarget: 5,
      );
      final block = await blockRepo.upsert(
        date: today,
        startAt: DateTime(2026, 11, 30, 9, 0).toUtc(),
        endAt: DateTime(2026, 11, 30, 10, 0).toUtc(),
        kind: TimeBlockKind.goal,
        goalId: goal.id,
        title: 'Gimnasio',
      );
      await timerRepo.start(goalId: goal.id, blockId: block.id);

      // Elapsed = 1h 30m > 1h planned block.
      clock = DateTime(2026, 11, 30, 10, 30).toUtc();
      await pumpHoy(tester, db, clock: () => clock);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -160));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Terminar'));
      await tester.pumpAndSettle();

      expect(find.text('Ajustar hora de fin'), findsOneWidget);

      // Cancelling keeps timer running and creates no entry.
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(await timerRepo.getActive(), isNotNull);
      expect(await entryRepo.watchAll().first, isEmpty);

      // Re-tap Terminar, choose planned block end (10:00), and save.
      await tester.tap(find.text('Terminar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fin del bloque (10:00)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar entrada'));
      await tester.pumpAndSettle();

      expect(await timerRepo.getActive(), isNull);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 160));
      await tester.pumpAndSettle();
      expect(find.text('Forjaste 1 h 0 min hoy'), findsOneWidget);
      final blockEntry = (await entryRepo.watchAll().first).single;
      expect(blockEntry.endedAt, block.endAt);

      // Now test >= 3h unblocked timer via Registrar tiempo FAB.
      clock = DateTime(2026, 11, 30, 11, 0).toUtc();
      await tester.tap(find.text('Registrar tiempo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Iniciar cronómetro'));
      await tester.pumpAndSettle();

      clock = DateTime(2026, 11, 30, 14, 15).toUtc(); // 3h 15m
      await tester.tap(find.text('Terminar'));
      await tester.pumpAndSettle();

      expect(find.text('Ajustar hora de fin'), findsOneWidget);
      await tester.tap(find.text('Guardar entrada'));
      await tester.pumpAndSettle();

      expect(find.text('Forjaste 4 h 15 min hoy'), findsOneWidget);
    },
  );

  testWidgets(
    'Registrar tiempo logs manual entry without block and deletes entry logically without edit (S3, S4)',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final entryRepo = DriftTimeEntryRepository(db);

      await pumpHoy(tester, db);

      await tester.tap(find.text('Registrar tiempo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Entrada manual'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Guardar registro'));
      await tester.tap(find.text('Guardar registro'));
      await tester.pumpAndSettle();

      expect(find.text('Forjaste 1 h 0 min hoy'), findsOneWidget);
      expect(find.byType(TimeEntryCard), findsOneWidget);

      // No edit button on TimeEntryCard (S4 immutability).
      expect(
        find.descendant(
          of: find.byType(TimeEntryCard),
          matching: find.byIcon(Icons.edit_outlined),
        ),
        findsNothing,
      );

      await db.delete(db.syncOutbox).go();
      await tester.scrollUntilVisible(find.byTooltip('Eliminar registro'), 200);
      await tester.tap(find.byTooltip('Eliminar registro'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
      await tester.pumpAndSettle();

      expect(find.text('Forjaste 0 h 0 min hoy'), findsOneWidget);
      expect(await entryRepo.watchAll().first, isEmpty);
      final rows = await db.select(db.timeEntries).get();
      expect(rows.single.deletedAt, isNotNull);
      final outbox = await db.select(db.syncOutbox).get();
      expect(outbox.map((o) => (o.entity, o.entityId)), [
        ('time_entry', rows.single.id),
      ]);
    },
  );

  testWidgets(
    'creating, editing, copying, and deleting blocks on Hoy reschedules notifications via provider (S5)',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final clock = DateTime(2026, 11, 30, 7, 0).toUtc();
      final notifClient = FakeLocalNotificationClient();

      final areaRepo = DriftAreaRepository(db);
      final goalRepo = DriftGoalRepository(db);
      final blockRepo = DriftTimeBlockRepository(db);

      final salud = await areaRepo.create(name: 'Salud', color: '#E07A5F');
      await goalRepo.upsert(
        areaId: salud.id,
        title: 'Correr',
        metricCurrent: 0,
        metricTarget: 5,
        metricUnit: 'km',
        weeklyHoursTarget: 3,
      );
      await blockRepo.upsert(
        date: DateTime(2026, 11, 29),
        startAt: DateTime(2026, 11, 29, 12, 0).toUtc(),
        endAt: DateTime(2026, 11, 29, 13, 0).toUtc(),
        kind: TimeBlockKind.protected,
        protectedKind: ProtectedBlockKind.rest,
        title: 'Almuerzo ayer',
      );

      await pumpHoy(tester, db, clock: () => clock, notifications: notifClient);

      // Create block (default 09:00–10:00 > 07:00 clock).
      await tester.tap(find.byTooltip('Nuevo bloque'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('block-goal-dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Correr').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('block-title-field')),
        'Trote matutino',
      );
      await tester.ensureVisible(find.text('Guardar bloque'));
      await tester.tap(find.text('Guardar bloque'));
      await tester.pumpAndSettle();

      expect(notifClient.scheduled.values.map((n) => n.title), [
        'Trote matutino',
      ]);
      expect(
        notifClient.scheduled.values.single.scheduledAt,
        DateTime(2026, 11, 30, 9, 0).toUtc(),
      );

      // Edit block title.
      await tester.tap(find.text('Trote matutino'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('block-title-field')),
        'Trote largo',
      );
      await tester.ensureVisible(find.text('Guardar cambios'));
      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();

      expect(notifClient.scheduled.values.map((n) => n.title), ['Trote largo']);

      // Copy yesterday's block onto today (12:00–13:00).
      await tester.tap(find.text('Copiar día').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(notifClient.scheduled.values.map((n) => n.title).toSet(), {
        'Trote largo',
        'Almuerzo ayer',
      });

      // Delete Trote largo -> only Almuerzo ayer remains scheduled.
      await tester.tap(find.byTooltip('Opciones de Trote largo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
      await tester.pumpAndSettle();

      expect(notifClient.scheduled.values.map((n) => n.title), [
        'Almuerzo ayer',
      ]);
    },
  );

  testWidgets(
    'renders area rings on Hoy with active-only weekly targets, current week real hours, and Forjaste hoy regression (S6, A1, A3, A4)',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final areaRepo = DriftAreaRepository(db);
      final goalRepo = DriftGoalRepository(db);
      final blockRepo = DriftTimeBlockRepository(db);
      final entryRepo = DriftTimeEntryRepository(db);

      final carrera = await areaRepo.create(name: 'Carrera', color: '#D4A373');
      final salud = await areaRepo.create(name: 'Salud', color: '#E07A5F');
      // Ensure Salud is position 0 and Carrera is position 1.
      await (db.update(db.areas)..where((a) => a.id.equals(salud.id))).write(
        const AreasCompanion(position: Value(0)),
      );
      await (db.update(db.areas)..where((a) => a.id.equals(carrera.id))).write(
        const AreasCompanion(position: Value(1)),
      );

      final gRun = await goalRepo.upsert(
        areaId: salud.id,
        title: 'Correr',
        metricCurrent: 0,
        metricTarget: 10,
        metricUnit: 'km',
        weeklyHoursTarget: 3,
      );
      await goalRepo.upsert(
        areaId: salud.id,
        title: 'Dormir bien',
        metricCurrent: 0,
        metricTarget: 7,
        metricUnit: 'noches',
        weeklyHoursTarget: 1.5,
      );
      await goalRepo.upsert(
        areaId: salud.id,
        title: 'Meta cumplida',
        metricCurrent: 10,
        metricTarget: 10,
        metricUnit: 'km',
        weeklyHoursTarget: 10,
        status: GoalStatus.completed,
      );
      final gJob = await goalRepo.upsert(
        areaId: carrera.id,
        title: 'Conseguir trabajo',
        metricCurrent: 1,
        metricTarget: 5,
        metricUnit: 'entrevistas',
        weeklyHoursTarget: 6,
      );

      // Planned goal block and protected block on today.
      await blockRepo.upsert(
        date: today,
        startAt: DateTime(2026, 11, 30, 9, 0).toUtc(),
        endAt: DateTime(2026, 11, 30, 11, 0).toUtc(),
        kind: TimeBlockKind.goal,
        goalId: gRun.id,
        title: 'Fondo',
      );
      await blockRepo.upsert(
        date: today,
        startAt: DateTime(2026, 11, 30, 12, 0).toUtc(),
        endAt: DateTime(2026, 11, 30, 13, 0).toUtc(),
        kind: TimeBlockKind.protected,
        protectedKind: ProtectedBlockKind.rest,
        title: 'Almuerzo',
      );

      // Entries:
      // 1) Previous week (Sunday Nov 29) -> must NOT count in current week or today.
      await entryRepo.create(
        startedAt: DateTime(2026, 11, 29, 10, 0).toUtc(),
        endedAt: DateTime(2026, 11, 29, 12, 0).toUtc(),
        goalId: gRun.id,
      );
      // 2) Wednesday Dec 2 (same week) -> counts in Salud weekly ring, NOT Forjaste hoy.
      await entryRepo.create(
        startedAt: DateTime(2026, 12, 2, 7, 0).toUtc(),
        endedAt: DateTime(2026, 12, 2, 8, 30).toUtc(),
        goalId: gRun.id,
      );
      // 3) Today Nov 30 (45 min) -> counts in BOTH Carrera weekly ring AND Forjaste hoy.
      await entryRepo.create(
        startedAt: DateTime(2026, 11, 30, 14, 0).toUtc(),
        endedAt: DateTime(2026, 11, 30, 14, 45).toUtc(),
        goalId: gJob.id,
      );
      // 4) Sunday Dec 6 23:00 -> Monday Dec 7 00:30 (crosses midnight at week end, A4) -> counts in Carrera this week.
      await entryRepo.create(
        startedAt: DateTime(2026, 12, 6, 23, 0).toUtc(),
        endedAt: DateTime(2026, 12, 7, 0, 30).toUtc(),
        goalId: gJob.id,
      );

      await pumpHoy(tester, db);

      expect(find.text('ÁREAS DE VIDA'), findsOneWidget);
      // Regression: today forged pill counts only Nov 30 (45 min).
      expect(find.text('Forjaste 0 h 45 min hoy'), findsOneWidget);

      final rings = find.byType(AreaRingCard);
      expect(rings, findsNWidgets(2));

      final saludRing = find.byKey(ValueKey('area-ring-${salud.id}'));
      final carreraRing = find.byKey(ValueKey('area-ring-${carrera.id}'));
      expect(
        find.descendant(of: saludRing, matching: find.text('Salud')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: saludRing, matching: find.text('33%')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: saludRing,
          matching: find.text('1 h 30 min / 4 h 30 min'),
        ),
        findsOneWidget,
      );

      expect(
        find.descendant(of: carreraRing, matching: find.text('Carrera')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: carreraRing, matching: find.text('38%')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: carreraRing,
          matching: find.text('2 h 15 min / 6 h'),
        ),
        findsOneWidget,
      );

      // Salud (pos 0) renders before Carrera (pos 1).
      expect(
        tester.getTopLeft(saludRing).dx,
        lessThan(tester.getTopLeft(carreraRing).dx),
      );

      // All ring labels are at least 12px.
      final ringTexts = tester.widgetList<Text>(
        find.descendant(of: rings, matching: find.byType(Text)),
      );
      for (final text in ringTexts) {
        expect(text.style?.fontSize ?? 14, greaterThanOrEqualTo(12));
      }
    },
  );

  testWidgets(
    'renders 5 area rings in a grid on 360px screen without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final areaRepo = DriftAreaRepository(db);
      await areaRepo.create(name: 'Salud', color: '#E07A5F');
      await areaRepo.create(name: 'Carrera', color: '#D4A373');
      await areaRepo.create(name: 'Finanzas', color: '#81B29A');
      await areaRepo.create(name: 'Relaciones', color: '#D98C9B');
      await areaRepo.create(name: 'Ocio', color: '#A88BD9');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            todayDateProvider.overrideWithValue(today),
            areasRemoteProvider.overrideWithValue(
              FakeAreasRemote()..putError = const SyncNetworkException(),
            ),
            goalsRemoteProvider.overrideWithValue(
              FakeGoalsRemote()..putError = const SyncNetworkException(),
            ),
            goalActionsRemoteProvider.overrideWithValue(
              FakeGoalActionsRemote()..putError = const SyncNetworkException(),
            ),
            timeBlocksRemoteProvider.overrideWithValue(
              FakeTimeBlocksRemote()..putError = const SyncNetworkException(),
            ),
            timeEntriesRemoteProvider.overrideWithValue(
              FakeTimeEntriesRemote()..putError = const SyncNetworkException(),
            ),
            habitsRemoteProvider.overrideWithValue(
              FakeHabitsRemote()..putError = const SyncNetworkException(),
            ),
            habitChecksRemoteProvider.overrideWithValue(
              FakeHabitChecksRemote()..putError = const SyncNetworkException(),
            ),
            connectivityStreamProvider.overrideWith(
              (ref) => const Stream.empty(),
            ),
          ],
          child: MaterialApp(
            theme: buildForgeTheme(),
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) {
                  final summary = ref.watch(currentWeekSummaryProvider);
                  return SingleChildScrollView(
                    child: AreaRingsSection(areas: summary.areas),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AreaRingCard), findsNWidgets(5));
      expect(tester.takeException(), isNull);
    },
  );
}
