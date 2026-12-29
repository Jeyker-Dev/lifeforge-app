import 'dart:io';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeforge/core/db/app_database.dart';

class _V1Database extends GeneratedDatabase {
  _V1Database(super.e);

  @override
  int get schemaVersion => 1;

  @override
  List<TableInfo<Table, dynamic>> get allTables => const [];

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await customStatement('''
        CREATE TABLE areas (
          id TEXT NOT NULL PRIMARY KEY,
          name TEXT NOT NULL,
          color TEXT NOT NULL,
          position INTEGER NOT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT NULL,
          server_updated_at TEXT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE sync_outbox (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          entity TEXT NOT NULL,
          entity_id TEXT NOT NULL,
          created_at TEXT NOT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE sync_cursors (
          entity TEXT NOT NULL PRIMARY KEY,
          cursor TEXT NOT NULL
        )
      ''');
    },
  );
}

class _V2Database extends GeneratedDatabase {
  _V2Database(super.e);

  @override
  int get schemaVersion => 2;

  @override
  List<TableInfo<Table, dynamic>> get allTables => const [];

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await customStatement('''
        CREATE TABLE areas (
          id TEXT NOT NULL PRIMARY KEY,
          name TEXT NOT NULL,
          color TEXT NOT NULL,
          position INTEGER NOT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT NULL,
          server_updated_at TEXT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE goals (
          id TEXT NOT NULL PRIMARY KEY,
          area_id TEXT NOT NULL,
          title TEXT NOT NULL,
          why TEXT NULL,
          target_date TEXT NULL,
          metric_current REAL NOT NULL,
          metric_target REAL NOT NULL,
          metric_unit TEXT NOT NULL,
          weekly_hours_target REAL NOT NULL,
          status TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT NULL,
          server_updated_at TEXT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE goal_actions (
          id TEXT NOT NULL PRIMARY KEY,
          goal_id TEXT NOT NULL,
          title TEXT NOT NULL,
          kind TEXT NOT NULL,
          done INTEGER NOT NULL,
          position INTEGER NOT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT NULL,
          server_updated_at TEXT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE sync_outbox (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          entity TEXT NOT NULL,
          entity_id TEXT NOT NULL,
          created_at TEXT NOT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE sync_cursors (
          entity TEXT NOT NULL PRIMARY KEY,
          cursor TEXT NOT NULL
        )
      ''');
    },
  );
}

void main() {
  test(
    'migrating from schema v1 preserves areas and creates goals, goal_actions, time_blocks and time_entries',
    () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'lifeforge_migration_v1_',
      );
      addTearDown(() => tempDir.delete(recursive: true));
      final dbFile = File('${tempDir.path}/lifeforge.sqlite');

      final v1 = _V1Database(NativeDatabase(dbFile));
      await v1.customInsert(
        '''
        INSERT INTO areas (id, name, color, position, updated_at, deleted_at, server_updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?)
        ''',
        variables: [
          Variable.withString('area-1'),
          Variable.withString('Carrera'),
          Variable.withString('#D4A373'),
          Variable.withInt(0),
          Variable.withString('2026-11-24T12:00:00.000Z'),
          const Variable<String>(null),
          Variable.withString('2026-11-24T12:00:01.000Z'),
        ],
      );
      await v1.customInsert(
        'INSERT INTO sync_cursors (entity, cursor) VALUES (?, ?)',
        variables: [
          Variable.withString('area'),
          Variable.withString('cursor-v1'),
        ],
      );
      await v1.close();

      final db = AppDatabase(NativeDatabase(dbFile));
      addTearDown(db.close);

      final areas = await db.select(db.areas).get();
      expect(areas, hasLength(1));
      expect(areas.single.id, 'area-1');
      expect(areas.single.name, 'Carrera');
      expect(areas.single.color, '#D4A373');
      expect(areas.single.position, 0);
      expect(areas.single.serverUpdatedAt, '2026-11-24T12:00:01.000Z');

      final cursors = await db.select(db.syncCursors).get();
      expect(cursors.single.entity, 'area');
      expect(cursors.single.cursor, 'cursor-v1');

      await db
          .into(db.goals)
          .insert(
            GoalsCompanion.insert(
              id: 'goal-1',
              areaId: 'area-1',
              title: 'Conseguir trabajo',
              metricCurrent: const Value(3),
              metricTarget: const Value(10),
              metricUnit: const Value('entrevistas'),
              weeklyHoursTarget: 8,
              status: 'active',
              updatedAt: '2026-11-25T12:00:00.000Z',
            ),
          );
      await db
          .into(db.goalActions)
          .insert(
            GoalActionsCompanion.insert(
              id: 'action-1',
              goalId: 'goal-1',
              title: 'Actualizar CV',
              kind: 'task',
              done: false,
              position: 0,
              updatedAt: '2026-11-25T12:00:00.000Z',
            ),
          );
      await db
          .into(db.timeBlocks)
          .insert(
            TimeBlocksCompanion.insert(
              id: 'block-1',
              date: '2026-11-28',
              startAt: '2026-11-28T09:00:00.000Z',
              endAt: '2026-11-28T10:00:00.000Z',
              kind: 'goal',
              goalId: const Value('goal-1'),
              title: 'Deep work',
              updatedAt: '2026-11-28T08:00:00.000Z',
            ),
          );
      await db
          .into(db.timeEntries)
          .insert(
            TimeEntriesCompanion.insert(
              id: 'entry-1',
              startedAt: '2026-11-28T09:00:00.000Z',
              endedAt: '2026-11-28T09:45:00.000Z',
              goalId: const Value('goal-1'),
              blockId: const Value('block-1'),
              updatedAt: '2026-11-28T09:45:00.000Z',
            ),
          );

      expect(await db.select(db.goals).get(), hasLength(1));
      expect(await db.select(db.goalActions).get(), hasLength(1));
      expect(await db.select(db.timeBlocks).get(), hasLength(1));
      expect(await db.select(db.timeEntries).get(), hasLength(1));
    },
  );

  test(
    'migrating from schema v2 to v3 preserves existing data and creates time_blocks and time_entries',
    () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'lifeforge_migration_v2_',
      );
      addTearDown(() => tempDir.delete(recursive: true));
      final dbFile = File('${tempDir.path}/lifeforge.sqlite');

      final v2 = _V2Database(NativeDatabase(dbFile));
      await v2.customInsert(
        '''
        INSERT INTO areas (id, name, color, position, updated_at, deleted_at, server_updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?)
        ''',
        variables: [
          Variable.withString('area-1'),
          Variable.withString('Carrera'),
          Variable.withString('#D4A373'),
          Variable.withInt(0),
          Variable.withString('2026-11-24T12:00:00.000Z'),
          const Variable<String>(null),
          Variable.withString('2026-11-24T12:00:01.000Z'),
        ],
      );
      await v2.customInsert(
        '''
        INSERT INTO goals (id, area_id, title, why, target_date, metric_current, metric_target, metric_unit, weekly_hours_target, status, updated_at, deleted_at, server_updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''',
        variables: [
          Variable.withString('goal-1'),
          Variable.withString('area-1'),
          Variable.withString('Ship Phase 2'),
          const Variable<String>(null),
          const Variable<String>(null),
          Variable.withReal(1),
          Variable.withReal(6),
          Variable.withString('tasks'),
          Variable.withReal(8),
          Variable.withString('active'),
          Variable.withString('2026-11-25T12:00:00.000Z'),
          const Variable<String>(null),
          Variable.withString('2026-11-25T12:00:01.000Z'),
        ],
      );
      await v2.customInsert(
        '''
        INSERT INTO goal_actions (id, goal_id, title, kind, done, position, updated_at, deleted_at, server_updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''',
        variables: [
          Variable.withString('action-1'),
          Variable.withString('goal-1'),
          Variable.withString('Sync tables'),
          Variable.withString('task'),
          Variable.withInt(0),
          Variable.withInt(0),
          Variable.withString('2026-11-25T12:00:00.000Z'),
          const Variable<String>(null),
          Variable.withString('2026-11-25T12:00:01.000Z'),
        ],
      );
      await v2.customInsert(
        'INSERT INTO sync_cursors (entity, cursor) VALUES (?, ?)',
        variables: [
          Variable.withString('goal'),
          Variable.withString('cursor-goal-v2'),
        ],
      );
      await v2.close();

      final db = AppDatabase(NativeDatabase(dbFile));
      addTearDown(db.close);

      expect((await db.select(db.areas).get()).single.id, 'area-1');
      expect((await db.select(db.goals).get()).single.id, 'goal-1');
      expect((await db.select(db.goalActions).get()).single.id, 'action-1');
      expect(
        (await db.select(db.syncCursors).get()).single.cursor,
        'cursor-goal-v2',
      );

      await db
          .into(db.timeBlocks)
          .insert(
            TimeBlocksCompanion.insert(
              id: 'block-1',
              date: '2026-11-28',
              startAt: '2026-11-28T09:00:00.000Z',
              endAt: '2026-11-28T10:00:00.000Z',
              kind: 'protected',
              protectedKind: const Value('rest'),
              title: 'Break',
              note: const Value('Short walk'),
              updatedAt: '2026-11-28T08:00:00.000Z',
            ),
          );
      await db
          .into(db.timeEntries)
          .insert(
            TimeEntriesCompanion.insert(
              id: 'entry-1',
              startedAt: '2026-11-28T10:00:00.000Z',
              endedAt: '2026-11-28T11:00:00.000Z',
              goalId: const Value('goal-1'),
              updatedAt: '2026-11-28T11:00:00.000Z',
            ),
          );

      final block = (await db.select(db.timeBlocks).get()).single;
      expect(block.id, 'block-1');
      expect(block.protectedKind, 'rest');
      expect(block.note, 'Short walk');

      final entry = (await db.select(db.timeEntries).get()).single;
      expect(entry.id, 'entry-1');
      expect(entry.goalId, 'goal-1');
      expect(entry.blockId, isNull);
    },
  );

  test(
    'migrating from schema v3 to v4 preserves existing data and creates running_timers empty',
    () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'lifeforge_migration_v3_',
      );
      addTearDown(() => tempDir.delete(recursive: true));
      final dbFile = File('${tempDir.path}/lifeforge.sqlite');

      final v3 = _V3Database(NativeDatabase(dbFile));
      await v3.customInsert(
        '''
        INSERT INTO areas (id, name, color, position, updated_at, deleted_at, server_updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?)
        ''',
        variables: [
          Variable.withString('area-1'),
          Variable.withString('Carrera'),
          Variable.withString('#D4A373'),
          Variable.withInt(0),
          Variable.withString('2026-11-24T12:00:00.000Z'),
          const Variable<String>(null),
          Variable.withString('2026-11-24T12:00:01.000Z'),
        ],
      );
      await v3.customInsert(
        '''
        INSERT INTO goals (id, area_id, title, why, target_date, metric_current, metric_target, metric_unit, weekly_hours_target, status, updated_at, deleted_at, server_updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''',
        variables: [
          Variable.withString('goal-1'),
          Variable.withString('area-1'),
          Variable.withString('Ship Phase 2'),
          const Variable<String>(null),
          const Variable<String>(null),
          Variable.withReal(1),
          Variable.withReal(6),
          Variable.withString('tasks'),
          Variable.withReal(8),
          Variable.withString('active'),
          Variable.withString('2026-11-25T12:00:00.000Z'),
          const Variable<String>(null),
          Variable.withString('2026-11-25T12:00:01.000Z'),
        ],
      );
      await v3.customInsert(
        '''
        INSERT INTO goal_actions (id, goal_id, title, kind, done, position, updated_at, deleted_at, server_updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''',
        variables: [
          Variable.withString('action-1'),
          Variable.withString('goal-1'),
          Variable.withString('Sync tables'),
          Variable.withString('task'),
          Variable.withInt(0),
          Variable.withInt(0),
          Variable.withString('2026-11-25T12:00:00.000Z'),
          const Variable<String>(null),
          Variable.withString('2026-11-25T12:00:01.000Z'),
        ],
      );
      await v3.customInsert(
        '''
        INSERT INTO time_blocks (id, date, start_at, end_at, kind, goal_id, goal_action_id, protected_kind, title, note, updated_at, deleted_at, server_updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''',
        variables: [
          Variable.withString('block-1'),
          Variable.withString('2026-11-28'),
          Variable.withString('2026-11-28T09:00:00.000Z'),
          Variable.withString('2026-11-28T10:00:00.000Z'),
          Variable.withString('goal'),
          Variable.withString('goal-1'),
          Variable.withString('action-1'),
          const Variable<String>(null),
          Variable.withString('Deep work'),
          const Variable<String>(null),
          Variable.withString('2026-11-28T08:00:00.000Z'),
          const Variable<String>(null),
          const Variable<String>(null),
        ],
      );
      await v3.customInsert(
        '''
        INSERT INTO time_entries (id, started_at, ended_at, goal_id, block_id, updated_at, deleted_at, server_updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        ''',
        variables: [
          Variable.withString('entry-1'),
          Variable.withString('2026-11-28T09:00:00.000Z'),
          Variable.withString('2026-11-28T09:45:00.000Z'),
          Variable.withString('goal-1'),
          Variable.withString('block-1'),
          Variable.withString('2026-11-28T09:45:00.000Z'),
          const Variable<String>(null),
          const Variable<String>(null),
        ],
      );
      await v3.customInsert(
        'INSERT INTO sync_cursors (entity, cursor) VALUES (?, ?)',
        variables: [
          Variable.withString('time_entry'),
          Variable.withString('cursor-entry-v3'),
        ],
      );
      await v3.close();

      final db = AppDatabase(NativeDatabase(dbFile));
      addTearDown(db.close);

      expect((await db.select(db.areas).get()).single.id, 'area-1');
      expect((await db.select(db.goals).get()).single.id, 'goal-1');
      expect((await db.select(db.goalActions).get()).single.id, 'action-1');
      expect((await db.select(db.timeBlocks).get()).single.id, 'block-1');
      expect((await db.select(db.timeEntries).get()).single.id, 'entry-1');
      expect(
        (await db.select(db.syncCursors).get()).single.cursor,
        'cursor-entry-v3',
      );
      expect(await db.select(db.runningTimers).get(), isEmpty);
    },
  );

  test(
    'migrating from schema v4 to v5 makes goal metric columns nullable and preserves existing rows',
    () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'lifeforge_migration_v4_',
      );
      addTearDown(() => tempDir.delete(recursive: true));
      final dbFile = File('${tempDir.path}/lifeforge.sqlite');

      final v4 = _V4Database(NativeDatabase(dbFile));
      await v4.customInsert(
        '''
        INSERT INTO areas (id, name, color, position, updated_at, deleted_at, server_updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?)
        ''',
        variables: [
          Variable.withString('area-1'),
          Variable.withString('Carrera'),
          Variable.withString('#D4A373'),
          Variable.withInt(0),
          Variable.withString('2026-11-24T12:00:00.000Z'),
          const Variable<String>(null),
          Variable.withString('2026-11-24T12:00:01.000Z'),
        ],
      );
      await v4.customInsert(
        '''
        INSERT INTO goals (id, area_id, title, why, target_date, metric_current, metric_target, metric_unit, weekly_hours_target, status, updated_at, deleted_at, server_updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''',
        variables: [
          Variable.withString('goal-1'),
          Variable.withString('area-1'),
          Variable.withString('Conseguir trabajo'),
          Variable.withString('Crecer profesionalmente'),
          Variable.withString('2027-03-01'),
          Variable.withReal(3),
          Variable.withReal(10),
          Variable.withString('entrevistas'),
          Variable.withReal(6),
          Variable.withString('active'),
          Variable.withString('2026-11-25T12:00:00.000Z'),
          const Variable<String>(null),
          Variable.withString('2026-11-25T12:00:01.000Z'),
        ],
      );
      await v4.customInsert(
        'INSERT INTO sync_cursors (entity, cursor) VALUES (?, ?)',
        variables: [
          Variable.withString('goal'),
          Variable.withString('cursor-goal-v4'),
        ],
      );
      await v4.close();

      final db = AppDatabase(NativeDatabase(dbFile));
      addTearDown(db.close);

      expect(db.schemaVersion, greaterThanOrEqualTo(5));

      final existingGoal = (await db.select(db.goals).get()).single;
      expect(existingGoal.id, 'goal-1');
      expect(existingGoal.areaId, 'area-1');
      expect(existingGoal.title, 'Conseguir trabajo');
      expect(existingGoal.why, 'Crecer profesionalmente');
      expect(existingGoal.targetDate, '2027-03-01');
      expect(existingGoal.metricCurrent, 3);
      expect(existingGoal.metricTarget, 10);
      expect(existingGoal.metricUnit, 'entrevistas');
      expect(existingGoal.weeklyHoursTarget, 6);
      expect(existingGoal.status, 'active');
      expect(existingGoal.updatedAt, '2026-11-25T12:00:00.000Z');
      expect(existingGoal.deletedAt, isNull);
      expect(existingGoal.serverUpdatedAt, '2026-11-25T12:00:01.000Z');

      await db.customInsert(
        '''
        INSERT INTO goals (id, area_id, title, why, target_date, metric_current, metric_target, metric_unit, weekly_hours_target, status, updated_at, deleted_at, server_updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''',
        variables: [
          Variable.withString('goal-2'),
          Variable.withString('area-1'),
          Variable.withString('Conseguir un segundo trabajo'),
          const Variable<String>(null),
          const Variable<String>(null),
          const Variable<double>(null),
          const Variable<double>(null),
          const Variable<String>(null),
          Variable.withReal(5),
          Variable.withString('active'),
          Variable.withString('2026-12-01T12:00:00.000Z'),
          const Variable<String>(null),
          const Variable<String>(null),
        ],
      );

      final allGoals = await (db.select(
        db.goals,
      )..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
      expect(allGoals, hasLength(2));
      expect(allGoals[1].id, 'goal-2');
      expect(allGoals[1].metricCurrent, isNull);
      expect(allGoals[1].metricTarget, isNull);
      expect(allGoals[1].metricUnit, isNull);
    },
  );

  test(
    'fresh database creates running_timers empty and supports persistence',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      expect(db.schemaVersion, 7);
      expect(await db.select(db.runningTimers).get(), isEmpty);

      await db
          .into(db.runningTimers)
          .insert(
            RunningTimersCompanion.insert(
              id: 'active',
              startedAt: '2026-11-30T14:00:00.000Z',
              goalId: const Value('goal-1'),
              blockId: const Value('block-1'),
            ),
          );

      final timer = (await db.select(db.runningTimers).get()).single;
      expect(timer.id, 'active');
      expect(timer.startedAt, '2026-11-30T14:00:00.000Z');
      expect(timer.goalId, 'goal-1');
      expect(timer.blockId, 'block-1');
    },
  );

  test(
    'migrating from schema v5 to v6 preserves existing rows and creates habits and habit_checks',
    () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'lifeforge_migration_v5_',
      );
      addTearDown(() => tempDir.delete(recursive: true));
      final dbFile = File('${tempDir.path}/lifeforge.sqlite');

      final v5 = _V5Database(NativeDatabase(dbFile));
      await v5.customInsert(
        '''
        INSERT INTO areas (id, name, color, position, updated_at, deleted_at, server_updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?)
        ''',
        variables: [
          Variable.withString('area-1'),
          Variable.withString('Salud'),
          Variable.withString('#E07A5F'),
          Variable.withInt(0),
          Variable.withString('2026-12-01T12:00:00.000Z'),
          const Variable<String>(null),
          Variable.withString('2026-12-01T12:00:01.000Z'),
        ],
      );
      await v5.customInsert(
        '''
        INSERT INTO goals (id, area_id, title, why, target_date, metric_current, metric_target, metric_unit, weekly_hours_target, status, updated_at, deleted_at, server_updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''',
        variables: [
          Variable.withString('goal-1'),
          Variable.withString('area-1'),
          Variable.withString('Correr 10 km'),
          const Variable<String>(null),
          const Variable<String>(null),
          const Variable<double>(null),
          const Variable<double>(null),
          const Variable<String>(null),
          Variable.withReal(4),
          Variable.withString('active'),
          Variable.withString('2026-12-01T12:00:00.000Z'),
          const Variable<String>(null),
          Variable.withString('2026-12-01T12:00:01.000Z'),
        ],
      );
      await v5.customInsert(
        'INSERT INTO sync_cursors (entity, cursor) VALUES (?, ?)',
        variables: [
          Variable.withString('goal'),
          Variable.withString('cursor-goal-v5'),
        ],
      );
      await v5.close();

      final db = AppDatabase(NativeDatabase(dbFile));
      addTearDown(db.close);

      expect(db.schemaVersion, 7);
      expect((await db.select(db.areas).get()).single.id, 'area-1');
      final existingGoal = (await db.select(db.goals).get()).single;
      expect(existingGoal.id, 'goal-1');
      expect(existingGoal.metricTarget, isNull);
      expect(
        (await db.select(db.syncCursors).get()).single.cursor,
        'cursor-goal-v5',
      );

      await db
          .into(db.habits)
          .insert(
            HabitsCompanion.insert(
              id: 'habit-1',
              goalId: 'goal-1',
              title: 'Salir a trotar',
              frequencyPerWeek: 3,
              reminderTime: const Value('07:30'),
              status: 'active',
              updatedAt: '2026-12-09T12:00:00.000Z',
            ),
          );
      await db
          .into(db.habitChecks)
          .insert(
            HabitChecksCompanion.insert(
              id: 'check-1',
              habitId: 'habit-1',
              date: '2026-12-09',
              updatedAt: '2026-12-09T12:00:00.000Z',
            ),
          );

      final habit = (await db.select(db.habits).get()).single;
      expect(habit.id, 'habit-1');
      expect(habit.goalId, 'goal-1');
      expect(habit.title, 'Salir a trotar');
      expect(habit.frequencyPerWeek, 3);
      expect(habit.reminderTime, '07:30');
      expect(habit.status, 'active');

      final check = (await db.select(db.habitChecks).get()).single;
      expect(check.id, 'check-1');
      expect(check.habitId, 'habit-1');
      expect(check.date, '2026-12-09');

      // Enforces S3: at most one check-in per habit and date.
      await expectLater(
        () => db
            .into(db.habitChecks)
            .insert(
              HabitChecksCompanion.insert(
                id: 'check-duplicate',
                habitId: 'habit-1',
                date: '2026-12-09',
                updatedAt: '2026-12-09T12:01:00.000Z',
              ),
            ),
        throwsException,
      );
    },
  );

  test(
    'migrating from schema v6 to v7 preserves rows and creates weekly_reviews',
    () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'lifeforge_migration_v6_',
      );
      addTearDown(() => tempDir.delete(recursive: true));
      final dbFile = File('${tempDir.path}/lifeforge.sqlite');

      final v6 = _V6Database(NativeDatabase(dbFile));
      await v6.customInsert(
        '''
        INSERT INTO areas (id, name, color, position, updated_at, deleted_at, server_updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?)
        ''',
        variables: [
          Variable.withString('area-1'),
          Variable.withString('Salud'),
          Variable.withString('#E07A5F'),
          Variable.withInt(0),
          Variable.withString('2026-12-01T12:00:00.000Z'),
          const Variable<String>(null),
          Variable.withString('2026-12-01T12:00:01.000Z'),
        ],
      );
      await v6.customInsert(
        '''
        INSERT INTO habits (id, goal_id, title, frequency_per_week, reminder_time, status, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?)
        ''',
        variables: [
          Variable.withString('habit-1'),
          Variable.withString('goal-1'),
          Variable.withString('Meditar'),
          Variable.withInt(5),
          Variable.withString('08:00'),
          Variable.withString('active'),
          Variable.withString('2026-12-09T08:00:00.000Z'),
        ],
      );
      await v6.customInsert(
        'INSERT INTO sync_cursors (entity, cursor) VALUES (?, ?)',
        variables: [
          Variable.withString('habit'),
          Variable.withString('cursor-habit-v6'),
        ],
      );
      await v6.close();

      final db = AppDatabase(NativeDatabase(dbFile));
      addTearDown(db.close);

      expect(db.schemaVersion, 7);
      expect((await db.select(db.areas).get()).single.id, 'area-1');
      expect((await db.select(db.habits).get()).single.title, 'Meditar');
      expect(
        (await db.select(db.syncCursors).get()).single.cursor,
        'cursor-habit-v6',
      );
      expect(await db.select(db.weeklyReviews).get(), isEmpty);

      await db
          .into(db.weeklyReviews)
          .insert(
            WeeklyReviewsCompanion.insert(
              id: 'review-1',
              weekStart: '2026-12-07',
              neglectedAreas: '[{"area_id":"area-1","reason":"no_time"}]',
              lesson: const Value('Agendar llamadas antes de cenar'),
              updatedAt: '2026-12-13T20:00:00.000Z',
            ),
          );
      final review = (await db.select(db.weeklyReviews).get()).single;
      expect(review.id, 'review-1');
      expect(review.weekStart, '2026-12-07');
      expect(review.neglectedAreas, contains('no_time'));
      expect(review.lesson, 'Agendar llamadas antes de cenar');
      expect(review.deletedAt, isNull);
      expect(review.serverUpdatedAt, isNull);

      // Enforces S2: at most one review per week.
      await expectLater(
        () => db
            .into(db.weeklyReviews)
            .insert(
              WeeklyReviewsCompanion.insert(
                id: 'review-duplicate',
                weekStart: '2026-12-07',
                neglectedAreas: '[]',
                updatedAt: '2026-12-13T21:00:00.000Z',
              ),
            ),
        throwsException,
      );
    },
  );
}

class _V3Database extends GeneratedDatabase {
  _V3Database(super.e);

  @override
  int get schemaVersion => 3;

  @override
  List<TableInfo<Table, dynamic>> get allTables => const [];

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await customStatement('''
        CREATE TABLE areas (
          id TEXT NOT NULL PRIMARY KEY,
          name TEXT NOT NULL,
          color TEXT NOT NULL,
          position INTEGER NOT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT NULL,
          server_updated_at TEXT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE goals (
          id TEXT NOT NULL PRIMARY KEY,
          area_id TEXT NOT NULL,
          title TEXT NOT NULL,
          why TEXT NULL,
          target_date TEXT NULL,
          metric_current REAL NOT NULL,
          metric_target REAL NOT NULL,
          metric_unit TEXT NOT NULL,
          weekly_hours_target REAL NOT NULL,
          status TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT NULL,
          server_updated_at TEXT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE goal_actions (
          id TEXT NOT NULL PRIMARY KEY,
          goal_id TEXT NOT NULL,
          title TEXT NOT NULL,
          kind TEXT NOT NULL,
          done INTEGER NOT NULL,
          position INTEGER NOT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT NULL,
          server_updated_at TEXT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE time_blocks (
          id TEXT NOT NULL PRIMARY KEY,
          date TEXT NOT NULL,
          start_at TEXT NOT NULL,
          end_at TEXT NOT NULL,
          kind TEXT NOT NULL,
          goal_id TEXT NULL,
          goal_action_id TEXT NULL,
          protected_kind TEXT NULL,
          title TEXT NOT NULL,
          note TEXT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT NULL,
          server_updated_at TEXT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE time_entries (
          id TEXT NOT NULL PRIMARY KEY,
          started_at TEXT NOT NULL,
          ended_at TEXT NOT NULL,
          goal_id TEXT NULL,
          block_id TEXT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT NULL,
          server_updated_at TEXT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE sync_outbox (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          entity TEXT NOT NULL,
          entity_id TEXT NOT NULL,
          created_at TEXT NOT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE sync_cursors (
          entity TEXT NOT NULL PRIMARY KEY,
          cursor TEXT NOT NULL
        )
      ''');
    },
  );
}

class _V4Database extends GeneratedDatabase {
  _V4Database(super.e);

  @override
  int get schemaVersion => 4;

  @override
  List<TableInfo<Table, dynamic>> get allTables => const [];

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await customStatement('''
        CREATE TABLE areas (
          id TEXT NOT NULL PRIMARY KEY,
          name TEXT NOT NULL,
          color TEXT NOT NULL,
          position INTEGER NOT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT NULL,
          server_updated_at TEXT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE goals (
          id TEXT NOT NULL PRIMARY KEY,
          area_id TEXT NOT NULL,
          title TEXT NOT NULL,
          why TEXT NULL,
          target_date TEXT NULL,
          metric_current REAL NOT NULL,
          metric_target REAL NOT NULL,
          metric_unit TEXT NOT NULL,
          weekly_hours_target REAL NOT NULL,
          status TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT NULL,
          server_updated_at TEXT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE goal_actions (
          id TEXT NOT NULL PRIMARY KEY,
          goal_id TEXT NOT NULL,
          title TEXT NOT NULL,
          kind TEXT NOT NULL,
          done INTEGER NOT NULL,
          position INTEGER NOT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT NULL,
          server_updated_at TEXT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE time_blocks (
          id TEXT NOT NULL PRIMARY KEY,
          date TEXT NOT NULL,
          start_at TEXT NOT NULL,
          end_at TEXT NOT NULL,
          kind TEXT NOT NULL,
          goal_id TEXT NULL,
          goal_action_id TEXT NULL,
          protected_kind TEXT NULL,
          title TEXT NOT NULL,
          note TEXT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT NULL,
          server_updated_at TEXT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE time_entries (
          id TEXT NOT NULL PRIMARY KEY,
          started_at TEXT NOT NULL,
          ended_at TEXT NOT NULL,
          goal_id TEXT NULL,
          block_id TEXT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT NULL,
          server_updated_at TEXT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE running_timers (
          id TEXT NOT NULL PRIMARY KEY,
          started_at TEXT NOT NULL,
          goal_id TEXT NULL,
          block_id TEXT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE sync_outbox (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          entity TEXT NOT NULL,
          entity_id TEXT NOT NULL,
          created_at TEXT NOT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE sync_cursors (
          entity TEXT NOT NULL PRIMARY KEY,
          cursor TEXT NOT NULL
        )
      ''');
    },
  );
}

class _V5Database extends GeneratedDatabase {
  _V5Database(super.e);

  @override
  int get schemaVersion => 5;

  @override
  List<TableInfo<Table, dynamic>> get allTables => const [];

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await customStatement('''
        CREATE TABLE areas (
          id TEXT NOT NULL PRIMARY KEY,
          name TEXT NOT NULL,
          color TEXT NOT NULL,
          position INTEGER NOT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT NULL,
          server_updated_at TEXT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE goals (
          id TEXT NOT NULL PRIMARY KEY,
          area_id TEXT NOT NULL,
          title TEXT NOT NULL,
          why TEXT NULL,
          target_date TEXT NULL,
          metric_current REAL NULL,
          metric_target REAL NULL,
          metric_unit TEXT NULL,
          weekly_hours_target REAL NOT NULL,
          status TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT NULL,
          server_updated_at TEXT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE goal_actions (
          id TEXT NOT NULL PRIMARY KEY,
          goal_id TEXT NOT NULL,
          title TEXT NOT NULL,
          kind TEXT NOT NULL,
          done INTEGER NOT NULL,
          position INTEGER NOT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT NULL,
          server_updated_at TEXT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE time_blocks (
          id TEXT NOT NULL PRIMARY KEY,
          date TEXT NOT NULL,
          start_at TEXT NOT NULL,
          end_at TEXT NOT NULL,
          kind TEXT NOT NULL,
          goal_id TEXT NULL,
          goal_action_id TEXT NULL,
          protected_kind TEXT NULL,
          title TEXT NOT NULL,
          note TEXT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT NULL,
          server_updated_at TEXT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE time_entries (
          id TEXT NOT NULL PRIMARY KEY,
          started_at TEXT NOT NULL,
          ended_at TEXT NOT NULL,
          goal_id TEXT NULL,
          block_id TEXT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT NULL,
          server_updated_at TEXT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE running_timers (
          id TEXT NOT NULL PRIMARY KEY,
          started_at TEXT NOT NULL,
          goal_id TEXT NULL,
          block_id TEXT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE sync_outbox (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          entity TEXT NOT NULL,
          entity_id TEXT NOT NULL,
          created_at TEXT NOT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE sync_cursors (
          entity TEXT NOT NULL PRIMARY KEY,
          cursor TEXT NOT NULL
        )
      ''');
    },
  );
}

class _V6Database extends GeneratedDatabase {
  _V6Database(super.e);

  @override
  int get schemaVersion => 6;

  @override
  List<TableInfo<Table, dynamic>> get allTables => const [];

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await customStatement('''
        CREATE TABLE areas (
          id TEXT NOT NULL PRIMARY KEY,
          name TEXT NOT NULL,
          color TEXT NOT NULL,
          position INTEGER NOT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT NULL,
          server_updated_at TEXT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE goals (
          id TEXT NOT NULL PRIMARY KEY,
          area_id TEXT NOT NULL,
          title TEXT NOT NULL,
          why TEXT NULL,
          target_date TEXT NULL,
          metric_current REAL NULL,
          metric_target REAL NULL,
          metric_unit TEXT NULL,
          weekly_hours_target REAL NOT NULL,
          status TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT NULL,
          server_updated_at TEXT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE goal_actions (
          id TEXT NOT NULL PRIMARY KEY,
          goal_id TEXT NOT NULL,
          title TEXT NOT NULL,
          kind TEXT NOT NULL,
          done INTEGER NOT NULL,
          position INTEGER NOT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT NULL,
          server_updated_at TEXT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE time_blocks (
          id TEXT NOT NULL PRIMARY KEY,
          date TEXT NOT NULL,
          start_at TEXT NOT NULL,
          end_at TEXT NOT NULL,
          kind TEXT NOT NULL,
          goal_id TEXT NULL,
          goal_action_id TEXT NULL,
          protected_kind TEXT NULL,
          title TEXT NOT NULL,
          note TEXT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT NULL,
          server_updated_at TEXT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE time_entries (
          id TEXT NOT NULL PRIMARY KEY,
          started_at TEXT NOT NULL,
          ended_at TEXT NOT NULL,
          goal_id TEXT NULL,
          block_id TEXT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT NULL,
          server_updated_at TEXT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE running_timers (
          id TEXT NOT NULL PRIMARY KEY,
          started_at TEXT NOT NULL,
          goal_id TEXT NULL,
          block_id TEXT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE habits (
          id TEXT NOT NULL PRIMARY KEY,
          goal_id TEXT NOT NULL,
          title TEXT NOT NULL,
          frequency_per_week INTEGER NOT NULL,
          reminder_time TEXT NULL,
          status TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT NULL,
          server_updated_at TEXT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE habit_checks (
          id TEXT NOT NULL PRIMARY KEY,
          habit_id TEXT NOT NULL,
          date TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT NULL,
          server_updated_at TEXT NULL,
          UNIQUE (habit_id, date)
        )
      ''');
      await customStatement('''
        CREATE TABLE sync_outbox (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          entity TEXT NOT NULL,
          entity_id TEXT NOT NULL,
          created_at TEXT NOT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE sync_cursors (
          entity TEXT NOT NULL PRIMARY KEY,
          cursor TEXT NOT NULL
        )
      ''');
    },
  );
}
