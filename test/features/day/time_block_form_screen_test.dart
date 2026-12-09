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
import 'package:lifeforge/features/day/presentation/time_block_form_screen.dart';
import 'package:lifeforge/features/goals/data/drift_goal_action_repository.dart';
import 'package:lifeforge/features/goals/data/drift_goal_repository.dart';
import 'package:lifeforge/features/goals/domain/goal_action.dart';

import '../../fakes.dart';

void main() {
  Future<void> pumpForm(
    WidgetTester tester,
    AppDatabase db, {
    required DateTime initialDate,
    TimeBlock? block,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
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
          home: TimeBlockFormScreen(initialDate: initialDate, block: block),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pickTime24(
    WidgetTester tester,
    Finder trigger, {
    required int hour,
    required int minute,
  }) async {
    await tester.tap(trigger);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Switch to text input mode'));
    await tester.pumpAndSettle();
    final fields = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(fields.at(0), hour.toString().padLeft(2, '0'));
    await tester.enterText(fields.at(1), minute.toString().padLeft(2, '0'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'goal block fills title when choosing an action and persists with outbox (S1)',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final areaRepo = DriftAreaRepository(db);
      final goalRepo = DriftGoalRepository(db);
      final actionRepo = DriftGoalActionRepository(db);
      final blockRepo = DriftTimeBlockRepository(db);

      final carrera = await areaRepo.create(name: 'Carrera', color: '#D4A373');
      final goal = await goalRepo.upsert(
        areaId: carrera.id,
        title: 'Conseguir trabajo',
        metricCurrent: 0,
        metricTarget: 5,
        metricUnit: 'entrevistas',
        weeklyHoursTarget: 6,
      );
      final action = await actionRepo.upsert(
        goalId: goal.id,
        title: 'Practicar entrevista en inglés',
        kind: GoalActionKind.task,
      );
      await db.delete(db.syncOutbox).go();

      final date = DateTime(2026, 11, 30);
      await pumpForm(tester, db, initialDate: date);

      // Select goal.
      await tester.tap(find.byKey(const ValueKey('block-goal-dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Conseguir trabajo').last);
      await tester.pumpAndSettle();

      // Select action -> auto-fills title.
      await tester.tap(find.byKey(const ValueKey('block-action-dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Practicar entrevista en inglés').last);
      await tester.pumpAndSettle();

      final titleField = tester.widget<TextField>(
        find.byKey(const ValueKey('block-title-field')),
      );
      expect(titleField.controller?.text, 'Practicar entrevista en inglés');

      await tester.enterText(
        find.byKey(const ValueKey('block-note-field')),
        'Simulación de 45 min',
      );
      await tester.ensureVisible(find.text('Guardar bloque'));
      await tester.tap(find.text('Guardar bloque'));
      await tester.pumpAndSettle();

      final blocks = await blockRepo.watchByDate(date).first;
      expect(blocks, hasLength(1));
      expect(blocks.single.kind, TimeBlockKind.goal);
      expect(blocks.single.goalId, goal.id);
      expect(blocks.single.goalActionId, action.id);
      expect(blocks.single.protectedKind, isNull);
      expect(blocks.single.title, 'Practicar entrevista en inglés');
      expect(blocks.single.note, 'Simulación de 45 min');

      final outbox = await db.select(db.syncOutbox).get();
      expect(outbox.map((o) => (o.entity, o.entityId)), [
        ('time_block', blocks.single.id),
      ]);
    },
  );

  testWidgets(
    'protected block saves protectedKind without goal reference and supports overnight A4',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final blockRepo = DriftTimeBlockRepository(db);
      final date = DateTime(2026, 11, 30);

      await pumpForm(tester, db, initialDate: date);

      await tester.tap(find.text('Protegido'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Sueño'));
      await tester.pumpAndSettle();

      await pickTime24(
        tester,
        find.byKey(const ValueKey('block-start-time')),
        hour: 23,
        minute: 0,
      );
      await pickTime24(
        tester,
        find.byKey(const ValueKey('block-end-time')),
        hour: 7,
        minute: 0,
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('block-ends-next-day')),
      );
      await tester.tap(find.byKey(const ValueKey('block-ends-next-day')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const ValueKey('block-title-field')),
      );
      await tester.enterText(
        find.byKey(const ValueKey('block-title-field')),
        'Dormir',
      );
      await tester.ensureVisible(find.text('Guardar bloque'));
      await tester.tap(find.text('Guardar bloque'));
      await tester.pumpAndSettle();

      final blocks = await blockRepo.watchByDate(date).first;
      expect(blocks, hasLength(1));
      expect(blocks.single.kind, TimeBlockKind.protected);
      expect(blocks.single.protectedKind, ProtectedBlockKind.sleep);
      expect(blocks.single.goalId, isNull);
      expect(blocks.single.goalActionId, isNull);
      expect(blocks.single.date, DateTime.utc(2026, 11, 30));
      expect(blocks.single.startAt, DateTime(2026, 11, 30, 23, 0).toUtc());
      expect(blocks.single.endAt, DateTime(2026, 12, 1, 7, 0).toUtc());
    },
  );

  testWidgets(
    'shows repository overlap validation error without saving or enqueueing (A2)',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final blockRepo = DriftTimeBlockRepository(db);
      final date = DateTime(2026, 11, 30);

      await blockRepo.upsert(
        date: date,
        startAt: DateTime(2026, 11, 30, 9, 0).toUtc(),
        endAt: DateTime(2026, 11, 30, 10, 0).toUtc(),
        kind: TimeBlockKind.protected,
        protectedKind: ProtectedBlockKind.rest,
        title: 'Bloque existente',
      );
      await db.delete(db.syncOutbox).go();

      await pumpForm(tester, db, initialDate: date);

      await tester.tap(find.text('Protegido'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('block-title-field')),
        'Bloque solapado',
      );
      // Default 09:00–10:00 overlaps the existing 09:00–10:00 block.
      await tester.ensureVisible(find.text('Guardar bloque'));
      await tester.tap(find.text('Guardar bloque'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.text('Este horario se solapa con otro bloque de este día.'),
      );
      expect(
        find.text('Este horario se solapa con otro bloque de este día.'),
        findsOneWidget,
      );
      expect(await blockRepo.watchByDate(date).first, hasLength(1));
      expect(await db.select(db.syncOutbox).get(), isEmpty);
    },
  );

  testWidgets(
    'edit mode pre-fills overnight block and updates existing block in place',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final blockRepo = DriftTimeBlockRepository(db);
      final date = DateTime(2026, 11, 30);

      final existing = await blockRepo.upsert(
        date: date,
        startAt: DateTime(2026, 11, 30, 23, 0).toUtc(),
        endAt: DateTime(2026, 12, 1, 7, 0).toUtc(),
        kind: TimeBlockKind.protected,
        protectedKind: ProtectedBlockKind.sleep,
        title: 'Dormir',
        note: 'Sin pantallas',
      );
      await db.delete(db.syncOutbox).go();

      await pumpForm(tester, db, initialDate: date, block: existing);

      expect(find.text('Editar bloque'), findsOneWidget);
      final checkbox = tester.widget<CheckboxListTile>(
        find.byKey(const ValueKey('block-ends-next-day')),
      );
      expect(checkbox.value, isTrue);

      await tester.enterText(
        find.byKey(const ValueKey('block-title-field')),
        'Sueño profundo',
      );
      await tester.ensureVisible(find.text('Guardar cambios'));
      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();

      final blocks = await blockRepo.watchByDate(date).first;
      expect(blocks, hasLength(1));
      expect(blocks.single.id, existing.id);
      expect(blocks.single.title, 'Sueño profundo');
      expect(blocks.single.endAt, DateTime(2026, 12, 1, 7, 0).toUtc());
    },
  );
}
