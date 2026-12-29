import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeforge/core/db/app_database.dart';
import 'package:lifeforge/core/sync/sync_service.dart';
import 'package:lifeforge/features/areas/data/areas_remote.dart';
import 'package:lifeforge/features/areas/data/drift_area_repository.dart';
import 'package:lifeforge/features/day/data/drift_time_block_repository.dart';
import 'package:lifeforge/features/day/data/time_blocks_remote.dart';
import 'package:lifeforge/features/day/domain/block_notification_scheduler.dart';
import 'package:lifeforge/features/day/domain/time_block.dart';
import 'package:lifeforge/features/goals/data/drift_goal_action_repository.dart';
import 'package:lifeforge/features/goals/data/drift_goal_repository.dart';
import 'package:lifeforge/features/goals/data/goal_actions_remote.dart';
import 'package:lifeforge/features/goals/data/goals_remote.dart';
import 'package:lifeforge/features/goals/domain/goal_action.dart';
import 'package:lifeforge/features/habits/data/drift_habit_check_repository.dart';
import 'package:lifeforge/features/habits/data/drift_habit_repository.dart';
import 'package:lifeforge/features/habits/data/habit_checks_remote.dart';
import 'package:lifeforge/features/habits/data/habits_remote.dart';
import 'package:lifeforge/features/habits/domain/habit.dart';
import 'package:lifeforge/features/review/data/drift_weekly_review_repository.dart';
import 'package:lifeforge/features/review/data/weekly_reviews_remote.dart';
import 'package:lifeforge/features/review/domain/weekly_review.dart';
import 'package:lifeforge/features/tracking/data/drift_time_entry_repository.dart';
import 'package:lifeforge/features/tracking/data/time_entries_remote.dart';

import '../../fakes.dart';

void main() {
  late AppDatabase db;
  late DriftAreaRepository repo;
  late FakeAreasRemote remote;
  late SyncService sync;
  late DateTime now;
  int idSeq = 0;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    now = DateTime.utc(2026, 11, 24, 12);
    idSeq = 0;
    repo = DriftAreaRepository(
      db,
      clock: () => now,
      idGenerator: () => 'area-${++idSeq}',
    );
    remote = FakeAreasRemote();
    sync = SyncService(db, remote);
  });

  tearDown(() => db.close());

  test(
    'a create while offline stays in the outbox and is pushed later',
    () async {
      final area = await repo.create(name: 'Salud', color: '#E07A5F');
      remote.putError = const SyncNetworkException();

      await sync.syncAreas();

      expect(remote.pushed, hasLength(1));
      expect((await repo.watchAll().first).single.pendingSync, isTrue);
      expect(await db.select(db.syncOutbox).get(), hasLength(1));
      expect(remote.pulledSince, isEmpty);

      remote.putError = null;
      await sync.syncAreas();

      expect(remote.pushed, hasLength(2));
      expect(remote.pushed.last.id, area.id);
      expect(await db.select(db.syncOutbox).get(), isEmpty);
      final synced = (await repo.watchAll().first).single;
      expect(synced.pendingSync, isFalse);
      expect(synced.serverUpdatedAt, DateTime.utc(2026, 11, 24, 12, 5));
    },
  );

  test(
    'a server response with a newer version overwrites the local row',
    () async {
      final area = await repo.create(name: 'Salud', color: '#E07A5F');
      remote.onPut = (payload) => RemoteArea(
        id: payload.id,
        name: 'Salud desde servidor',
        color: '#81B29A',
        position: 3,
        updatedAt: '2026-11-24T13:00:00.000Z',
        deletedAt: null,
        serverUpdatedAt: '2026-11-24T13:00:01.000Z',
      );

      await sync.syncAreas();

      final local = (await repo.watchAll().first).single;
      expect(local.id, area.id);
      expect(local.name, 'Salud desde servidor');
      expect(local.color, '#81B29A');
      expect(local.position, 3);
      expect(local.updatedAt, DateTime.utc(2026, 11, 24, 13));
      expect(local.pendingSync, isFalse);
      expect(await db.select(db.syncOutbox).get(), isEmpty);
    },
  );

  test(
    'a 4xx on push drops the outbox entry and keeps the local row',
    () async {
      final area = await repo.create(name: 'Salud', color: '#E07A5F');
      remote.putError = const SyncClientException(422);

      await sync.syncAreas();

      expect(await db.select(db.syncOutbox).get(), isEmpty);
      final local = (await repo.watchAll().first).single;
      expect(local.id, area.id);
      expect(local.name, 'Salud');
      expect(local.pendingSync, isFalse);
    },
  );

  test('a pull does not overwrite an area with a pending local edit', () async {
    final area = await repo.create(name: 'Salud', color: '#E07A5F');
    await sync.syncAreas();

    now = now.add(const Duration(minutes: 10));
    await repo.rename(id: area.id, name: 'Salud editada offline');

    remote.onPut = (_) => throw const SyncNetworkException();
    await sync.syncAreas();

    // Simulate a pull running while the area still has a pending outbox entry
    // (for instance, if an outbox entry exists when pull processes the response).
    remote.onPut = null;
    remote.pullResponseAreas = [
      RemoteArea(
        id: area.id,
        name: 'Salud vieja del servidor',
        color: '#E07A5F',
        position: 0,
        updatedAt: '2026-11-24T12:00:00.000Z',
        deletedAt: null,
        serverUpdatedAt: '2026-11-24T12:05:00.000Z',
      ),
    ];

    // Insert a second local edit during push so pull sees a pending outbox row.
    remote.onPut = (payload) {
      db
          .into(db.syncOutbox)
          .insert(
            SyncOutboxCompanion.insert(
              entity: DriftAreaRepository.entityName,
              entityId: area.id,
              createdAt: now.toIso8601String(),
            ),
          );
      return RemoteArea(
        id: payload.id,
        name: 'Salud editada offline',
        color: payload.color,
        position: payload.position,
        updatedAt: payload.updatedAt,
        deletedAt: payload.deletedAt,
        serverUpdatedAt: '2026-11-24T12:15:00.000Z',
      );
    };

    await sync.syncAreas();

    final local = (await repo.watchAll().first).single;
    expect(local.name, 'Salud editada offline');
    expect(local.pendingSync, isTrue);
  });

  test('deleted areas from a pull disappear from watchAll()', () async {
    final area = await repo.create(name: 'Salud', color: '#E07A5F');
    await sync.syncAreas();
    expect(await repo.watchAll().first, hasLength(1));

    remote.pullResponseAreas = [
      RemoteArea(
        id: area.id,
        name: 'Salud',
        color: '#E07A5F',
        position: 0,
        updatedAt: '2026-11-24T14:00:00.000Z',
        deletedAt: '2026-11-24T14:00:00.000Z',
        serverUpdatedAt: '2026-11-24T14:00:01.000Z',
      ),
    ];

    await sync.syncAreas();

    expect(await repo.watchAll().first, isEmpty);
  });

  test('the cursor is stored and reused across pulls', () async {
    remote.nextCursor = 'cursor-1';
    await sync.syncAreas();

    remote.nextCursor = 'cursor-2';
    await sync.syncAreas();

    await sync.syncAreas();

    expect(remote.pulledSince, [null, 'cursor-1', 'cursor-2']);
  });

  test('two concurrent syncAreas() calls produce one push', () async {
    await repo.create(name: 'Salud', color: '#E07A5F');
    remote.putGate = Completer<void>();

    final first = sync.syncAreas();
    final second = sync.syncAreas();
    remote.putGate!.complete();
    await Future.wait([first, second]);

    expect(remote.pushed, hasLength(1));
    expect(remote.pulledSince, hasLength(1));
  });

  group('multi-entity sync (areas, goals, goal_actions)', () {
    late DriftGoalRepository goalRepo;
    late DriftGoalActionRepository actionRepo;
    late FakeGoalsRemote goalsRemote;
    late FakeGoalActionsRemote actionsRemote;
    late SyncService fullSync;
    int goalSeq = 0;
    int actionSeq = 0;

    setUp(() {
      goalSeq = 0;
      actionSeq = 0;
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
      goalsRemote = FakeGoalsRemote();
      actionsRemote = FakeGoalActionsRemote();
      fullSync = SyncService(
        db,
        remote,
        goalsRemote: goalsRemote,
        goalActionsRemote: actionsRemote,
      );
    });

    test(
      'area sync behavior is unchanged when all remotes are wired',
      () async {
        final area = await repo.create(name: 'Salud', color: '#E07A5F');
        remote.nextCursor = 'area-cursor-1';

        await fullSync.syncAll();

        expect(remote.pushed.map((p) => p.id), [area.id]);
        expect(goalsRemote.pushed, isEmpty);
        expect(actionsRemote.pushed, isEmpty);
        final synced = (await repo.watchAll().first).single;
        expect(synced.pendingSync, isFalse);
        expect(synced.serverUpdatedAt, DateTime.utc(2026, 11, 24, 12, 5));
      },
    );

    test(
      'pushes in order areas, then goals, then goal_actions even when created out of order',
      () async {
        final log = <String>[];
        remote.onPut = (p) {
          log.add('area:${p.id}');
          return RemoteArea(
            id: p.id,
            name: p.name,
            color: p.color,
            position: p.position,
            updatedAt: p.updatedAt,
            deletedAt: p.deletedAt,
            serverUpdatedAt: '2026-11-24T12:05:00.000Z',
          );
        };
        goalsRemote.onPut = (p) {
          log.add('goal:${p.id}');
          return RemoteGoal(
            id: p.id,
            areaId: p.areaId,
            title: p.title,
            why: p.why,
            targetDate: p.targetDate,
            metricCurrent: p.metricCurrent,
            metricTarget: p.metricTarget,
            metricUnit: p.metricUnit,
            weeklyHoursTarget: p.weeklyHoursTarget,
            status: p.status,
            updatedAt: p.updatedAt,
            deletedAt: p.deletedAt,
            serverUpdatedAt: '2026-11-24T12:05:00.000Z',
          );
        };
        actionsRemote.onPut = (p) {
          log.add('action:${p.id}');
          return RemoteGoalAction(
            id: p.id,
            goalId: p.goalId,
            title: p.title,
            kind: p.kind,
            done: p.done,
            position: p.position,
            updatedAt: p.updatedAt,
            deletedAt: p.deletedAt,
            serverUpdatedAt: '2026-11-24T12:05:00.000Z',
          );
        };

        // Enqueue action, then goal, then area to prove SyncService orders by entity type.
        final action = await actionRepo.upsert(
          goalId: 'goal-1',
          title: 'Actualizar CV',
          kind: GoalActionKind.task,
        );
        final goal = await goalRepo.upsert(
          areaId: 'area-1',
          title: 'Conseguir trabajo',
          metricCurrent: 0,
          metricTarget: 5,
          metricUnit: 'entrevistas',
          weeklyHoursTarget: 6,
        );
        final area = await repo.create(name: 'Carrera', color: '#D4A373');

        await fullSync.syncAll();

        expect(log, [
          'area:${area.id}',
          'goal:${goal.id}',
          'action:${action.id}',
        ]);
      },
    );

    test(
      'pull applies newer updatedAt, ignores older, and keeps local row on a tie',
      () async {
        final goalNewer = await goalRepo.upsert(
          areaId: 'area-1',
          title: 'Local old',
          metricCurrent: 1,
          metricTarget: 10,
          metricUnit: 'pasos',
          weeklyHoursTarget: 5,
        );
        final goalOlder = await goalRepo.upsert(
          areaId: 'area-1',
          title: 'Local newer',
          metricCurrent: 2,
          metricTarget: 10,
          metricUnit: 'pasos',
          weeklyHoursTarget: 5,
        );
        final goalTie = await goalRepo.upsert(
          areaId: 'area-1',
          title: 'Local tie',
          metricCurrent: 3,
          metricTarget: 10,
          metricUnit: 'pasos',
          weeklyHoursTarget: 5,
        );
        final actionNewer = await actionRepo.upsert(
          goalId: goalNewer.id,
          title: 'Action local old',
          kind: GoalActionKind.task,
        );
        final actionTie = await actionRepo.upsert(
          goalId: goalTie.id,
          title: 'Action local tie',
          kind: GoalActionKind.milestone,
        );

        // Push initial rows so outbox is empty before pull.
        await fullSync.syncAll();

        final tNewer = now.add(const Duration(minutes: 10)).toIso8601String();
        final tOlder = now
            .subtract(const Duration(minutes: 10))
            .toIso8601String();
        final tTie = now.toIso8601String();

        goalsRemote.pullResponseGoals = [
          RemoteGoal(
            id: goalNewer.id,
            areaId: 'area-1',
            title: 'Server newer',
            why: null,
            targetDate: null,
            metricCurrent: 5,
            metricTarget: 10,
            metricUnit: 'pasos',
            weeklyHoursTarget: 5,
            status: 'active',
            updatedAt: tNewer,
            deletedAt: null,
            serverUpdatedAt: '2026-11-24T13:00:00.000Z',
          ),
          RemoteGoal(
            id: goalOlder.id,
            areaId: 'area-1',
            title: 'Server older',
            why: null,
            targetDate: null,
            metricCurrent: 99,
            metricTarget: 10,
            metricUnit: 'pasos',
            weeklyHoursTarget: 5,
            status: 'active',
            updatedAt: tOlder,
            deletedAt: null,
            serverUpdatedAt: '2026-11-24T13:00:01.000Z',
          ),
          RemoteGoal(
            id: goalTie.id,
            areaId: 'area-1',
            title: 'Server tie',
            why: null,
            targetDate: null,
            metricCurrent: 88,
            metricTarget: 10,
            metricUnit: 'pasos',
            weeklyHoursTarget: 5,
            status: 'active',
            updatedAt: tTie,
            deletedAt: null,
            serverUpdatedAt: '2026-11-24T13:00:02.000Z',
          ),
        ];

        actionsRemote.pullResponseActions = [
          RemoteGoalAction(
            id: actionNewer.id,
            goalId: goalNewer.id,
            title: 'Action server newer',
            kind: 'task',
            done: true,
            position: 0,
            updatedAt: tNewer,
            deletedAt: null,
            serverUpdatedAt: '2026-11-24T13:00:00.000Z',
          ),
          RemoteGoalAction(
            id: actionTie.id,
            goalId: goalTie.id,
            title: 'Action server tie',
            kind: 'milestone',
            done: true,
            position: 0,
            updatedAt: tTie,
            deletedAt: null,
            serverUpdatedAt: '2026-11-24T13:00:01.000Z',
          ),
        ];

        await fullSync.syncAll();

        final goals = await goalRepo.watchByArea('area-1').first;
        final byId = {for (final g in goals) g.id: g};
        expect(byId[goalNewer.id]!.title, 'Server newer');
        expect(byId[goalOlder.id]!.title, 'Local newer');
        expect(byId[goalTie.id]!.title, 'Local tie');

        final aNewerList = await actionRepo.watchByGoal(goalNewer.id).first;
        expect(aNewerList.single.title, 'Action server newer');
        expect(aNewerList.single.done, isTrue);

        final aTieList = await actionRepo.watchByGoal(goalTie.id).first;
        expect(aTieList.single.title, 'Action local tie');
        expect(aTieList.single.done, isFalse);
      },
    );

    test(
      'soft deletes for goals and actions arrive from pull and hide them from watches',
      () async {
        final goal = await goalRepo.upsert(
          areaId: 'area-1',
          title: 'Meta',
          metricCurrent: 0,
          metricTarget: 1,
          metricUnit: 'u',
          weeklyHoursTarget: 1,
        );
        final action = await actionRepo.upsert(
          goalId: goal.id,
          title: 'Acción',
          kind: GoalActionKind.task,
        );
        await fullSync.syncAll();

        final deleteAt = now.add(const Duration(minutes: 5)).toIso8601String();
        goalsRemote.pullResponseGoals = [
          RemoteGoal(
            id: goal.id,
            areaId: 'area-1',
            title: 'Meta',
            why: null,
            targetDate: null,
            metricCurrent: 0,
            metricTarget: 1,
            metricUnit: 'u',
            weeklyHoursTarget: 1,
            status: 'active',
            updatedAt: deleteAt,
            deletedAt: deleteAt,
            serverUpdatedAt: '2026-11-24T13:00:00.000Z',
          ),
        ];
        actionsRemote.pullResponseActions = [
          RemoteGoalAction(
            id: action.id,
            goalId: goal.id,
            title: 'Acción',
            kind: 'task',
            done: false,
            position: 0,
            updatedAt: deleteAt,
            deletedAt: deleteAt,
            serverUpdatedAt: '2026-11-24T13:00:00.000Z',
          ),
        ];

        await fullSync.syncAll();

        expect(await goalRepo.watchByArea('area-1').first, isEmpty);
        expect(await actionRepo.watchByGoal(goal.id).first, isEmpty);
      },
    );

    test('separate cursors are stored and reused per entity', () async {
      remote.nextCursor = 'area-c1';
      goalsRemote.nextCursor = 'goal-c1';
      actionsRemote.nextCursor = 'action-c1';
      await fullSync.syncAll();

      remote.nextCursor = 'area-c2';
      goalsRemote.nextCursor = 'goal-c2';
      actionsRemote.nextCursor = 'action-c2';
      await fullSync.syncAll();

      expect(remote.pulledSince, [null, 'area-c1']);
      expect(goalsRemote.pulledSince, [null, 'goal-c1']);
      expect(actionsRemote.pulledSince, [null, 'action-c1']);
    });

    test('single-flight holds for concurrent syncAll() calls', () async {
      await repo.create(name: 'Salud', color: '#E07A5F');
      await goalRepo.upsert(
        areaId: 'area-1',
        title: 'Meta',
        metricCurrent: 0,
        metricTarget: 1,
        metricUnit: 'u',
        weeklyHoursTarget: 1,
      );
      await actionRepo.upsert(
        goalId: 'goal-1',
        title: 'Paso',
        kind: GoalActionKind.task,
      );
      remote.putGate = Completer<void>();

      final first = fullSync.syncAll();
      final second = fullSync.syncAll();
      remote.putGate!.complete();
      await Future.wait([first, second]);

      expect(remote.pushed, hasLength(1));
      expect(goalsRemote.pushed, hasLength(1));
      expect(actionsRemote.pushed, hasLength(1));
      expect(remote.pulledSince, hasLength(1));
      expect(goalsRemote.pulledSince, hasLength(1));
      expect(actionsRemote.pulledSince, hasLength(1));
    });

    test(
      'a 422 on push drops only that entry and keeps syncing the rest',
      () async {
        final badGoal = await goalRepo.upsert(
          areaId: 'missing-area',
          title: 'Inválida',
          metricCurrent: 0,
          metricTarget: 1,
          metricUnit: 'u',
          weeklyHoursTarget: 1,
        );
        final validGoal = await goalRepo.upsert(
          areaId: 'area-1',
          title: 'Válida',
          metricCurrent: 0,
          metricTarget: 1,
          metricUnit: 'u',
          weeklyHoursTarget: 1,
        );
        goalsRemote.onPut = (payload) {
          if (payload.id == badGoal.id) {
            throw const SyncClientException(422);
          }
          return RemoteGoal(
            id: payload.id,
            areaId: payload.areaId,
            title: payload.title,
            why: payload.why,
            targetDate: payload.targetDate,
            metricCurrent: payload.metricCurrent,
            metricTarget: payload.metricTarget,
            metricUnit: payload.metricUnit,
            weeklyHoursTarget: payload.weeklyHoursTarget,
            status: payload.status,
            updatedAt: payload.updatedAt,
            deletedAt: payload.deletedAt,
            serverUpdatedAt: '2026-11-24T12:05:00.000Z',
          );
        };

        await fullSync.syncAll();

        expect(await db.select(db.syncOutbox).get(), isEmpty);
        final badLocal =
            (await goalRepo.watchByArea('missing-area').first).single;
        expect(badLocal.pendingSync, isFalse);
        expect(badLocal.serverUpdatedAt, isNull);

        final validLocal = (await goalRepo.watchByArea('area-1').first).single;
        expect(validLocal.id, validGoal.id);
        expect(validLocal.pendingSync, isFalse);
        expect(validLocal.serverUpdatedAt, DateTime.utc(2026, 11, 24, 12, 5));
      },
    );

    test(
      'pushes null metric fields to outbox payload and pulls RemoteGoal with null metrics',
      () async {
        final localNoMetric = await goalRepo.upsert(
          areaId: 'area-1',
          title: 'Conseguir un segundo trabajo',
          weeklyHoursTarget: 6,
        );

        final pulledRemote = RemoteGoal.fromJson({
          'id': 'remote-no-metric',
          'area_id': 'area-1',
          'title': 'Dormir mejor',
          'why': null,
          'target_date': null,
          'metric_current': null,
          'metric_target': null,
          'metric_unit': null,
          'weekly_hours_target': 7,
          'status': 'active',
          'updated_at': '2026-11-25T12:00:00.000Z',
          'deleted_at': null,
          'server_updated_at': '2026-11-25T12:00:01.000Z',
        });
        goalsRemote.pullResponseGoals = [pulledRemote];

        await fullSync.syncAll();

        expect(goalsRemote.pushed, hasLength(1));
        final pushedJson = goalsRemote.pushed.single.toJson();
        expect(pushedJson['metric_current'], isNull);
        expect(pushedJson['metric_target'], isNull);
        expect(pushedJson['metric_unit'], isNull);

        final allGoals = await goalRepo.watchByArea('area-1').first;
        final byId = {for (final g in allGoals) g.id: g};
        expect(byId[localNoMetric.id]!.metricCurrent, isNull);
        expect(byId[localNoMetric.id]!.metricTarget, isNull);
        expect(byId[localNoMetric.id]!.metricUnit, isNull);
        expect(byId[localNoMetric.id]!.pendingSync, isFalse);

        expect(byId['remote-no-metric']!.title, 'Dormir mejor');
        expect(byId['remote-no-metric']!.metricCurrent, isNull);
        expect(byId['remote-no-metric']!.metricTarget, isNull);
        expect(byId['remote-no-metric']!.metricUnit, isNull);
      },
    );
  });

  group('default life areas seeding (A3)', () {
    late SyncService syncWithRepo;

    setUp(() {
      syncWithRepo = SyncService(db, remote, areaRepository: repo);
    });

    test(
      'creates the 5 default areas in order after an empty successful pull',
      () async {
        await syncWithRepo.syncAll();

        final areas = await repo.watchAll().first;
        expect(areas.map((a) => (a.name, a.color, a.position)).toList(), [
          ('Salud', '#E07A5F', 0),
          ('Carrera', '#D4A373', 1),
          ('Finanzas', '#81B29A', 2),
          ('Relaciones', '#D98C9B', 3),
          ('Ocio', '#A88BD9', 4),
        ]);
        expect(areas.every((a) => !a.pendingSync), isTrue);
        expect(remote.pushed, hasLength(5));
        expect(remote.serverAreas, hasLength(5));
      },
    );

    test('does not create defaults when local areas already exist', () async {
      await repo.create(name: 'Personalizada', color: '#E07A5F');

      await syncWithRepo.syncAll();

      final areas = await repo.watchAll().first;
      expect(areas.map((a) => a.name), ['Personalizada']);
    });

    test('does not create defaults when remote pull returns areas', () async {
      remote.pullResponseAreas = [
        const RemoteArea(
          id: 'remote-1',
          name: 'Proyecto',
          color: '#D4A373',
          position: 0,
          updatedAt: '2026-11-24T12:00:00.000Z',
          deletedAt: null,
          serverUpdatedAt: '2026-11-24T12:00:01.000Z',
        ),
      ];

      await syncWithRepo.syncAll();

      final areas = await repo.watchAll().first;
      expect(areas.map((a) => a.name), ['Proyecto']);
    });

    test(
      'does not create defaults when the pull fails with network or client error',
      () async {
        remote.pullError = const SyncNetworkException();
        await syncWithRepo.syncAll();
        expect(await db.select(db.areas).get(), isEmpty);

        remote.pullError = const SyncClientException(401);
        await syncWithRepo.syncAll();
        expect(await db.select(db.areas).get(), isEmpty);
      },
    );

    test(
      'does not create defaults when the only remote areas are soft-deleted',
      () async {
        remote.pullResponseAreas = [
          const RemoteArea(
            id: 'deleted-1',
            name: 'Salud',
            color: '#E07A5F',
            position: 0,
            updatedAt: '2026-11-24T12:00:00.000Z',
            deletedAt: '2026-11-24T12:00:00.000Z',
            serverUpdatedAt: '2026-11-24T12:00:01.000Z',
          ),
        ];

        await syncWithRepo.syncAll();

        expect(await repo.watchAll().first, isEmpty);
        final allRows = await db.select(db.areas).get();
        expect(allRows, hasLength(1));
        expect(allRows.single.id, 'deleted-1');
      },
    );

    test('running sync twice does not duplicate default areas', () async {
      await syncWithRepo.syncAll();
      await syncWithRepo.syncAll();

      final areas = await repo.watchAll().first;
      expect(areas, hasLength(5));
      expect(remote.pushed, hasLength(5));
    });
  });

  group('Phase 2 sync (time_blocks and time_entries, S7)', () {
    late DriftGoalRepository goalRepo;
    late DriftGoalActionRepository actionRepo;
    late DriftTimeBlockRepository blockRepo;
    late DriftTimeEntryRepository entryRepo;
    late FakeGoalsRemote goalsRemote;
    late FakeGoalActionsRemote actionsRemote;
    late FakeTimeBlocksRemote blocksRemote;
    late FakeTimeEntriesRemote entriesRemote;
    late SyncService fullSync;
    int seq = 0;

    setUp(() {
      seq = 0;
      goalRepo = DriftGoalRepository(
        db,
        clock: () => now,
        idGenerator: () => 'goal-${++seq}',
      );
      actionRepo = DriftGoalActionRepository(
        db,
        clock: () => now,
        idGenerator: () => 'action-${++seq}',
      );
      blockRepo = DriftTimeBlockRepository(
        db,
        clock: () => now,
        idGenerator: () => 'block-${++seq}',
      );
      entryRepo = DriftTimeEntryRepository(
        db,
        clock: () => now,
        idGenerator: () => 'entry-${++seq}',
      );
      goalsRemote = FakeGoalsRemote();
      actionsRemote = FakeGoalActionsRemote();
      blocksRemote = FakeTimeBlocksRemote();
      entriesRemote = FakeTimeEntriesRemote();
      fullSync = SyncService(
        db,
        remote,
        goalsRemote: goalsRemote,
        goalActionsRemote: actionsRemote,
        timeBlocksRemote: blocksRemote,
        timeEntriesRemote: entriesRemote,
      );
    });

    test(
      'pushes and pulls in exact order areas -> goals -> goal_actions -> time_blocks -> time_entries',
      () async {
        final log = <String>[];
        remote.onPut = (p) {
          log.add('push:area:${p.id}');
          return RemoteArea(
            id: p.id,
            name: p.name,
            color: p.color,
            position: p.position,
            updatedAt: p.updatedAt,
            deletedAt: p.deletedAt,
            serverUpdatedAt: '2026-11-24T12:05:00.000Z',
          );
        };
        goalsRemote.onPut = (p) {
          log.add('push:goal:${p.id}');
          return RemoteGoal(
            id: p.id,
            areaId: p.areaId,
            title: p.title,
            why: p.why,
            targetDate: p.targetDate,
            metricCurrent: p.metricCurrent,
            metricTarget: p.metricTarget,
            metricUnit: p.metricUnit,
            weeklyHoursTarget: p.weeklyHoursTarget,
            status: p.status,
            updatedAt: p.updatedAt,
            deletedAt: p.deletedAt,
            serverUpdatedAt: '2026-11-24T12:05:00.000Z',
          );
        };
        actionsRemote.onPut = (p) {
          log.add('push:action:${p.id}');
          return RemoteGoalAction(
            id: p.id,
            goalId: p.goalId,
            title: p.title,
            kind: p.kind,
            done: p.done,
            position: p.position,
            updatedAt: p.updatedAt,
            deletedAt: p.deletedAt,
            serverUpdatedAt: '2026-11-24T12:05:00.000Z',
          );
        };
        blocksRemote.onPut = (p) {
          log.add('push:block:${p.id}');
          return RemoteTimeBlock(
            id: p.id,
            date: p.date,
            startAt: p.startAt,
            endAt: p.endAt,
            kind: p.kind,
            goalId: p.goalId,
            goalActionId: p.goalActionId,
            protectedKind: p.protectedKind,
            title: p.title,
            note: p.note,
            updatedAt: p.updatedAt,
            deletedAt: p.deletedAt,
            serverUpdatedAt: '2026-11-24T12:05:00.000Z',
          );
        };
        entriesRemote.onPut = (p) {
          log.add('push:entry:${p.id}');
          return RemoteTimeEntry(
            id: p.id,
            startedAt: p.startedAt,
            endedAt: p.endedAt,
            goalId: p.goalId,
            blockId: p.blockId,
            updatedAt: p.updatedAt,
            deletedAt: p.deletedAt,
            serverUpdatedAt: '2026-11-24T12:05:00.000Z',
          );
        };
        remote.onPull = (_) => log.add('pull:area');
        goalsRemote.onPull = (_) => log.add('pull:goal');
        actionsRemote.onPull = (_) => log.add('pull:action');
        blocksRemote.onPull = (_) => log.add('pull:block');
        entriesRemote.onPull = (_) => log.add('pull:entry');

        final area = await repo.create(name: 'Carrera', color: '#D4A373');
        final goal = await goalRepo.upsert(
          areaId: area.id,
          title: 'Ship Phase 2',
          metricCurrent: 0,
          metricTarget: 6,
          metricUnit: 'tasks',
          weeklyHoursTarget: 8,
        );
        final action = await actionRepo.upsert(
          goalId: goal.id,
          title: 'Sync',
          kind: GoalActionKind.task,
        );
        final block = await blockRepo.upsert(
          date: DateTime.utc(2026, 11, 28),
          startAt: DateTime.utc(2026, 11, 28, 9),
          endAt: DateTime.utc(2026, 11, 28, 10),
          kind: TimeBlockKind.goal,
          goalId: goal.id,
          goalActionId: action.id,
          title: 'Deep work',
        );
        final entry = await entryRepo.create(
          startedAt: DateTime.utc(2026, 11, 28, 9),
          endedAt: DateTime.utc(2026, 11, 28, 9, 45),
          goalId: goal.id,
          blockId: block.id,
        );

        // Re-enqueue in reverse order to prove SyncService enforces entity order.
        await db.delete(db.syncOutbox).go();
        for (final pair in [
          (DriftTimeEntryRepository.entityName, entry.id),
          (DriftTimeBlockRepository.entityName, block.id),
          (DriftGoalActionRepository.entityName, action.id),
          (DriftGoalRepository.entityName, goal.id),
          (DriftAreaRepository.entityName, area.id),
        ]) {
          await db.enqueueOutbox(
            entity: pair.$1,
            entityId: pair.$2,
            createdAt: now.toIso8601String(),
          );
        }

        await fullSync.syncAll();

        expect(log, [
          'push:area:${area.id}',
          'push:goal:${goal.id}',
          'push:action:${action.id}',
          'push:block:${block.id}',
          'push:entry:${entry.id}',
          'pull:area',
          'pull:goal',
          'pull:action',
          'pull:block',
          'pull:entry',
        ]);
        expect(await db.select(db.syncOutbox).get(), isEmpty);
      },
    );

    test(
      'stores and reuses separate cursors for time_blocks and time_entries',
      () async {
        remote.nextCursor = 'a-1';
        goalsRemote.nextCursor = 'g-1';
        actionsRemote.nextCursor = 'ga-1';
        blocksRemote.nextCursor = 'tb-1';
        entriesRemote.nextCursor = 'te-1';
        await fullSync.syncAll();

        blocksRemote.nextCursor = 'tb-2';
        entriesRemote.nextCursor = 'te-2';
        await fullSync.syncAll();

        expect(blocksRemote.pulledSince, [null, 'tb-1']);
        expect(entriesRemote.pulledSince, [null, 'te-1']);
      },
    );

    test('time_blocks pull applies last-edit-wins and soft-deletes', () async {
      final day = DateTime.utc(2026, 11, 28);
      final block = await blockRepo.upsert(
        date: day,
        startAt: DateTime.utc(2026, 11, 28, 9),
        endAt: DateTime.utc(2026, 11, 28, 10),
        kind: TimeBlockKind.protected,
        protectedKind: ProtectedBlockKind.rest,
        title: 'Local',
      );
      await fullSync.syncAll();

      final tie = now.toIso8601String();
      blocksRemote.pullResponseBlocks = [
        RemoteTimeBlock(
          id: block.id,
          date: '2026-11-28',
          startAt: '2026-11-28T09:00:00.000Z',
          endAt: '2026-11-28T10:00:00.000Z',
          kind: 'protected',
          goalId: null,
          goalActionId: null,
          protectedKind: 'rest',
          title: 'Server tie',
          note: null,
          updatedAt: tie,
          deletedAt: null,
          serverUpdatedAt: '2026-11-28T12:10:00.000Z',
        ),
      ];
      await fullSync.syncAll();
      expect((await blockRepo.watchByDate(day).first).single.title, 'Local');

      final newer = now.add(const Duration(minutes: 5)).toIso8601String();
      blocksRemote.pullResponseBlocks = [
        RemoteTimeBlock(
          id: block.id,
          date: '2026-11-28',
          startAt: '2026-11-28T09:00:00.000Z',
          endAt: '2026-11-28T10:00:00.000Z',
          kind: 'protected',
          goalId: null,
          goalActionId: null,
          protectedKind: 'rest',
          title: 'Local',
          note: null,
          updatedAt: newer,
          deletedAt: newer,
          serverUpdatedAt: '2026-11-28T12:15:00.000Z',
        ),
      ];
      await fullSync.syncAll();
      expect(await blockRepo.watchByDate(day).first, isEmpty);
    });

    test(
      'time_entries pull inserts new entries, applies tombstones, and preserves immutability',
      () async {
        final local = await entryRepo.create(
          startedAt: DateTime.utc(2026, 11, 28, 9),
          endedAt: DateTime.utc(2026, 11, 28, 9, 30),
        );
        await fullSync.syncAll();

        // Pull a brand new remote entry + a tombstone for the local entry.
        entriesRemote.pullResponseEntries = [
          const RemoteTimeEntry(
            id: 'remote-entry-1',
            startedAt: '2026-11-28T10:00:00.000Z',
            endedAt: '2026-11-28T10:45:00.000Z',
            goalId: null,
            blockId: null,
            updatedAt: '2026-11-28T10:45:00.000Z',
            deletedAt: null,
            serverUpdatedAt: '2026-11-28T10:46:00.000Z',
          ),
          RemoteTimeEntry(
            id: local.id,
            startedAt: '2026-11-28T09:00:00.000Z',
            endedAt: '2026-11-28T09:30:00.000Z',
            goalId: null,
            blockId: null,
            updatedAt: now.toIso8601String(),
            deletedAt: now.toIso8601String(),
            serverUpdatedAt: '2026-11-28T12:10:00.000Z',
          ),
        ];
        await fullSync.syncAll();

        final active = await entryRepo.watchAll().first;
        expect(active.map((e) => e.id), ['remote-entry-1']);

        // A stale active remote copy must never un-delete a locally deleted entry.
        entriesRemote.pullResponseEntries = [
          RemoteTimeEntry(
            id: local.id,
            startedAt: '2026-11-28T09:00:00.000Z',
            endedAt: '2026-11-28T09:30:00.000Z',
            goalId: null,
            blockId: null,
            updatedAt: now.add(const Duration(minutes: 10)).toIso8601String(),
            deletedAt: null,
            serverUpdatedAt: '2026-11-28T12:20:00.000Z',
          ),
        ];
        await fullSync.syncAll();
        expect((await entryRepo.watchAll().first).map((e) => e.id), [
          'remote-entry-1',
        ]);
      },
    );

    test(
      'time_blocks pull reschedules local notifications on remote create, edit, and delete (S5)',
      () async {
        final notifClient = FakeLocalNotificationClient();
        final scheduler = BlockNotificationScheduler(
          db,
          notifClient,
          clock: () => now,
        );
        final syncWithNotifs = SyncService(
          db,
          remote,
          goalsRemote: goalsRemote,
          goalActionsRemote: actionsRemote,
          timeBlocksRemote: blocksRemote,
          timeEntriesRemote: entriesRemote,
          onTimeBlocksPulled: scheduler.rescheduleAll,
        );

        final tFuture = now.add(const Duration(hours: 2)).toIso8601String();
        final tFutureEnd = now.add(const Duration(hours: 3)).toIso8601String();
        blocksRemote.pullResponseBlocks = [
          RemoteTimeBlock(
            id: 'remote-block-1',
            date: '2026-11-24',
            startAt: tFuture,
            endAt: tFutureEnd,
            kind: 'protected',
            goalId: null,
            goalActionId: null,
            protectedKind: 'rest',
            title: 'Descanso remoto',
            note: null,
            updatedAt: now.toIso8601String(),
            deletedAt: null,
            serverUpdatedAt: '2026-11-24T12:05:00.000Z',
          ),
        ];

        await syncWithNotifs.syncAll();
        expect(notifClient.scheduled.values, hasLength(1));
        expect(notifClient.scheduled.values.single.title, 'Descanso remoto');

        // Remote soft-delete cancels the notification on pull.
        final delAt = now.add(const Duration(minutes: 5)).toIso8601String();
        blocksRemote.pullResponseBlocks = [
          RemoteTimeBlock(
            id: 'remote-block-1',
            date: '2026-11-24',
            startAt: tFuture,
            endAt: tFutureEnd,
            kind: 'protected',
            goalId: null,
            goalActionId: null,
            protectedKind: 'rest',
            title: 'Descanso remoto',
            note: null,
            updatedAt: delAt,
            deletedAt: delAt,
            serverUpdatedAt: '2026-11-24T12:10:00.000Z',
          ),
        ];

        await syncWithNotifs.syncAll();
        expect(notifClient.scheduled, isEmpty);
      },
    );
  });

  group('Phase 3 sync (habits and habit_checks, S6, S7)', () {
    late DriftGoalRepository goalRepo;
    late DriftHabitRepository habitRepo;
    late DriftHabitCheckRepository checkRepo;
    late FakeGoalsRemote goalsRemote;
    late FakeHabitsRemote habitsRemote;
    late FakeHabitChecksRemote checksRemote;
    late SyncService fullSync;
    int seq = 0;

    setUp(() {
      seq = 0;
      goalRepo = DriftGoalRepository(
        db,
        clock: () => now,
        idGenerator: () => 'goal-${++seq}',
      );
      habitRepo = DriftHabitRepository(
        db,
        clock: () => now,
        idGenerator: () => 'habit-${++seq}',
      );
      checkRepo = DriftHabitCheckRepository(
        db,
        clock: () => now,
        idGenerator: () => 'check-${++seq}',
      );
      goalsRemote = FakeGoalsRemote();
      habitsRemote = FakeHabitsRemote();
      checksRemote = FakeHabitChecksRemote();
      fullSync = SyncService(
        db,
        remote,
        goalsRemote: goalsRemote,
        habitsRemote: habitsRemote,
        habitChecksRemote: checksRemote,
      );
    });

    test(
      'pushes in dependency order goals -> habits -> habit_checks and stores separate cursors (S6)',
      () async {
        final log = <String>[];
        goalsRemote.onPut = (p) {
          log.add('goal:${p.id}');
          return RemoteGoal(
            id: p.id,
            areaId: p.areaId,
            title: p.title,
            why: p.why,
            targetDate: p.targetDate,
            metricCurrent: p.metricCurrent,
            metricTarget: p.metricTarget,
            metricUnit: p.metricUnit,
            weeklyHoursTarget: p.weeklyHoursTarget,
            status: p.status,
            updatedAt: p.updatedAt,
            deletedAt: p.deletedAt,
            serverUpdatedAt: '2026-11-24T12:05:00.000Z',
          );
        };
        habitsRemote.onPut = (p) {
          log.add('habit:${p.id}');
          return RemoteHabit(
            id: p.id,
            goalId: p.goalId,
            title: p.title,
            frequencyPerWeek: p.frequencyPerWeek,
            reminderTime: p.reminderTime,
            status: p.status,
            updatedAt: p.updatedAt,
            deletedAt: p.deletedAt,
            serverUpdatedAt: '2026-11-24T12:05:00.000Z',
          );
        };
        checksRemote.onPut = (p) {
          log.add('check:${p.id}');
          return RemoteHabitCheck(
            id: p.id,
            habitId: p.habitId,
            date: p.date,
            updatedAt: p.updatedAt,
            deletedAt: p.deletedAt,
            serverUpdatedAt: '2026-11-24T12:05:00.000Z',
          );
        };

        // Enqueue check, then habit, then goal to prove SyncService orders by entity.
        final check = await checkRepo.checkIn(
          habitId: 'habit-2',
          date: DateTime.utc(2026, 11, 24),
        );
        final habit = await habitRepo.upsert(
          goalId: 'goal-3',
          title: 'Leer 20 min',
          frequencyPerWeek: 5,
          reminderTime: '21:00',
        );
        final goal = await goalRepo.upsert(
          areaId: 'area-1',
          title: 'Leer 12 libros',
          weeklyHoursTarget: 4,
        );

        habitsRemote.nextCursor = 'habit-c1';
        checksRemote.nextCursor = 'check-c1';
        await fullSync.syncAll();

        expect(log, [
          'goal:${goal.id}',
          'habit:${habit.id}',
          'check:${check.id}',
        ]);
        expect(await db.select(db.syncOutbox).get(), isEmpty);

        await fullSync.syncAll();
        expect(habitsRemote.pulledSince, [null, 'habit-c1']);
        expect(checksRemote.pulledSince, [null, 'check-c1']);
      },
    );

    test(
      'pull follows last-edit-wins conflict rule for habits and habit_checks (S6)',
      () async {
        final goal = await goalRepo.upsert(
          areaId: 'area-1',
          title: 'Salud',
          weeklyHoursTarget: 3,
        );
        final hNewer = await habitRepo.upsert(
          goalId: goal.id,
          title: 'Local old',
          frequencyPerWeek: 3,
        );
        final hTie = await habitRepo.upsert(
          goalId: goal.id,
          title: 'Local tie',
          frequencyPerWeek: 4,
        );
        final check = await checkRepo.checkIn(
          habitId: hNewer.id,
          date: DateTime.utc(2026, 11, 24),
        );
        await fullSync.syncAll();

        final tNewer = now.add(const Duration(minutes: 5)).toIso8601String();
        final tTie = now.toIso8601String();
        habitsRemote.pullResponseHabits = [
          RemoteHabit(
            id: hNewer.id,
            goalId: goal.id,
            title: 'Server newer',
            frequencyPerWeek: 6,
            reminderTime: '08:30',
            status: 'paused',
            updatedAt: tNewer,
            deletedAt: null,
            serverUpdatedAt: '2026-11-24T13:00:00.000Z',
          ),
          RemoteHabit(
            id: hTie.id,
            goalId: goal.id,
            title: 'Server tie',
            frequencyPerWeek: 1,
            reminderTime: null,
            status: 'paused',
            updatedAt: tTie,
            deletedAt: null,
            serverUpdatedAt: '2026-11-24T13:00:01.000Z',
          ),
        ];
        checksRemote.pullResponseChecks = [
          RemoteHabitCheck(
            id: check.id,
            habitId: hNewer.id,
            date: '2026-11-24',
            updatedAt: tNewer,
            deletedAt: tNewer,
            serverUpdatedAt: '2026-11-24T13:00:02.000Z',
          ),
        ];

        await fullSync.syncAll();

        final habits = await habitRepo.watchByGoal(goal.id).first;
        final byId = {for (final h in habits) h.id: h};
        expect(byId[hNewer.id]!.title, 'Server newer');
        expect(byId[hNewer.id]!.frequencyPerWeek, 6);
        expect(byId[hNewer.id]!.reminderTime, '08:30');
        expect(byId[hNewer.id]!.status, HabitStatus.paused);
        expect(byId[hTie.id]!.title, 'Local tie');
        expect(byId[hTie.id]!.status, HabitStatus.active);

        expect(await checkRepo.watchByHabit(hNewer.id).first, isEmpty);
      },
    );

    test(
      'soft-deleted goal from pull hides its habits locally while preserving habit rows (S7)',
      () async {
        final goal = await goalRepo.upsert(
          areaId: 'area-1',
          title: 'Carrera',
          weeklyHoursTarget: 6,
        );
        final habit = await habitRepo.upsert(
          goalId: goal.id,
          title: 'Practicar algoritmos',
          frequencyPerWeek: 4,
        );
        await fullSync.syncAll();

        final deleteAt = now.add(const Duration(minutes: 5)).toIso8601String();
        goalsRemote.pullResponseGoals = [
          RemoteGoal(
            id: goal.id,
            areaId: 'area-1',
            title: 'Carrera',
            why: null,
            targetDate: null,
            metricCurrent: null,
            metricTarget: null,
            metricUnit: null,
            weeklyHoursTarget: 6,
            status: 'active',
            updatedAt: deleteAt,
            deletedAt: deleteAt,
            serverUpdatedAt: '2026-11-24T13:00:00.000Z',
          ),
        ];

        await fullSync.syncAll();

        expect(await habitRepo.watchByGoal(goal.id).first, isEmpty);
        final row = await (db.select(
          db.habits,
        )..where((t) => t.id.equals(habit.id))).getSingle();
        expect(row.deletedAt, isNull);
        expect(await db.select(db.syncOutbox).get(), isEmpty);
      },
    );

    test(
      'pull replaces stale local check-in when server has canonical id for same habit and date (S3, S6)',
      () async {
        final localCheck = await checkRepo.checkIn(
          habitId: 'habit-1',
          date: DateTime.utc(2026, 11, 24),
        );
        // Server rejects local duplicate id with 409; SyncService drops outbox entry.
        checksRemote.putError = const SyncClientException(409);
        checksRemote.pullResponseChecks = [
          RemoteHabitCheck(
            id: 'canonical-server-check',
            habitId: 'habit-1',
            date: '2026-11-24',
            updatedAt: now.add(const Duration(minutes: 1)).toIso8601String(),
            deletedAt: null,
            serverUpdatedAt: '2026-11-24T12:10:00.000Z',
          ),
        ];

        await fullSync.syncAll();

        final checks = await checkRepo.watchByHabit('habit-1').first;
        expect(checks, hasLength(1));
        expect(checks.single.id, 'canonical-server-check');
        expect(checks.single.id, isNot(localCheck.id));
      },
    );
  });

  group('Phase 4 sync (weekly_reviews, S2)', () {
    late DriftWeeklyReviewRepository reviewRepo;
    late FakeWeeklyReviewsRemote reviewsRemote;
    late SyncService reviewSync;
    final monday = DateTime.utc(2026, 12, 7);
    const areas = [
      NeglectedArea(areaId: 'area-1', reason: NeglectReason.forgot),
    ];

    RemoteWeeklyReview remoteReview({
      String id = 'review-remote',
      String weekStart = '2026-12-07',
      String updatedAt = '2026-12-13T21:00:00.000Z',
      String? deletedAt,
      String? lesson = 'Del servidor',
    }) => RemoteWeeklyReview(
      id: id,
      weekStart: weekStart,
      neglectedAreas: const [
        NeglectedArea(areaId: 'area-2', reason: NeglectReason.other),
      ],
      lesson: lesson,
      updatedAt: updatedAt,
      deletedAt: deletedAt,
      serverUpdatedAt: '2026-12-13T21:00:05.000Z',
    );

    setUp(() {
      now = DateTime.utc(2026, 12, 13, 20);
      reviewRepo = DriftWeeklyReviewRepository(
        db,
        clock: () => now,
        idGenerator: () => 'review-${++idSeq}',
      );
      reviewsRemote = FakeWeeklyReviewsRemote();
      reviewSync = SyncService(db, remote, weeklyReviewsRemote: reviewsRemote);
    });

    test(
      'creates: pushes the exact wire payload and stores server marks',
      () async {
        final review = await reviewRepo.upsert(
          weekStart: monday,
          neglectedAreas: areas,
          lesson: 'Agendar llamadas',
        );
        reviewsRemote.nextCursor = 'review-c1';
        await reviewSync.syncAll();

        final payload = reviewsRemote.pushed.single;
        expect(payload.id, review.id);
        expect(payload.toJson(), {
          'week_start': '2026-12-07',
          'neglected_areas': [
            {'area_id': 'area-1', 'reason': 'forgot'},
          ],
          'lesson': 'Agendar llamadas',
          'updated_at': now.toIso8601String(),
          'deleted_at': null,
        });
        expect(await db.select(db.syncOutbox).get(), isEmpty);
        final row = (await db.select(db.weeklyReviews).get()).single;
        expect(row.serverUpdatedAt, '2026-12-09T12:05:00.000Z');

        await reviewSync.syncAll();
        expect(reviewsRemote.pulledSince, [null, 'review-c1']);
      },
    );

    test('edits: pushes the new content for the same id', () async {
      final created = await reviewRepo.upsert(
        weekStart: monday,
        neglectedAreas: areas,
      );
      await reviewSync.syncAll();

      now = now.add(const Duration(hours: 2));
      await reviewRepo.upsert(
        weekStart: monday,
        neglectedAreas: const [],
        lesson: 'Editada',
      );
      await reviewSync.syncAll();

      expect(reviewsRemote.pushed, hasLength(2));
      final second = reviewsRemote.pushed.last;
      expect(second.id, created.id);
      expect(second.lesson, 'Editada');
      expect(second.neglectedAreas, isEmpty);
      expect(await db.select(db.syncOutbox).get(), isEmpty);
    });

    test('deletes: pushes deleted_at and keeps the row soft-deleted', () async {
      final created = await reviewRepo.upsert(
        weekStart: monday,
        neglectedAreas: areas,
      );
      await reviewSync.syncAll();

      now = now.add(const Duration(hours: 1));
      await reviewRepo.delete(created.id);
      await reviewSync.syncAll();

      expect(reviewsRemote.pushed.last.deletedAt, now.toIso8601String());
      final row = (await db.select(db.weeklyReviews).get()).single;
      expect(row.deletedAt, now.toIso8601String());
      expect(await reviewRepo.watchAll().first, isEmpty);
      expect(await db.select(db.syncOutbox).get(), isEmpty);
    });

    test(
      'redoing a deleted week pushes the same id with deleted_at null',
      () async {
        final created = await reviewRepo.upsert(
          weekStart: monday,
          neglectedAreas: areas,
        );
        await reviewRepo.delete(created.id);
        await reviewSync.syncAll();

        now = now.add(const Duration(days: 1));
        await reviewRepo.upsert(weekStart: monday, neglectedAreas: areas);
        await reviewSync.syncAll();

        final last = reviewsRemote.pushed.last;
        expect(last.id, created.id);
        expect(last.deletedAt, isNull);
        expect((await reviewRepo.watchAll().first).single.id, created.id);
      },
    );

    test(
      '409: drops the outbox entry and the pulled server review replaces the local one',
      () async {
        final local = await reviewRepo.upsert(
          weekStart: monday,
          neglectedAreas: areas,
          lesson: 'Local',
        );
        reviewsRemote.putError = const SyncClientException(409);
        reviewsRemote.pullResponseReviews = [remoteReview()];
        await reviewSync.syncAll();

        expect(await db.select(db.syncOutbox).get(), isEmpty);
        final rows = await db.select(db.weeklyReviews).get();
        expect(rows.single.id, 'review-remote');
        expect(rows.single.id, isNot(local.id));
        expect(rows.single.lesson, 'Del servidor');
        expect(rows.single.serverUpdatedAt, '2026-12-13T21:00:05.000Z');
      },
    );

    test(
      '409 with no server copy yet keeps the local row for a later pull',
      () async {
        await reviewRepo.upsert(weekStart: monday, neglectedAreas: areas);
        reviewsRemote.putError = const SyncClientException(409);
        await reviewSync.syncAll();

        expect(await db.select(db.syncOutbox).get(), isEmpty);
        expect(await db.select(db.weeklyReviews).get(), hasLength(1));
      },
    );

    test(
      'pull inserts new reviews and soft-deleted ones with the cursor',
      () async {
        reviewsRemote.pullResponseReviews = [
          remoteReview(id: 'r-a'),
          remoteReview(
            id: 'r-b',
            weekStart: '2026-12-14',
            deletedAt: '2026-12-15T10:00:00.000Z',
          ),
        ];
        reviewsRemote.nextCursor = 'review-c2';
        await reviewSync.syncAll();

        expect(await db.select(db.weeklyReviews).get(), hasLength(2));
        expect((await reviewRepo.watchAll().first).single.id, 'r-a');
        final cursor = (await (db.select(
          db.syncCursors,
        )..where((t) => t.entity.equals('weekly_review'))).getSingle()).cursor;
        expect(cursor, 'review-c2');
      },
    );

    test(
      'a network error on push keeps the pending review and skips the pull',
      () async {
        final local = await reviewRepo.upsert(
          weekStart: monday,
          neglectedAreas: areas,
          lesson: 'Pendiente',
        );
        reviewsRemote.putError = const SyncNetworkException();
        reviewsRemote.pullResponseReviews = [
          remoteReview(id: local.id, lesson: 'Remota'),
        ];
        await reviewSync.syncAll();

        // A network error stops the run before pulling and keeps the outbox.
        expect(
          (await db.select(db.weeklyReviews).get()).single.lesson,
          'Pendiente',
        );
        expect(await db.select(db.syncOutbox).get(), hasLength(1));
      },
    );

    test(
      'pull applies last-edit-wins: older remote loses, newer wins',
      () async {
        final local = await reviewRepo.upsert(
          weekStart: monday,
          neglectedAreas: areas,
          lesson: 'Local',
        );
        await reviewSync.syncAll();

        reviewsRemote.pullResponseReviews = [
          remoteReview(
            id: local.id,
            updatedAt: '2026-12-13T19:00:00.000Z',
            lesson: 'Vieja',
          ),
        ];
        await reviewSync.syncAll();
        expect(
          (await db.select(db.weeklyReviews).get()).single.lesson,
          'Local',
        );

        reviewsRemote.pullResponseReviews = [
          remoteReview(id: local.id, lesson: 'Nueva'),
        ];
        await reviewSync.syncAll();
        expect(
          (await db.select(db.weeklyReviews).get()).single.lesson,
          'Nueva',
        );
      },
    );
  });
}
