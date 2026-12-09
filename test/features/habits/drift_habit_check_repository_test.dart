import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeforge/core/db/app_database.dart';
import 'package:lifeforge/features/goals/data/drift_goal_repository.dart';
import 'package:lifeforge/features/habits/data/drift_habit_check_repository.dart';
import 'package:lifeforge/features/habits/data/drift_habit_repository.dart';

void main() {
  late AppDatabase db;
  late DriftGoalRepository goalRepo;
  late DriftHabitRepository habitRepo;
  late DriftHabitCheckRepository checkRepo;
  late DateTime now;
  int goalSeq = 0;
  int habitSeq = 0;
  int checkSeq = 0;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    now = DateTime.utc(2026, 12, 9, 12);
    goalSeq = 0;
    habitSeq = 0;
    checkSeq = 0;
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
    checkRepo = DriftHabitCheckRepository(
      db,
      clock: () => now,
      idGenerator: () => 'check-${++checkSeq}',
    );
  });

  tearDown(() => db.close());

  test(
    'checkIn and toggle create, soft-delete, and re-activate the same row id for a date (S3)',
    () async {
      final date = DateTime(2026, 12, 9);

      final added = await checkRepo.toggle(habitId: 'habit-1', date: date);
      expect(added, isTrue);

      var active = await checkRepo.watchByHabit('habit-1').first;
      expect(active, hasLength(1));
      expect(active.single.id, 'check-1');
      expect(active.single.date, DateTime.utc(2026, 12, 9));
      expect(active.single.pendingSync, isTrue);

      // Second toggle soft-deletes the existing check-in.
      now = now.add(const Duration(minutes: 1));
      final kept = await checkRepo.toggle(habitId: 'habit-1', date: date);
      expect(kept, isFalse);
      expect(await checkRepo.watchByHabit('habit-1').first, isEmpty);

      final deletedRow = await (db.select(
        db.habitChecks,
      )..where((t) => t.id.equals('check-1'))).getSingle();
      expect(deletedRow.deletedAt, now.toIso8601String());

      // Third toggle re-activates the SAME row id instead of inserting a duplicate.
      now = now.add(const Duration(minutes: 1));
      final reAdded = await checkRepo.toggle(habitId: 'habit-1', date: date);
      expect(reAdded, isTrue);

      active = await checkRepo.watchByHabit('habit-1').first;
      expect(active, hasLength(1));
      expect(active.single.id, 'check-1');
      expect(active.single.deletedAt, isNull);
      expect(await db.select(db.habitChecks).get(), hasLength(1));
      expect(await db.select(db.syncOutbox).get(), hasLength(3));
    },
  );

  test(
    'watchByGoal hides check-ins for soft-deleted habits and soft-deleted goals (S7)',
    () async {
      final goal = await goalRepo.upsert(
        areaId: 'area-1',
        title: 'Salud',
        weeklyHoursTarget: 3,
      );
      final h1 = await habitRepo.upsert(
        goalId: goal.id,
        title: 'Trotar',
        frequencyPerWeek: 3,
      );
      final h2 = await habitRepo.upsert(
        goalId: goal.id,
        title: 'Estirar',
        frequencyPerWeek: 5,
      );

      await checkRepo.checkIn(habitId: h1.id, date: DateTime(2026, 12, 8));
      await checkRepo.checkIn(habitId: h2.id, date: DateTime(2026, 12, 9));

      expect(await checkRepo.watchByGoal(goal.id).first, hasLength(2));

      now = now.add(const Duration(minutes: 1));
      await habitRepo.delete(h1.id);
      expect(
        (await checkRepo.watchByGoal(goal.id).first).map((c) => c.habitId),
        [h2.id],
      );

      now = now.add(const Duration(minutes: 1));
      await goalRepo.delete(goal.id);
      expect(await checkRepo.watchByGoal(goal.id).first, isEmpty);
    },
  );
}
