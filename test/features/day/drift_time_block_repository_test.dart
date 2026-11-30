import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeforge/core/db/app_database.dart';
import 'package:lifeforge/features/day/data/drift_time_block_repository.dart';
import 'package:lifeforge/features/day/domain/time_block.dart';
import 'package:lifeforge/features/goals/data/drift_goal_action_repository.dart';
import 'package:lifeforge/features/goals/data/drift_goal_repository.dart';
import 'package:lifeforge/features/goals/domain/goal_action.dart';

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
}
