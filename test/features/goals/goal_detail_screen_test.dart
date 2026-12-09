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
import 'package:lifeforge/features/goals/data/drift_goal_action_repository.dart';
import 'package:lifeforge/features/goals/data/drift_goal_repository.dart';
import 'package:lifeforge/features/goals/domain/goal.dart';
import 'package:lifeforge/features/goals/domain/goal_action.dart';
import 'package:lifeforge/features/goals/presentation/goal_detail_screen.dart';
import 'package:lifeforge/features/habits/data/drift_habit_check_repository.dart';
import 'package:lifeforge/features/habits/data/drift_habit_repository.dart';

import '../../fakes.dart';

void main() {
  Future<void> pumpDetail(
    WidgetTester tester,
    AppDatabase db,
    String goalId, {
    DateTime? today,
    FakeLocalNotificationClient? notifications,
  }) async {
    final areasRemote = FakeAreasRemote()
      ..putError = const SyncNetworkException();
    final goalsRemote = FakeGoalsRemote()
      ..putError = const SyncNetworkException();
    final actionsRemote = FakeGoalActionsRemote()
      ..putError = const SyncNetworkException();
    final habitsRemote = FakeHabitsRemote()
      ..putError = const SyncNetworkException();
    final habitChecksRemote = FakeHabitChecksRemote()
      ..putError = const SyncNetworkException();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          if (today != null) todayDateProvider.overrideWithValue(today),
          if (notifications != null)
            localNotificationClientProvider.overrideWithValue(notifications),
          areasRemoteProvider.overrideWithValue(areasRemote),
          goalsRemoteProvider.overrideWithValue(goalsRemote),
          goalActionsRemoteProvider.overrideWithValue(actionsRemote),
          habitsRemoteProvider.overrideWithValue(habitsRemote),
          habitChecksRemoteProvider.overrideWithValue(habitChecksRemote),
          connectivityStreamProvider.overrideWith(
            (ref) => const Stream.empty(),
          ),
        ],
        child: MaterialApp(
          theme: buildForgeTheme(),
          home: GoalDetailScreen(goalId: goalId),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'shows header, metric, weekly hours, target date, and hides out-of-scope S7 sections',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final areaRepo = DriftAreaRepository(db);
      final goalRepo = DriftGoalRepository(db);

      final carrera = await areaRepo.create(name: 'Carrera', color: '#D4A373');
      final goal = await goalRepo.upsert(
        areaId: carrera.id,
        title: 'Conseguir trabajo',
        why: 'Crecer profesionalmente',
        targetDate: DateTime.utc(2027, 3, 1),
        metricCurrent: 3,
        metricTarget: 10,
        metricUnit: 'entrevistas',
        weeklyHoursTarget: 6,
      );

      await pumpDetail(tester, db, goal.id);

      expect(find.text('Conseguir trabajo'), findsOneWidget);
      expect(find.text('Carrera'), findsOneWidget);
      expect(find.text('Activa'), findsOneWidget);
      expect(find.text('3 de 10 entrevistas'), findsOneWidget);
      expect(find.text('30%'), findsOneWidget);
      expect(find.text('6 h por semana'), findsOneWidget);
      expect(find.text('Objetivo: 1 mar 2027'), findsOneWidget);
      expect(find.text('Por qué importa'), findsOneWidget);
      expect(find.text('Crecer profesionalmente'), findsOneWidget);

      // Habits section is now shown in Phase 3; Phase 4/2 out-of-scope sections stay hidden.
      expect(find.text('Hábitos'), findsOneWidget);
      expect(
        find.text('Aún no tienes hábitos para esta meta.'),
        findsOneWidget,
      );
      expect(find.text('Tiempo esta semana'), findsNothing);
      expect(find.text('Últimas 6 semanas'), findsNothing);
      expect(find.text('Planificar bloque'), findsNothing);
      expect(find.textContaining('Hoy 14:00'), findsNothing);
    },
  );

  testWidgets('hides Por qué importa when empty or null', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final areaRepo = DriftAreaRepository(db);
    final goalRepo = DriftGoalRepository(db);

    final salud = await areaRepo.create(name: 'Salud', color: '#E07A5F');
    final goal = await goalRepo.upsert(
      areaId: salud.id,
      title: 'Correr 10 km',
      why: '   ',
      metricCurrent: 2,
      metricTarget: 10,
      metricUnit: 'km',
      weeklyHoursTarget: 3,
    );

    await pumpDetail(tester, db, goal.id);

    expect(find.text('Por qué importa'), findsNothing);
  });

  testWidgets(
    'Registrar avance prefils current value, rejects negative or empty, and updates metric and percentage',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final areaRepo = DriftAreaRepository(db);
      final goalRepo = DriftGoalRepository(db);

      final carrera = await areaRepo.create(name: 'Carrera', color: '#D4A373');
      final goal = await goalRepo.upsert(
        areaId: carrera.id,
        title: 'Conseguir trabajo',
        metricCurrent: 3,
        metricTarget: 10,
        metricUnit: 'entrevistas',
        weeklyHoursTarget: 6,
      );

      await pumpDetail(tester, db, goal.id);

      await tester.tap(find.text('Registrar avance'));
      await tester.pumpAndSettle();

      // Prefilled with current value.
      final field = tester.widget<TextFormField>(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextFormField),
        ),
      );
      expect(field.controller?.text, '3');

      // Empty value rejected.
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextFormField),
        ),
        '',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Ingresa un valor.'), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);

      // Negative value rejected.
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextFormField),
        ),
        '-2',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Ingresa 0 o mayor.'), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);

      // Valid value updates metric and percentage.
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextFormField),
        ),
        '7',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('7 de 10 entrevistas'), findsOneWidget);
      expect(find.text('70%'), findsOneWidget);
    },
  );

  testWidgets(
    'action plan supports adding task and milestone, toggling done, reordering, and deleting',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final areaRepo = DriftAreaRepository(db);
      final goalRepo = DriftGoalRepository(db);
      final actionRepo = DriftGoalActionRepository(db);

      final carrera = await areaRepo.create(name: 'Carrera', color: '#D4A373');
      final goal = await goalRepo.upsert(
        areaId: carrera.id,
        title: 'Conseguir trabajo',
        metricCurrent: 3,
        metricTarget: 10,
        metricUnit: 'entrevistas',
        weeklyHoursTarget: 6,
      );

      await pumpDetail(tester, db, goal.id);

      // Add a task.
      await tester.ensureVisible(find.text('Agregar acción'));
      await tester.tap(find.text('Agregar acción'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextFormField),
        ),
        'Actualizar CV y portafolio',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Agregar'));
      await tester.pumpAndSettle();

      expect(find.text('Actualizar CV y portafolio'), findsOneWidget);
      expect(find.text('Hito'), findsNothing);

      // Add a milestone.
      await tester.ensureVisible(find.text('Agregar acción'));
      await tester.tap(find.text('Agregar acción'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextFormField),
        ),
        'Primera entrevista técnica',
      );
      await tester.tap(find.text('Hito'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Agregar'));
      await tester.pumpAndSettle();

      expect(find.text('Primera entrevista técnica'), findsOneWidget);
      expect(find.text('Hito'), findsOneWidget);

      // Title allows up to 2 lines (never truncated to 1 line).
      final actionTitle = tester.widget<Text>(
        find.text('Actualizar CV y portafolio'),
      );
      expect(actionTitle.maxLines, 2);

      // Toggle done and back to undone on first action.
      await tester.tap(find.byType(Checkbox).first);
      await tester.pumpAndSettle();

      var actions = await actionRepo.watchByGoal(goal.id).first;
      expect(actions[0].done, isTrue);
      expect(actions[1].done, isFalse);

      await tester.tap(find.byType(Checkbox).first);
      await tester.pumpAndSettle();

      actions = await actionRepo.watchByGoal(goal.id).first;
      expect(actions[0].done, isFalse);

      // Reorder: drag first handle down below second item.
      final firstHandle = find.byIcon(Icons.drag_handle).first;
      await tester.ensureVisible(firstHandle);
      await tester.timedDrag(
        firstHandle,
        const Offset(0, 100),
        const Duration(milliseconds: 400),
      );
      await tester.pumpAndSettle();

      actions = await actionRepo.watchByGoal(goal.id).first;
      expect(actions.map((a) => a.title), [
        'Primera entrevista técnica',
        'Actualizar CV y portafolio',
      ]);

      // Delete first action with confirmation (cancel first, then confirm).
      await tester.tap(find.byTooltip('Eliminar acción').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.text('Primera entrevista técnica'), findsOneWidget);

      await tester.tap(find.byTooltip('Eliminar acción').first);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
      await tester.pumpAndSettle();
      expect(find.text('Primera entrevista técnica'), findsNothing);
      expect(find.text('Actualizar CV y portafolio'), findsOneWidget);
    },
  );

  testWidgets(
    'edits goal through reused form and toggles Marcar cumplida / Reactivar',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final areaRepo = DriftAreaRepository(db);
      final goalRepo = DriftGoalRepository(db);

      final carrera = await areaRepo.create(name: 'Carrera', color: '#D4A373');
      final goal = await goalRepo.upsert(
        areaId: carrera.id,
        title: 'Conseguir trabajo',
        why: 'Crecer',
        metricCurrent: 3,
        metricTarget: 10,
        metricUnit: 'entrevistas',
        weeklyHoursTarget: 6,
      );

      await pumpDetail(tester, db, goal.id);

      // Edit goal through reused form.
      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();

      expect(find.text('Editar meta'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Título'),
        'Conseguir trabajo remoto',
      );
      final saveButton = find.widgetWithText(FilledButton, 'Guardar cambios');
      await tester.ensureVisible(saveButton);
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(find.text('Conseguir trabajo remoto'), findsOneWidget);

      // Marcar cumplida.
      await tester.tap(find.byTooltip('Opciones de meta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Marcar cumplida'));
      await tester.pumpAndSettle();

      expect(find.text('Meta cumplida'), findsOneWidget);
      var savedGoal = (await goalRepo.watchAll().first).single;
      expect(savedGoal.status, GoalStatus.completed);

      // Reactivar.
      await tester.tap(find.byTooltip('Opciones de meta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reactivar'));
      await tester.pumpAndSettle();

      expect(find.text('Activa'), findsOneWidget);
      savedGoal = (await goalRepo.watchAll().first).single;
      expect(savedGoal.status, GoalStatus.active);
    },
  );

  testWidgets(
    'goal without metric hides progress bar and Registrar avance when it has no actions',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final areaRepo = DriftAreaRepository(db);
      final goalRepo = DriftGoalRepository(db);

      final carrera = await areaRepo.create(name: 'Carrera', color: '#D4A373');
      final goal = await goalRepo.upsert(
        areaId: carrera.id,
        title: 'Conseguir un segundo trabajo',
        weeklyHoursTarget: 6,
      );

      await pumpDetail(tester, db, goal.id);

      expect(find.text('Conseguir un segundo trabajo'), findsOneWidget);
      expect(find.text('6 h por semana'), findsOneWidget);
      expect(find.text('Aún no hay acciones en este plan.'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.text('Registrar avance'), findsNothing);
    },
  );

  testWidgets(
    'goal without metric shows actions done over total actions and updates reactively without Registrar avance',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final areaRepo = DriftAreaRepository(db);
      final goalRepo = DriftGoalRepository(db);
      final actionRepo = DriftGoalActionRepository(db);

      final carrera = await areaRepo.create(name: 'Carrera', color: '#D4A373');
      final goal = await goalRepo.upsert(
        areaId: carrera.id,
        title: 'Conseguir un segundo trabajo',
        weeklyHoursTarget: 6,
      );
      await actionRepo.upsert(
        goalId: goal.id,
        title: 'Actualizar CV',
        kind: GoalActionKind.task,
      );
      await actionRepo.upsert(
        goalId: goal.id,
        title: 'Postular a 5 vacantes',
        kind: GoalActionKind.milestone,
      );

      await pumpDetail(tester, db, goal.id);

      expect(find.text('0 de 2 acciones'), findsOneWidget);
      expect(find.text('0%'), findsOneWidget);
      expect(find.text('Registrar avance'), findsNothing);
      var bar = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(bar.value, 0.0);

      await tester.tap(find.byType(Checkbox).first);
      await tester.pumpAndSettle();

      expect(find.text('1 de 2 acciones'), findsOneWidget);
      expect(find.text('50%'), findsOneWidget);
      bar = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(bar.value, 0.5);

      await tester.tap(find.byType(Checkbox).last);
      await tester.pumpAndSettle();

      expect(find.text('2 de 2 acciones'), findsOneWidget);
      expect(find.text('100%'), findsOneWidget);
      bar = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(bar.value, 1.0);

      // Toggling status keeps null metric fields intact.
      await tester.tap(find.byTooltip('Opciones de meta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Marcar cumplida'));
      await tester.pumpAndSettle();

      final saved = (await goalRepo.watchAll().first).single;
      expect(saved.status, GoalStatus.completed);
      expect(saved.metricCurrent, isNull);
      expect(saved.metricTarget, isNull);
      expect(saved.metricUnit, isNull);
    },
  );

  testWidgets(
    'creates and edits habits from GoalDetailScreen, shows streak and weekly check-ins, and toggles today check-in (T6, S2, S4)',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      // Wednesday 2026-12-09.
      final today = DateTime(2026, 12, 9);
      final notifClient = FakeLocalNotificationClient();
      final areaRepo = DriftAreaRepository(db);
      final goalRepo = DriftGoalRepository(db);
      final habitRepo = DriftHabitRepository(db);
      final checkRepo = DriftHabitCheckRepository(db);

      final carrera = await areaRepo.create(name: 'Carrera', color: '#D4A373');
      final goal = await goalRepo.upsert(
        areaId: carrera.id,
        title: 'Conseguir trabajo',
        weeklyHoursTarget: 6,
      );

      // Existing habit with 1 completed prior week (Mon Nov 30, Wed Dec 2 -> 2/2)
      // and 1 check-in earlier this week (Mon Dec 7 -> 1/2).
      final existing = await habitRepo.upsert(
        goalId: goal.id,
        title: 'Practicar algoritmos',
        frequencyPerWeek: 2,
        reminderTime: '09:00',
      );
      await checkRepo.checkIn(
        habitId: existing.id,
        date: DateTime(2026, 11, 30),
      );
      await checkRepo.checkIn(
        habitId: existing.id,
        date: DateTime(2026, 12, 2),
      );
      await checkRepo.checkIn(
        habitId: existing.id,
        date: DateTime(2026, 12, 7),
      );

      await pumpDetail(
        tester,
        db,
        goal.id,
        today: today,
        notifications: notifClient,
      );

      expect(find.text('Practicar algoritmos'), findsOneWidget);
      expect(find.text('1 de 2 esta semana'), findsOneWidget);
      expect(find.text('Racha: 1 semana'), findsOneWidget);
      expect(find.text('09:00'), findsOneWidget);

      // Tapping the habit marks today's check-in -> 2 de 2 esta semana & Racha: 2 semanas.
      await tester.ensureVisible(
        find.byKey(ValueKey('habit-toggle-${existing.id}')),
      );
      await tester.tap(find.byKey(ValueKey('habit-toggle-${existing.id}')));
      await tester.pumpAndSettle();

      expect(find.text('2 de 2 esta semana'), findsOneWidget);
      expect(find.text('Racha: 2 semanas'), findsOneWidget);
      expect(
        (await checkRepo.watchByHabit(existing.id).first).map((c) => c.date),
        contains(DateTime.utc(2026, 12, 9)),
      );

      // Tapping again removes today's check-in -> back to 1 de 2 & Racha: 1 semana.
      await tester.tap(find.byKey(ValueKey('habit-toggle-${existing.id}')));
      await tester.pumpAndSettle();

      expect(find.text('1 de 2 esta semana'), findsOneWidget);
      expect(find.text('Racha: 1 semana'), findsOneWidget);

      // Create a new habit from GoalDetailScreen.
      await tester.ensureVisible(find.text('Agregar hábito'));
      await tester.tap(find.text('Agregar hábito'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('habit-title-field')),
        'Enviar postulaciones',
      );
      await tester.tap(find.byKey(const ValueKey('habit-frequency-4')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Guardar hábito'));
      await tester.tap(find.text('Guardar hábito'));
      await tester.pumpAndSettle();

      expect(find.text('Enviar postulaciones'), findsOneWidget);
      expect(find.text('0 de 4 esta semana'), findsOneWidget);

      // Edit the new habit from its menu.
      await tester.ensureVisible(
        find.byTooltip('Opciones de Enviar postulaciones'),
      );
      await tester.tap(find.byTooltip('Opciones de Enviar postulaciones'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Editar hábito'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('habit-title-field')),
        'Postular a vacantes',
      );
      await tester.ensureVisible(find.text('Guardar cambios'));
      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();

      expect(find.text('Postular a vacantes'), findsOneWidget);
      expect(find.text('Enviar postulaciones'), findsNothing);

      // Delete the new habit with confirmation (cancel then confirm).
      await tester.tap(find.byTooltip('Opciones de Postular a vacantes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.text('Postular a vacantes'), findsOneWidget);

      await tester.tap(find.byTooltip('Opciones de Postular a vacantes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
      await tester.pumpAndSettle();
      expect(find.text('Postular a vacantes'), findsNothing);
      expect((await habitRepo.watchByGoal(goal.id).first).map((h) => h.title), [
        'Practicar algoritmos',
      ]);
    },
  );
}
