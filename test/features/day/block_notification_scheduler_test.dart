import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeforge/core/db/app_database.dart';
import 'package:lifeforge/features/day/data/drift_time_block_repository.dart';
import 'package:lifeforge/features/day/domain/block_notification_scheduler.dart';
import 'package:lifeforge/features/day/domain/time_block.dart';
import 'package:lifeforge/features/goals/data/drift_goal_repository.dart';

import '../../fakes.dart';

void main() {
  late AppDatabase db;
  late DriftGoalRepository goalRepo;
  late DriftTimeBlockRepository blockRepo;
  late FakeLocalNotificationClient client;
  late DateTime now;
  late BlockNotificationScheduler scheduler;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    now = DateTime.utc(2026, 11, 30, 8, 0);
    goalRepo = DriftGoalRepository(db, clock: () => now);
    blockRepo = DriftTimeBlockRepository(db, clock: () => now);
    client = FakeLocalNotificationClient();
    scheduler = BlockNotificationScheduler(db, client, clock: () => now);
  });

  tearDown(() => db.close());

  test(
    'schedules future active blocks at startAt with title, ignoring past and deleted blocks (S5)',
    () async {
      final goal = await goalRepo.upsert(
        areaId: 'area-1',
        title: 'Conseguir trabajo',
        metricCurrent: 0,
        metricTarget: 5,
        metricUnit: 'entrevistas',
        weeklyHoursTarget: 6,
      );
      final day = DateTime.utc(2026, 11, 30);

      // Past block (07:00 < 08:00): should not be scheduled.
      await blockRepo.upsert(
        date: day,
        startAt: DateTime.utc(2026, 11, 30, 7, 0),
        endAt: DateTime.utc(2026, 11, 30, 7, 45),
        kind: TimeBlockKind.protected,
        protectedKind: ProtectedBlockKind.rest,
        title: 'Bloque pasado',
      );
      // Future goal block (09:00 > 08:00): should be scheduled.
      final futureBlock = await blockRepo.upsert(
        date: day,
        startAt: DateTime.utc(2026, 11, 30, 9, 0),
        endAt: DateTime.utc(2026, 11, 30, 10, 30),
        kind: TimeBlockKind.goal,
        goalId: goal.id,
        title: 'Practicar entrevista',
      );
      // Soft-deleted future block: should not be scheduled.
      final deletedBlock = await blockRepo.upsert(
        date: day,
        startAt: DateTime.utc(2026, 11, 30, 11, 0),
        endAt: DateTime.utc(2026, 11, 30, 12, 0),
        kind: TimeBlockKind.protected,
        protectedKind: ProtectedBlockKind.buffer,
        title: 'Eliminado',
      );
      await blockRepo.delete(deletedBlock.id);

      await scheduler.rescheduleAll();

      expect(client.initializeCalls, 1);
      expect(client.scheduled.values, hasLength(1));
      final scheduled = client.scheduled.values.single;
      expect(scheduled.blockId, futureBlock.id);
      expect(scheduled.title, 'Practicar entrevista');
      expect(scheduled.scheduledAt, DateTime.utc(2026, 11, 30, 9, 0));
    },
  );

  test(
    'midnight-crossing block (A4) schedules notification at its start on its start day',
    () async {
      final startDay = DateTime(2026, 11, 30);
      final sleepStart = DateTime(2026, 11, 30, 23, 0).toUtc();
      final sleepEnd = DateTime(2026, 12, 1, 7, 0).toUtc();
      final sleep = await blockRepo.upsert(
        date: startDay,
        startAt: sleepStart,
        endAt: sleepEnd,
        kind: TimeBlockKind.protected,
        protectedKind: ProtectedBlockKind.sleep,
        title: 'Sueño',
      );

      await scheduler.rescheduleAll();

      final scheduled = client.scheduled.values.single;
      expect(scheduled.blockId, sleep.id);
      expect(scheduled.title, 'Sueño');
      expect(scheduled.scheduledAt, sleepStart);
    },
  );

  test(
    'rescheduling updates edited blocks and removes deleted ones cleanly',
    () async {
      final day = DateTime.utc(2026, 11, 30);
      final block = await blockRepo.upsert(
        date: day,
        startAt: DateTime.utc(2026, 11, 30, 14, 0),
        endAt: DateTime.utc(2026, 11, 30, 15, 0),
        kind: TimeBlockKind.protected,
        protectedKind: ProtectedBlockKind.rest,
        title: 'Título inicial',
      );
      await scheduler.rescheduleAll();
      expect(client.scheduled.values.single.title, 'Título inicial');

      await blockRepo.upsert(
        id: block.id,
        date: day,
        startAt: DateTime.utc(2026, 11, 30, 16, 0),
        endAt: DateTime.utc(2026, 11, 30, 17, 0),
        kind: TimeBlockKind.protected,
        protectedKind: ProtectedBlockKind.rest,
        title: 'Título editado',
      );
      await scheduler.rescheduleAll();
      expect(client.scheduled.values, hasLength(1));
      expect(client.scheduled.values.single.title, 'Título editado');
      expect(
        client.scheduled.values.single.scheduledAt,
        DateTime.utc(2026, 11, 30, 16, 0),
      );

      await blockRepo.delete(block.id);
      await scheduler.rescheduleAll();
      expect(client.scheduled, isEmpty);
    },
  );

  test(
    'rescheduling blocks preserves scheduled habit reminder notifications (Phase 2 T5 regression)',
    () async {
      await client.scheduleHabit(
        ScheduledHabitNotification(
          id: 0x40000001,
          habitId: 'habit-1',
          date: '2026-11-30',
          title: 'Meditar',
          body: 'Hábito · 5 veces por semana',
          scheduledAt: DateTime.utc(2026, 11, 30, 9, 0),
        ),
      );

      final day = DateTime.utc(2026, 11, 30);
      await blockRepo.upsert(
        date: day,
        startAt: DateTime.utc(2026, 11, 30, 14, 0),
        endAt: DateTime.utc(2026, 11, 30, 15, 0),
        kind: TimeBlockKind.protected,
        protectedKind: ProtectedBlockKind.rest,
        title: 'Descanso',
      );
      await scheduler.rescheduleAll();

      expect(client.scheduled.values.map((b) => b.title), ['Descanso']);
      expect(client.scheduledHabits.values.map((h) => h.title), ['Meditar']);
    },
  );
}
