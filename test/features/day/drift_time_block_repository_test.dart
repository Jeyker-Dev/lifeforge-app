import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeforge/core/db/app_database.dart';
import 'package:lifeforge/features/day/data/drift_time_block_repository.dart';
import 'package:lifeforge/features/day/domain/block_notification_scheduler.dart';
import 'package:lifeforge/features/day/domain/time_block.dart';
import 'package:lifeforge/features/goals/data/drift_goal_action_repository.dart';
import 'package:lifeforge/features/goals/data/drift_goal_repository.dart';
import 'package:lifeforge/features/goals/domain/goal_action.dart';

import '../../fakes.dart';

void main() {
  late AppDatabase db;
  late DriftGoalRepository goalRepo;
  late DriftGoalActionRepository actionRepo;
  late DriftTimeBlockRepository blockRepo;
  late DateTime now;
  int goalSeq = 0;
  int actionSeq = 0;
  int blockSeq = 0;

  final day = DateTime.utc(2026, 11, 28);
  final t09 = DateTime.utc(2026, 11, 28, 9);
  final t10 = DateTime.utc(2026, 11, 28, 10);
  final t11 = DateTime.utc(2026, 11, 28, 11);

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    now = DateTime.utc(2026, 11, 28, 8);
    goalSeq = 0;
    actionSeq = 0;
    blockSeq = 0;
    goalRepo = DriftGoalRepository(
      db,
      clock: () => now,
      idGenerator: () => 'goal-${++goalSeq}',
    );
    actionRepo = DriftGoalActionRepository(
      db,
      clock: () => now,
      idGenerator: () => 'action-${++actionSeq}',
    );
    blockRepo = DriftTimeBlockRepository(
      db,
      clock: () => now,
      idGenerator: () => 'block-${++blockSeq}',
    );
  });

  tearDown(() => db.close());

  Future<String> createActiveGoal({String title = 'Ship Phase 2'}) async {
    final goal = await goalRepo.upsert(
      areaId: 'area-1',
      title: title,
      metricCurrent: 0,
      metricTarget: 6,
      metricUnit: 'tasks',
      weeklyHoursTarget: 8,
    );
    await db.delete(db.syncOutbox).go();
    return goal.id;
  }

  test(
    'upsert creates goal and protected blocks and enqueues outbox',
    () async {
      final goalId = await createActiveGoal();
      final action = await actionRepo.upsert(
        goalId: goalId,
        title: 'Drift tables',
        kind: GoalActionKind.task,
      );
      await db.delete(db.syncOutbox).go();

      final goalBlock = await blockRepo.upsert(
        date: day,
        startAt: t09,
        endAt: t10,
        kind: TimeBlockKind.goal,
        goalId: goalId,
        goalActionId: action.id,
        title: '  Deep work  ',
        note: 'Focus on T2',
      );
      final restBlock = await blockRepo.upsert(
        date: day,
        startAt: t10,
        endAt: t11,
        kind: TimeBlockKind.protected,
        protectedKind: ProtectedBlockKind.rest,
        title: 'Break',
      );

      expect(goalBlock.id, 'block-1');
      expect(goalBlock.title, 'Deep work');
      expect(goalBlock.goalId, goalId);
      expect(goalBlock.goalActionId, action.id);
      expect(goalBlock.protectedKind, isNull);
      expect(goalBlock.pendingSync, isTrue);

      expect(restBlock.id, 'block-2');
      expect(restBlock.kind, TimeBlockKind.protected);
      expect(restBlock.protectedKind, ProtectedBlockKind.rest);
      expect(restBlock.goalId, isNull);

      final watched = await blockRepo.watchByDate(day).first;
      expect(watched, [goalBlock, restBlock]);

      final outbox = await db.select(db.syncOutbox).get();
      expect(outbox.map((e) => (e.entity, e.entityId)), [
        ('time_block', 'block-1'),
        ('time_block', 'block-2'),
      ]);
    },
  );

  test(
    'upsert updates existing block without overlapping itself and preserves serverUpdatedAt',
    () async {
      final goalId = await createActiveGoal();
      final created = await blockRepo.upsert(
        date: day,
        startAt: t09,
        endAt: t10,
        kind: TimeBlockKind.goal,
        goalId: goalId,
        title: 'Original',
      );
      await (db.update(
        db.timeBlocks,
      )..where((t) => t.id.equals(created.id))).write(
        const TimeBlocksCompanion(
          serverUpdatedAt: Value('2026-11-28T08:05:00.000Z'),
        ),
      );

      now = now.add(const Duration(minutes: 10));
      final updated = await blockRepo.upsert(
        id: created.id,
        date: day,
        startAt: t09,
        endAt: t10,
        kind: TimeBlockKind.goal,
        goalId: goalId,
        title: 'Updated',
      );

      expect(updated.title, 'Updated');
      expect(updated.serverUpdatedAt, DateTime.utc(2026, 11, 28, 8, 5));
      expect((await blockRepo.watchByDate(day).first).single, updated);
    },
  );

  test(
    'rejects overlapping blocks on the same date without persisting or enqueueing (A2)',
    () async {
      final goalId = await createActiveGoal();
      await blockRepo.upsert(
        date: day,
        startAt: t09,
        endAt: t10,
        kind: TimeBlockKind.goal,
        goalId: goalId,
        title: 'First',
      );
      await db.delete(db.syncOutbox).go();

      await expectLater(
        blockRepo.upsert(
          date: day,
          startAt: DateTime.utc(2026, 11, 28, 9, 30),
          endAt: DateTime.utc(2026, 11, 28, 10, 30),
          kind: TimeBlockKind.protected,
          protectedKind: ProtectedBlockKind.buffer,
          title: 'Overlap',
        ),
        throwsA(
          isA<TimeBlockValidationException>().having(
            (e) => e.reason,
            'reason',
            TimeBlockValidationReason.overlappingBlock,
          ),
        ),
      );

      expect(await blockRepo.watchByDate(day).first, hasLength(1));
      expect(await db.select(db.syncOutbox).get(), isEmpty);

      // Adjacent block and block on another date succeed.
      final adjacent = await blockRepo.upsert(
        date: day,
        startAt: t10,
        endAt: t11,
        kind: TimeBlockKind.protected,
        protectedKind: ProtectedBlockKind.rest,
        title: 'Adjacent',
      );
      final nextDay = DateTime.utc(2026, 11, 29);
      final otherDay = await blockRepo.upsert(
        date: nextDay,
        startAt: t09,
        endAt: t10,
        kind: TimeBlockKind.protected,
        protectedKind: ProtectedBlockKind.sleep,
        title: 'Other day',
      );
      expect(adjacent.id, 'block-2');
      expect(otherDay.id, 'block-3');
    },
  );

  test(
    'soft delete hides block, enqueues outbox, and frees the time slot',
    () async {
      final goalId = await createActiveGoal();
      final block = await blockRepo.upsert(
        date: day,
        startAt: t09,
        endAt: t10,
        kind: TimeBlockKind.goal,
        goalId: goalId,
        title: 'To delete',
      );
      await db.delete(db.syncOutbox).go();

      now = now.add(const Duration(minutes: 5));
      await blockRepo.delete(block.id);

      expect(await blockRepo.watchByDate(day).first, isEmpty);
      final outbox = await db.select(db.syncOutbox).get();
      expect(outbox.map((e) => (e.entity, e.entityId)), [
        ('time_block', block.id),
      ]);

      final replacement = await blockRepo.upsert(
        date: day,
        startAt: t09,
        endAt: t10,
        kind: TimeBlockKind.protected,
        protectedKind: ProtectedBlockKind.rest,
        title: 'Replacement',
      );
      expect((await blockRepo.watchByDate(day).first).single, replacement);
    },
  );

  test(
    'rejects goal block pointing to missing or deleted goal without persisting',
    () async {
      final deletedGoalId = await createActiveGoal();
      await goalRepo.delete(deletedGoalId);
      await db.delete(db.syncOutbox).go();

      for (final badGoalId in ['missing-goal', deletedGoalId]) {
        await expectLater(
          blockRepo.upsert(
            date: day,
            startAt: t09,
            endAt: t10,
            kind: TimeBlockKind.goal,
            goalId: badGoalId,
            title: 'Invalid goal ref',
          ),
          throwsA(
            isA<TimeBlockValidationException>().having(
              (e) => e.reason,
              'reason',
              TimeBlockValidationReason.inactiveOrMissingGoal,
            ),
          ),
        );
      }

      expect(await db.select(db.timeBlocks).get(), isEmpty);
      expect(await db.select(db.syncOutbox).get(), isEmpty);
    },
  );

  test(
    'rejects goal block whose goalActionId is missing or belongs to another goal',
    () async {
      final goalA = await createActiveGoal(title: 'Goal A');
      final goalB = await createActiveGoal(title: 'Goal B');
      final actionOnB = await actionRepo.upsert(
        goalId: goalB,
        title: 'Action B',
        kind: GoalActionKind.task,
      );
      await db.delete(db.syncOutbox).go();

      await expectLater(
        blockRepo.upsert(
          date: day,
          startAt: t09,
          endAt: t10,
          kind: TimeBlockKind.goal,
          goalId: goalA,
          goalActionId: 'missing-action',
          title: 'Missing action',
        ),
        throwsA(
          isA<TimeBlockValidationException>().having(
            (e) => e.reason,
            'reason',
            TimeBlockValidationReason.goalActionNotFound,
          ),
        ),
      );

      await expectLater(
        blockRepo.upsert(
          date: day,
          startAt: t09,
          endAt: t10,
          kind: TimeBlockKind.goal,
          goalId: goalA,
          goalActionId: actionOnB.id,
          title: 'Wrong goal action',
        ),
        throwsA(
          isA<TimeBlockValidationException>().having(
            (e) => e.reason,
            'reason',
            TimeBlockValidationReason.goalActionGoalMismatch,
          ),
        ),
      );

      expect(await db.select(db.timeBlocks).get(), isEmpty);
      expect(await db.select(db.syncOutbox).get(), isEmpty);
    },
  );

  test('rejects invalid time range without persisting or enqueueing', () async {
    final goalId = await createActiveGoal();

    await expectLater(
      blockRepo.upsert(
        date: day,
        startAt: t10,
        endAt: t10,
        kind: TimeBlockKind.goal,
        goalId: goalId,
        title: 'Zero duration',
      ),
      throwsA(
        isA<TimeBlockValidationException>().having(
          (e) => e.reason,
          'reason',
          TimeBlockValidationReason.invalidTimeRange,
        ),
      ),
    );

    expect(await db.select(db.timeBlocks).get(), isEmpty);
    expect(await db.select(db.syncOutbox).get(), isEmpty);
  });

  group('copyDay', () {
    final sourceDay = DateTime.utc(2026, 11, 28);
    final targetDay = DateTime.utc(2026, 11, 30);

    test(
      'successful copy creates independent blocks and outbox entries (S2)',
      () async {
        final goalId = await createActiveGoal();
        final action = await actionRepo.upsert(
          goalId: goalId,
          title: 'Write tests',
          kind: GoalActionKind.task,
        );
        final sourceGoal = await blockRepo.upsert(
          date: sourceDay,
          startAt: DateTime(2026, 11, 28, 9, 0).toUtc(),
          endAt: DateTime(2026, 11, 28, 10, 30).toUtc(),
          kind: TimeBlockKind.goal,
          goalId: goalId,
          goalActionId: action.id,
          title: 'Write tests',
          note: 'Focus',
        );
        final sourceRest = await blockRepo.upsert(
          date: sourceDay,
          startAt: DateTime(2026, 11, 28, 11, 0).toUtc(),
          endAt: DateTime(2026, 11, 28, 11, 30).toUtc(),
          kind: TimeBlockKind.protected,
          protectedKind: ProtectedBlockKind.rest,
          title: 'Walk',
        );
        await (db.update(
          db.timeBlocks,
        )..where((t) => t.id.equals(sourceGoal.id))).write(
          const TimeBlocksCompanion(
            serverUpdatedAt: Value('2026-11-28T08:05:00.000Z'),
          ),
        );
        await db.delete(db.syncOutbox).go();

        now = now.add(const Duration(days: 2));
        final copied = await blockRepo.copyDay(
          sourceDate: sourceDay,
          targetDate: targetDay,
        );

        expect(copied, hasLength(2));
        expect(copied[0].id, isNot(sourceGoal.id));
        expect(copied[1].id, isNot(sourceRest.id));
        expect(copied[0].date, targetDay);
        expect(copied[0].startAt, DateTime(2026, 11, 30, 9, 0).toUtc());
        expect(copied[0].endAt, DateTime(2026, 11, 30, 10, 30).toUtc());
        expect(copied[0].goalId, goalId);
        expect(copied[0].goalActionId, action.id);
        expect(copied[0].title, 'Write tests');
        expect(copied[0].note, 'Focus');
        expect(copied[0].serverUpdatedAt, isNull);
        expect(copied[0].pendingSync, isTrue);

        expect(copied[1].date, targetDay);
        expect(copied[1].startAt, DateTime(2026, 11, 30, 11, 0).toUtc());
        expect(copied[1].endAt, DateTime(2026, 11, 30, 11, 30).toUtc());
        expect(copied[1].kind, TimeBlockKind.protected);
        expect(copied[1].protectedKind, ProtectedBlockKind.rest);
        expect(copied[1].title, 'Walk');

        final outbox = await db.select(db.syncOutbox).get();
        expect(outbox.map((e) => (e.entity, e.entityId)), [
          ('time_block', copied[0].id),
          ('time_block', copied[1].id),
        ]);

        // Modifying or deleting a copied block does not affect the source day.
        await blockRepo.delete(copied[0].id);
        final sourceAfterDelete = await blockRepo.watchByDate(sourceDay).first;
        expect(sourceAfterDelete, hasLength(2));
      },
    );

    test(
      'overlap on target day aborts entire copy with no rows and no outbox entries (A2)',
      () async {
        final goalId = await createActiveGoal();
        await blockRepo.upsert(
          date: sourceDay,
          startAt: DateTime(2026, 11, 28, 9, 0).toUtc(),
          endAt: DateTime(2026, 11, 28, 10, 0).toUtc(),
          kind: TimeBlockKind.goal,
          goalId: goalId,
          title: 'First source block',
        );
        final secondStart = DateTime(2026, 11, 28, 14, 0).toUtc();
        final secondEnd = DateTime(2026, 11, 28, 15, 0).toUtc();
        await blockRepo.upsert(
          date: sourceDay,
          startAt: secondStart,
          endAt: secondEnd,
          kind: TimeBlockKind.protected,
          protectedKind: ProtectedBlockKind.buffer,
          title: 'Conflicting afternoon block',
        );
        final existingTarget = await blockRepo.upsert(
          date: targetDay,
          startAt: DateTime(2026, 11, 30, 14, 30).toUtc(),
          endAt: DateTime(2026, 11, 30, 15, 30).toUtc(),
          kind: TimeBlockKind.protected,
          protectedKind: ProtectedBlockKind.rest,
          title: 'Existing target block',
        );
        await db.delete(db.syncOutbox).go();

        await expectLater(
          blockRepo.copyDay(sourceDate: sourceDay, targetDate: targetDay),
          throwsA(
            isA<TimeBlockCopyConflictException>()
                .having(
                  (e) => e.reason,
                  'reason',
                  TimeBlockValidationReason.overlappingBlock,
                )
                .having(
                  (e) => e.blockTitle,
                  'blockTitle',
                  'Conflicting afternoon block',
                )
                .having((e) => e.sourceStartAt, 'sourceStartAt', secondStart)
                .having((e) => e.sourceEndAt, 'sourceEndAt', secondEnd),
          ),
        );

        final targetBlocks = await blockRepo.watchByDate(targetDay).first;
        expect(targetBlocks.map((b) => b.id), [existingTarget.id]);
        expect(await db.select(db.syncOutbox).get(), isEmpty);
      },
    );

    test(
      'deleted goal or deleted action on a source block aborts whole copy',
      () async {
        final validGoalId = await createActiveGoal(title: 'Valid goal');
        final doomedGoalId = await createActiveGoal(title: 'Doomed goal');
        await blockRepo.upsert(
          date: sourceDay,
          startAt: DateTime(2026, 11, 28, 8, 0).toUtc(),
          endAt: DateTime(2026, 11, 28, 9, 0).toUtc(),
          kind: TimeBlockKind.goal,
          goalId: validGoalId,
          title: 'Earlier valid block',
        );
        final doomedStart = DateTime(2026, 11, 28, 10, 0).toUtc();
        final doomedEnd = DateTime(2026, 11, 28, 11, 0).toUtc();
        await blockRepo.upsert(
          date: sourceDay,
          startAt: doomedStart,
          endAt: doomedEnd,
          kind: TimeBlockKind.goal,
          goalId: doomedGoalId,
          title: 'Block with deleted goal',
        );
        // Deleting the goal after the source day is in the past leaves the past
        // block intact, simulating copying from a past day after goal deletion.
        now = DateTime.utc(2026, 11, 29, 8);
        await goalRepo.delete(doomedGoalId);
        await db.delete(db.syncOutbox).go();

        await expectLater(
          blockRepo.copyDay(sourceDate: sourceDay, targetDate: targetDay),
          throwsA(
            isA<TimeBlockCopyConflictException>()
                .having(
                  (e) => e.reason,
                  'reason',
                  TimeBlockValidationReason.inactiveOrMissingGoal,
                )
                .having(
                  (e) => e.blockTitle,
                  'blockTitle',
                  'Block with deleted goal',
                )
                .having((e) => e.sourceStartAt, 'sourceStartAt', doomedStart)
                .having((e) => e.sourceEndAt, 'sourceEndAt', doomedEnd),
          ),
        );

        expect(await blockRepo.watchByDate(targetDay).first, isEmpty);
        expect(await db.select(db.syncOutbox).get(), isEmpty);

        // Also test deleted goal action on a source block.
        final action = await actionRepo.upsert(
          goalId: validGoalId,
          title: 'Deleted action',
          kind: GoalActionKind.task,
        );
        final actionBlockStart = DateTime(2026, 11, 28, 13, 0).toUtc();
        final actionBlockEnd = DateTime(2026, 11, 28, 14, 0).toUtc();
        final actionSourceDay = DateTime.utc(2026, 11, 27);
        await blockRepo.upsert(
          date: actionSourceDay,
          startAt: actionBlockStart,
          endAt: actionBlockEnd,
          kind: TimeBlockKind.goal,
          goalId: validGoalId,
          goalActionId: action.id,
          title: 'Block with deleted action',
        );
        await actionRepo.delete(action.id);
        await db.delete(db.syncOutbox).go();

        await expectLater(
          blockRepo.copyDay(sourceDate: actionSourceDay, targetDate: targetDay),
          throwsA(
            isA<TimeBlockCopyConflictException>()
                .having(
                  (e) => e.reason,
                  'reason',
                  TimeBlockValidationReason.goalActionNotFound,
                )
                .having(
                  (e) => e.blockTitle,
                  'blockTitle',
                  'Block with deleted action',
                )
                .having(
                  (e) => e.sourceStartAt,
                  'sourceStartAt',
                  actionBlockStart,
                )
                .having((e) => e.sourceEndAt, 'sourceEndAt', actionBlockEnd),
          ),
        );

        expect(await blockRepo.watchByDate(targetDay).first, isEmpty);
        expect(await db.select(db.syncOutbox).get(), isEmpty);
      },
    );

    test(
      'source block crossing midnight (A4) is copied to the day it starts on',
      () async {
        final sleepStart = DateTime(2026, 11, 28, 23, 0).toUtc();
        final sleepEnd = DateTime(2026, 11, 29, 7, 0).toUtc();
        await blockRepo.upsert(
          date: sourceDay,
          startAt: sleepStart,
          endAt: sleepEnd,
          kind: TimeBlockKind.protected,
          protectedKind: ProtectedBlockKind.sleep,
          title: 'Sleep',
        );
        await db.delete(db.syncOutbox).go();

        final copied = await blockRepo.copyDay(
          sourceDate: sourceDay,
          targetDate: targetDay,
        );

        expect(copied, hasLength(1));
        expect(copied.single.date, targetDay);
        expect(copied.single.startAt, DateTime(2026, 11, 30, 23, 0).toUtc());
        expect(copied.single.endAt, DateTime(2026, 12, 1, 7, 0).toUtc());
        expect(
          await blockRepo.watchByDate(DateTime.utc(2026, 12, 1)).first,
          isEmpty,
        );
      },
    );
  });

  test(
    'reschedules block notifications on create, edit, copyDay, delete, and goal cascade delete (S5)',
    () async {
      final client = FakeLocalNotificationClient();
      final scheduler = BlockNotificationScheduler(
        db,
        client,
        clock: () => now,
      );
      final notifiedBlockRepo = DriftTimeBlockRepository(
        db,
        clock: () => now,
        onBlocksChanged: scheduler.rescheduleAll,
      );
      final notifiedGoalRepo = DriftGoalRepository(
        db,
        clock: () => now,
        onBlocksChanged: scheduler.rescheduleAll,
      );

      final goal = await notifiedGoalRepo.upsert(
        areaId: 'area-1',
        title: 'Goal',
        metricCurrent: 0,
        metricTarget: 5,
        metricUnit: 'u',
        weeklyHoursTarget: 4,
      );

      // Create
      final created = await notifiedBlockRepo.upsert(
        date: day,
        startAt: t09,
        endAt: t10,
        kind: TimeBlockKind.goal,
        goalId: goal.id,
        title: 'Bloque inicial',
      );
      expect(client.scheduled.values.map((n) => n.title), ['Bloque inicial']);
      expect(client.scheduled.values.single.scheduledAt, t09);

      // Edit
      await notifiedBlockRepo.upsert(
        id: created.id,
        date: day,
        startAt: t10,
        endAt: t11,
        kind: TimeBlockKind.goal,
        goalId: goal.id,
        title: 'Bloque editado',
      );
      expect(client.scheduled.values.map((n) => n.title), ['Bloque editado']);
      expect(client.scheduled.values.single.scheduledAt, t10);

      // Copy day
      final nextDay = DateTime.utc(2026, 11, 29);
      await notifiedBlockRepo.copyDay(sourceDate: day, targetDate: nextDay);
      expect(client.scheduled.values, hasLength(2));

      // Delete one block
      await notifiedBlockRepo.delete(created.id);
      expect(client.scheduled.values, hasLength(1));
      expect(
        client.scheduled.values.single.scheduledAt,
        DateTime.utc(2026, 11, 29, 10),
      );

      // Cascade delete via goal deletion clears remaining future block
      await notifiedGoalRepo.delete(goal.id);
      expect(client.scheduled, isEmpty);
    },
  );
}
