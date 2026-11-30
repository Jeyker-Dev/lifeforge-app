import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeforge/core/db/app_database.dart';
import 'package:lifeforge/features/day/data/drift_time_block_repository.dart';
import 'package:lifeforge/features/day/domain/time_block.dart';
import 'package:lifeforge/features/goals/data/drift_goal_repository.dart';
import 'package:lifeforge/features/tracking/data/drift_time_entry_repository.dart';
import 'package:lifeforge/features/tracking/domain/time_entry.dart';

void main() {
  late AppDatabase db;
  late DriftGoalRepository goalRepo;
  late DriftTimeBlockRepository blockRepo;
  late DriftTimeEntryRepository entryRepo;
  late DateTime now;
  int entrySeq = 0;

  final t09 = DateTime.utc(2026, 11, 28, 9);
  final t0930 = DateTime.utc(2026, 11, 28, 9, 30);
  final t10 = DateTime.utc(2026, 11, 28, 10);
  final t1030 = DateTime.utc(2026, 11, 28, 10, 30);

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    now = DateTime.utc(2026, 11, 28, 10);
    entrySeq = 0;
    goalRepo = DriftGoalRepository(
      db,
      clock: () => now,
      idGenerator: () => 'goal-1',
    );
    blockRepo = DriftTimeBlockRepository(
      db,
      clock: () => now,
      idGenerator: () => 'block-1',
    );
    entryRepo = DriftTimeEntryRepository(
      db,
      clock: () => now,
      idGenerator: () => 'entry-${++entrySeq}',
    );
  });

  tearDown(() => db.close());

  test(
    'create persists entries, allows overlaps (A2), and enqueues outbox',
    () async {
      final goal = await goalRepo.upsert(
        areaId: 'area-1',
        title: 'Ship Phase 2',
        metricCurrent: 0,
        metricTarget: 6,
        metricUnit: 'tasks',
        weeklyHoursTarget: 8,
      );
      final block = await blockRepo.upsert(
        date: DateTime.utc(2026, 11, 28),
        startAt: t09,
        endAt: t10,
        kind: TimeBlockKind.goal,
        goalId: goal.id,
        title: 'Deep work',
      );
      await db.delete(db.syncOutbox).go();

      final e1 = await entryRepo.create(
        startedAt: t09,
        endedAt: t10,
        goalId: goal.id,
        blockId: block.id,
      );
      final e2 = await entryRepo.create(startedAt: t0930, endedAt: t1030);

      expect(e1.id, 'entry-1');
      expect(e1.goalId, goal.id);
      expect(e1.blockId, block.id);
      expect(e1.pendingSync, isTrue);
      expect(e2.id, 'entry-2');
      expect(e2.goalId, isNull);
      expect(e2.blockId, isNull);

      expect(await entryRepo.watchAll().first, [e1, e2]);
      expect(await entryRepo.watchRange(t09, t0930).first, [e1]);

      final outbox = await db.select(db.syncOutbox).get();
      expect(outbox.map((o) => (o.entity, o.entityId)), [
        ('time_entry', 'entry-1'),
        ('time_entry', 'entry-2'),
      ]);
    },
  );

  test('rejects modifying an existing time entry (S4 immutability)', () async {
    final created = await entryRepo.create(startedAt: t09, endedAt: t10);
    await db.delete(db.syncOutbox).go();

    await expectLater(
      entryRepo.create(id: created.id, startedAt: t09, endedAt: t1030),
      throwsA(
        isA<TimeEntryValidationException>().having(
          (e) => e.reason,
          'reason',
          TimeEntryValidationReason.immutableEntry,
        ),
      ),
    );

    final stored = (await entryRepo.watchAll().first).single;
    expect(stored.endedAt, t10);
    expect(await db.select(db.syncOutbox).get(), isEmpty);
  });

  test(
    'delete soft-deletes an active entry once and enqueues outbox',
    () async {
      final created = await entryRepo.create(startedAt: t09, endedAt: t10);
      await db.delete(db.syncOutbox).go();

      final deleteTime = now.add(const Duration(minutes: 5));
      now = deleteTime;
      await entryRepo.delete(created.id);
      await entryRepo.delete(created.id); // idempotent no-op

      expect(await entryRepo.watchAll().first, isEmpty);
      final row = (await db.select(db.timeEntries).get()).single;
      expect(row.deletedAt, deleteTime.toIso8601String());
      expect(row.updatedAt, deleteTime.toIso8601String());

      final outbox = await db.select(db.syncOutbox).get();
      expect(outbox.map((o) => (o.entity, o.entityId)), [
        ('time_entry', created.id),
      ]);
    },
  );

  test(
    'rejects invalid time range and missing references without persisting',
    () async {
      await expectLater(
        entryRepo.create(startedAt: t10, endedAt: t10),
        throwsA(
          isA<TimeEntryValidationException>().having(
            (e) => e.reason,
            'reason',
            TimeEntryValidationReason.invalidTimeRange,
          ),
        ),
      );
      await expectLater(
        entryRepo.create(startedAt: t09, endedAt: t10, goalId: 'missing-goal'),
        throwsA(
          isA<TimeEntryValidationException>().having(
            (e) => e.reason,
            'reason',
            TimeEntryValidationReason.goalNotFound,
          ),
        ),
      );
      await expectLater(
        entryRepo.create(
          startedAt: t09,
          endedAt: t10,
          blockId: 'missing-block',
        ),
        throwsA(
          isA<TimeEntryValidationException>().having(
            (e) => e.reason,
            'reason',
            TimeEntryValidationReason.blockNotFound,
          ),
        ),
      );

      expect(await db.select(db.timeEntries).get(), isEmpty);
      expect(await db.select(db.syncOutbox).get(), isEmpty);
    },
  );
}
