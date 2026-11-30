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
import 'package:lifeforge/features/goals/data/drift_goal_action_repository.dart';
import 'package:lifeforge/features/goals/data/drift_goal_repository.dart';
import 'package:lifeforge/features/goals/domain/goal_action.dart';
import 'package:lifeforge/features/home/presentation/home_screen.dart';

import '../../fakes.dart';

void main() {
  final today = DateTime(2026, 11, 30);

  Future<void> pumpHoy(WidgetTester tester, AppDatabase db) async {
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
      expect(find.text('Carrera'), findsOneWidget);
      expect(find.text('Aplicar a ofertas'), findsOneWidget);
      expect(find.text('Enviar CV actualizado'), findsOneWidget);
      expect(find.text('1 h 30 min'), findsOneWidget);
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
}
