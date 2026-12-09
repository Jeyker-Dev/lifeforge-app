import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeforge/core/db/app_database.dart';
import 'package:lifeforge/features/goals/data/drift_goal_repository.dart';
import 'package:lifeforge/features/habits/data/drift_habit_repository.dart';
import 'package:lifeforge/features/habits/domain/habit.dart';

void main() {
  late AppDatabase db;
  late DriftGoalRepository goalRepo;
  late DriftHabitRepository habitRepo;
  late DateTime now;
  int goalSeq = 0;
  int habitSeq = 0;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    now = DateTime.utc(2026, 12, 9, 12);
    goalSeq = 0;
    habitSeq = 0;
    goalRepo = DriftGoalRepository(
      db,
      clock: () => now,
      idGenerator: () => 'goal-${++goalSeq}',
    );
    habitRepo = DriftHabitRepository(
      db,
      clock: () => now,
      idGenerator: () => 'habit-${++habitSeq}',
    );
  });

  tearDown(() => db.close());

  test(
    'upsert creates habit with trimmed title, UTC updated_at, and outbox entry (S2)',
    () async {
      final created = await habitRepo.upsert(
        goalId: 'goal-1',
        title: '  Meditar 10 minutos  ',
        frequencyPerWeek: 5,
        reminderTime: '08:00',
      );

      expect(created.id, 'habit-1');
      expect(created.goalId, 'goal-1');
      expect(created.title, 'Meditar 10 minutos');
      expect(created.frequencyPerWeek, 5);
      expect(created.reminderTime, '08:00');
      expect(created.status, HabitStatus.active);
      expect(created.updatedAt, now);
      expect(created.deletedAt, isNull);
      expect(created.pendingSync, isTrue);

      final outbox = await db.select(db.syncOutbox).get();
      expect(outbox, hasLength(1));
      expect(outbox.single.entity, 'habit');
      expect(outbox.single.entityId, 'habit-1');
    },
  );

  test(
    'upsert validates title, frequency (1..7), and HH:mm reminderTime (S2)',
    () async {
      await expectLater(
        () => habitRepo.upsert(
          goalId: 'goal-1',
          title: '   ',
          frequencyPerWeek: 3,
        ),
        throwsA(
          isA<HabitValidationException>().having(
            (e) => e.reason,
            'reason',
            HabitValidationReason.emptyTitle,
          ),
        ),
      );

      await expectLater(
        () => habitRepo.upsert(
          goalId: 'goal-1',
          title: 'a' * 201,
          frequencyPerWeek: 3,
        ),
        throwsA(
          isA<HabitValidationException>().having(
            (e) => e.reason,
            'reason',
            HabitValidationReason.titleTooLong,
          ),
        ),
      );

      for (final invalidFreq in [0, 8]) {
        await expectLater(
          () => habitRepo.upsert(
            goalId: 'goal-1',
            title: 'Leer',
            frequencyPerWeek: invalidFreq,
          ),
          throwsA(
            isA<HabitValidationException>().having(
              (e) => e.reason,
              'reason',
              HabitValidationReason.invalidFrequency,
            ),
          ),
        );
      }

      await expectLater(
        () => habitRepo.upsert(
          goalId: 'goal-1',
          title: 'Leer',
          frequencyPerWeek: 3,
          reminderTime: '25:00',
        ),
        throwsA(
          isA<HabitValidationException>().having(
            (e) => e.reason,
            'reason',
            HabitValidationReason.invalidReminderTime,
          ),
        ),
      );
    },
  );

  test(
    'soft-deleting a goal hides its habits in watchByGoal and watchAll without deleting them locally (S7)',
    () async {
      final goal = await goalRepo.upsert(
        areaId: 'area-1',
        title: 'Salud física',
        weeklyHoursTarget: 4,
      );
      final otherGoal = await goalRepo.upsert(
        areaId: 'area-1',
        title: 'Carrera',
        weeklyHoursTarget: 6,
      );
      final h1 = await habitRepo.upsert(
        goalId: goal.id,
        title: 'Trotar',
        frequencyPerWeek: 3,
      );
      final h2 = await habitRepo.upsert(
        goalId: otherGoal.id,
        title: 'Practicar inglés',
        frequencyPerWeek: 5,
      );

      expect((await habitRepo.watchByGoal(goal.id).first).map((h) => h.id), [
        h1.id,
      ]);
      expect((await habitRepo.watchAll().first).map((h) => h.id), [
        h1.id,
        h2.id,
      ]);

      await db.delete(db.syncOutbox).go();
      now = now.add(const Duration(minutes: 5));
      await goalRepo.delete(goal.id);

      // Hidden in app streams.
      expect(await habitRepo.watchByGoal(goal.id).first, isEmpty);
      expect((await habitRepo.watchAll().first).map((h) => h.id), [h2.id]);

      // Underlying habit row is NOT soft-deleted and no habit outbox entry was written.
      final habitRow = await (db.select(
        db.habits,
      )..where((t) => t.id.equals(h1.id))).getSingle();
      expect(habitRow.deletedAt, isNull);
      final outbox = await db.select(db.syncOutbox).get();
      expect(outbox.map((e) => (e.entity, e.entityId)), [('goal', goal.id)]);
    },
  );

  test(
    'delete soft-deletes habit and excludes it from watch queries',
    () async {
      final habit = await habitRepo.upsert(
        goalId: 'goal-1',
        title: 'Escribir diario',
        frequencyPerWeek: 4,
      );
      await db.delete(db.syncOutbox).go();

      now = now.add(const Duration(minutes: 3));
      await habitRepo.delete(habit.id);

      expect(await habitRepo.watchByGoal('goal-1').first, isEmpty);
      final row = await (db.select(
        db.habits,
      )..where((t) => t.id.equals(habit.id))).getSingle();
      expect(row.deletedAt, now.toIso8601String());
      final outbox = await db.select(db.syncOutbox).get();
      expect(outbox.map((e) => (e.entity, e.entityId)), [('habit', habit.id)]);
    },
  );
}
