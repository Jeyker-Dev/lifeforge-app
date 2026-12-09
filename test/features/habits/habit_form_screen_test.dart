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
import 'package:lifeforge/features/goals/data/drift_goal_repository.dart';
import 'package:lifeforge/features/habits/data/drift_habit_repository.dart';
import 'package:lifeforge/features/habits/domain/habit.dart';
import 'package:lifeforge/features/habits/presentation/habit_form_screen.dart';

import '../../fakes.dart';

void main() {
  Future<void> pumpForm(
    WidgetTester tester,
    AppDatabase db, {
    required String goalId,
    Habit? habit,
    FakeLocalNotificationClient? notifications,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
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
          home: HabitFormScreen(goalId: goalId, habit: habit),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'validates empty title and creates habit with frequency 1..7 and optional reminder time',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final areaRepo = DriftAreaRepository(db);
      final goalRepo = DriftGoalRepository(db);
      final habitRepo = DriftHabitRepository(db);

      final salud = await areaRepo.create(name: 'Salud', color: '#E07A5F');
      final goal = await goalRepo.upsert(
        areaId: salud.id,
        title: 'Correr 10 km',
        weeklyHoursTarget: 4,
      );

      await pumpForm(tester, db, goalId: goal.id);

      expect(find.text('Nuevo hábito'), findsOneWidget);
      for (var i = 1; i <= 7; i++) {
        expect(find.byKey(ValueKey('habit-frequency-$i')), findsOneWidget);
      }

      // Empty title rejected without saving.
      await tester.tap(find.text('Guardar hábito'));
      await tester.pumpAndSettle();
      expect(find.text('Ingresa un título.'), findsOneWidget);
      expect(await habitRepo.watchByGoal(goal.id).first, isEmpty);

      // Fill title, pick frequency 5, pick reminder time via TimePicker, save.
      await tester.enterText(
        find.byKey(const ValueKey('habit-title-field')),
        'Trotar por la mañana',
      );
      await tester.tap(find.byKey(const ValueKey('habit-frequency-5')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('habit-reminder-field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Guardar hábito'));
      await tester.tap(find.text('Guardar hábito'));
      await tester.pumpAndSettle();

      final saved = (await habitRepo.watchByGoal(goal.id).first).single;
      expect(saved.title, 'Trotar por la mañana');
      expect(saved.frequencyPerWeek, 5);
      expect(saved.reminderTime, '09:00');
      expect(saved.status, HabitStatus.active);
    },
  );

  testWidgets(
    'edits existing habit, clears reminder time, and updates status',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final areaRepo = DriftAreaRepository(db);
      final goalRepo = DriftGoalRepository(db);
      final habitRepo = DriftHabitRepository(db);

      final salud = await areaRepo.create(name: 'Salud', color: '#E07A5F');
      final goal = await goalRepo.upsert(
        areaId: salud.id,
        title: 'Dormir bien',
        weeklyHoursTarget: 2,
      );
      final habit = await habitRepo.upsert(
        goalId: goal.id,
        title: 'Apagar pantallas',
        frequencyPerWeek: 6,
        reminderTime: '22:00',
      );

      await pumpForm(tester, db, goalId: goal.id, habit: habit);

      expect(find.text('Editar hábito'), findsOneWidget);
      expect(find.text('22:00'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('habit-title-field')),
        'Apagar pantallas temprano',
      );
      await tester.tap(find.byKey(const ValueKey('habit-frequency-7')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Quitar recordatorio'));
      await tester.pumpAndSettle();
      expect(find.text('Sin recordatorio'), findsOneWidget);

      await tester.tap(find.text('Pausado'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Guardar cambios'));
      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();

      final updated = (await habitRepo.watchByGoal(goal.id).first).single;
      expect(updated.id, habit.id);
      expect(updated.title, 'Apagar pantallas temprano');
      expect(updated.frequencyPerWeek, 7);
      expect(updated.reminderTime, isNull);
      expect(updated.status, HabitStatus.paused);
    },
  );
}
