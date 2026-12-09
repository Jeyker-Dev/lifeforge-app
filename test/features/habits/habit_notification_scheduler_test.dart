import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeforge/core/db/app_database.dart';
import 'package:lifeforge/core/sync/sync_service.dart';
import 'package:lifeforge/features/day/domain/block_notification_scheduler.dart';
import 'package:lifeforge/features/goals/data/drift_goal_repository.dart';
import 'package:lifeforge/features/habits/data/drift_habit_check_repository.dart';
import 'package:lifeforge/features/habits/data/drift_habit_repository.dart';
import 'package:lifeforge/features/habits/data/habits_remote.dart';
import 'package:lifeforge/features/habits/domain/habit.dart';
import 'package:lifeforge/features/habits/domain/habit_notification_scheduler.dart';

import '../../fakes.dart';

void main() {
  late AppDatabase db;
  late FakeLocalNotificationClient client;
  late DateTime now;
  late HabitNotificationScheduler scheduler;
  late DriftGoalRepository goalRepo;
  late DriftHabitRepository habitRepo;
  late DriftHabitCheckRepository checkRepo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    client = FakeLocalNotificationClient();
    // 2026-12-09 08:00 UTC (using UTC as local via toLocal: (dt) => dt.toUtc()).
    now = DateTime.utc(2026, 12, 9, 8, 0);
    scheduler = HabitNotificationScheduler(
      db,
      client,
      clock: () => now,
      toLocal: (dt) => dt.toUtc(),
    );
    goalRepo = DriftGoalRepository(
      db,
      clock: () => now,
      onHabitsChanged: scheduler.rescheduleAll,
    );
    habitRepo = DriftHabitRepository(
      db,
      clock: () => now,
      onHabitsChanged: scheduler.rescheduleAll,
    );
    checkRepo = DriftHabitCheckRepository(
      db,
      clock: () => now,
      onChecksChanged: scheduler.rescheduleAll,
    );
  });

  tearDown(() => db.close());

  test(
    'schedules reminder at reminder_time on days without check-ins and skips days with check-ins (S5)',
    () async {
      final goal = await goalRepo.upsert(
        areaId: 'area-1',
        title: 'Salud',
        weeklyHoursTarget: 4,
      );
      final habit = await habitRepo.upsert(
        goalId: goal.id,
        title: 'Meditar 10 min',
        frequencyPerWeek: 5,
        reminderTime: '09:00',
      );
      // Habit without reminderTime -> never scheduled.
      await habitRepo.upsert(
        goalId: goal.id,
        title: 'Estirar',
        frequencyPerWeek: 3,
      );
      // Paused habit -> never scheduled.
      await habitRepo.upsert(
        goalId: goal.id,
        title: 'Pausado',
        frequencyPerWeek: 3,
        reminderTime: '10:00',
        status: HabitStatus.paused,
      );

      // Initially all 7 days (Dec 9..Dec 15 at 09:00 UTC) are scheduled.
      expect(client.scheduledHabits.values, hasLength(habitReminderWindowDays));
      expect(
        client.scheduledHabits.values.every((n) => n.habitId == habit.id),
        isTrue,
      );
      expect(client.scheduledHabits.values.map((n) => n.date).toList(), [
        '2026-12-09',
        '2026-12-10',
        '2026-12-11',
        '2026-12-12',
        '2026-12-13',
        '2026-12-14',
        '2026-12-15',
      ]);
      expect(
        client.scheduledHabits.values.first.scheduledAt,
        DateTime.utc(2026, 12, 9, 9, 0),
      );

      // Checking in today (2026-12-09) cancels today's reminder and keeps future days.
      await checkRepo.toggle(
        habitId: habit.id,
        date: DateTime.utc(2026, 12, 9),
      );
      expect(client.scheduledHabits.values.map((n) => n.date).toList(), [
        '2026-12-10',
        '2026-12-11',
        '2026-12-12',
        '2026-12-13',
        '2026-12-14',
        '2026-12-15',
      ]);

      // Unchecking today reschedules today's reminder since 09:00 is still in future.
      await checkRepo.toggle(
        habitId: habit.id,
        date: DateTime.utc(2026, 12, 9),
      );
      expect(client.scheduledHabits.values, hasLength(habitReminderWindowDays));
      expect(client.scheduledHabits.values.first.date, '2026-12-09');
    },
  );

  test(
    'skips today when reminder_time already passed and reschedules on habit edit, delete, and goal delete (S5, S7)',
    () async {
      now = DateTime.utc(2026, 12, 9, 10, 0);
      final goal = await goalRepo.upsert(
        areaId: 'area-1',
        title: 'Carrera',
        weeklyHoursTarget: 6,
      );
      final habit = await habitRepo.upsert(
        goalId: goal.id,
        title: 'Leer',
        frequencyPerWeek: 4,
        reminderTime: '09:00',
      );

      // 09:00 today is in the past relative to 10:00 -> starts tomorrow Dec 10.
      expect(client.scheduledHabits.values.map((n) => n.date).toList(), [
        '2026-12-10',
        '2026-12-11',
        '2026-12-12',
        '2026-12-13',
        '2026-12-14',
        '2026-12-15',
      ]);

      // Editing reminder_time to 20:00 schedules today too.
      await habitRepo.upsert(
        id: habit.id,
        goalId: goal.id,
        title: 'Leer antes de dormir',
        frequencyPerWeek: 4,
        reminderTime: '20:00',
      );
      expect(client.scheduledHabits.values, hasLength(habitReminderWindowDays));
      expect(
        client.scheduledHabits.values.first.scheduledAt,
        DateTime.utc(2026, 12, 9, 20, 0),
      );
      expect(client.scheduledHabits.values.first.title, 'Leer antes de dormir');

      // Soft-deleting the parent goal hides the habit and cancels its reminders (S7).
      await goalRepo.delete(goal.id);
      expect(client.scheduledHabits, isEmpty);
    },
  );

  test(
    'preserves existing block notifications when rescheduling habit reminders and vice versa (T5 regression)',
    () async {
      await client.schedule(
        ScheduledBlockNotification(
          id: notificationIdForBlock('block-1'),
          blockId: 'block-1',
          title: 'Bloque existente',
          body: '14:00 – 15:00 · Bloque planificado',
          scheduledAt: DateTime.utc(2026, 12, 9, 14, 0),
        ),
      );

      final habit = await habitRepo.upsert(
        goalId: 'goal-1',
        title: 'Correr',
        frequencyPerWeek: 3,
        reminderTime: '09:00',
      );
      expect(client.scheduledHabits, isNotEmpty);
      expect(client.scheduled.values.map((b) => b.title), ['Bloque existente']);

      // Deleting the habit cancels only habit notifications, leaving block intact.
      await habitRepo.delete(habit.id);
      expect(client.scheduledHabits, isEmpty);
      expect(client.scheduled.values.map((b) => b.title), ['Bloque existente']);
    },
  );

  test(
    'SyncService pull of habits triggers habit reminder rescheduling (S5)',
    () async {
      final areasRemote = FakeAreasRemote();
      final habitsRemote = FakeHabitsRemote()
        ..pullResponseHabits = [
          RemoteHabit(
            id: 'remote-habit-1',
            goalId: 'goal-1',
            title: 'Hábito remoto',
            frequencyPerWeek: 3,
            reminderTime: '18:00',
            status: 'active',
            updatedAt: now.toIso8601String(),
            deletedAt: null,
            serverUpdatedAt: '2026-12-09T08:05:00.000Z',
          ),
        ];
      final sync = SyncService(
        db,
        areasRemote,
        habitsRemote: habitsRemote,
        onHabitsPulled: scheduler.rescheduleAll,
      );

      await sync.syncAll();

      expect(client.scheduledHabits.values, hasLength(habitReminderWindowDays));
      expect(client.scheduledHabits.values.first.title, 'Hábito remoto');
      expect(
        client.scheduledHabits.values.first.scheduledAt,
        DateTime.utc(2026, 12, 9, 18, 0),
      );
    },
  );
}
