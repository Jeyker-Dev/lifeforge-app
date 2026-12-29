import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

/// Local cache of life areas.
@DataClassName('AreaRow')
class Areas extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get color => text()();
  IntColumn get position => integer()();
  TextColumn get updatedAt => text()();
  TextColumn get deletedAt => text().nullable()();
  TextColumn get serverUpdatedAt => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Local cache of life goals belonging to areas.
@DataClassName('GoalRow')
class Goals extends Table {
  TextColumn get id => text()();
  TextColumn get areaId => text()();
  TextColumn get title => text()();
  TextColumn get why => text().nullable()();
  TextColumn get targetDate => text().nullable()();
  RealColumn get metricCurrent => real().nullable()();
  RealColumn get metricTarget => real().nullable()();
  TextColumn get metricUnit => text().nullable()();
  RealColumn get weeklyHoursTarget => real()();
  TextColumn get status => text()();
  TextColumn get updatedAt => text()();
  TextColumn get deletedAt => text().nullable()();
  TextColumn get serverUpdatedAt => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Local cache of tasks and milestones inside a goal's action plan.
@DataClassName('GoalActionRow')
class GoalActions extends Table {
  TextColumn get id => text()();
  TextColumn get goalId => text()();
  TextColumn get title => text()();
  TextColumn get kind => text()();
  BoolColumn get done => boolean()();
  IntColumn get position => integer()();
  TextColumn get updatedAt => text()();
  TextColumn get deletedAt => text().nullable()();
  TextColumn get serverUpdatedAt => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Local cache of planned time blocks for a day.
@DataClassName('TimeBlockRow')
class TimeBlocks extends Table {
  TextColumn get id => text()();
  TextColumn get date => text()();
  TextColumn get startAt => text()();
  TextColumn get endAt => text()();
  TextColumn get kind => text()();
  TextColumn get goalId => text().nullable()();
  TextColumn get goalActionId => text().nullable()();
  TextColumn get protectedKind => text().nullable()();
  TextColumn get title => text()();
  TextColumn get note => text().nullable()();
  TextColumn get updatedAt => text()();
  TextColumn get deletedAt => text().nullable()();
  TextColumn get serverUpdatedAt => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Local cache of immutable actual time entries.
@DataClassName('TimeEntryRow')
class TimeEntries extends Table {
  TextColumn get id => text()();
  TextColumn get startedAt => text()();
  TextColumn get endedAt => text()();
  TextColumn get goalId => text().nullable()();
  TextColumn get blockId => text().nullable()();
  TextColumn get updatedAt => text()();
  TextColumn get deletedAt => text().nullable()();
  TextColumn get serverUpdatedAt => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Local-only active stopwatch state (never synced; S3).
@DataClassName('RunningTimerRow')
class RunningTimers extends Table {
  TextColumn get id => text()();
  TextColumn get startedAt => text()();
  TextColumn get goalId => text().nullable()();
  TextColumn get blockId => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Local cache of recurring habits linked to goals.
@DataClassName('HabitRow')
class Habits extends Table {
  TextColumn get id => text()();
  TextColumn get goalId => text()();
  TextColumn get title => text()();
  IntColumn get frequencyPerWeek => integer()();
  TextColumn get reminderTime => text().nullable()();
  TextColumn get status => text()();
  TextColumn get updatedAt => text()();
  TextColumn get deletedAt => text().nullable()();
  TextColumn get serverUpdatedAt => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Local cache of daily habit check-ins (at most one per habit and date).
@DataClassName('HabitCheckRow')
class HabitChecks extends Table {
  TextColumn get id => text()();
  TextColumn get habitId => text()();
  TextColumn get date => text()();
  TextColumn get updatedAt => text()();
  TextColumn get deletedAt => text().nullable()();
  TextColumn get serverUpdatedAt => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {habitId, date},
  ];
}

/// Local cache of weekly reviews (at most one per week, S2).
@DataClassName('WeeklyReviewRow')
class WeeklyReviews extends Table {
  TextColumn get id => text()();
  TextColumn get weekStart => text()();

  /// JSON array of `{area_id, reason}` objects.
  TextColumn get neglectedAreas => text()();
  TextColumn get lesson => text().nullable()();
  TextColumn get updatedAt => text()();
  TextColumn get deletedAt => text().nullable()();
  TextColumn get serverUpdatedAt => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {weekStart},
  ];
}

/// Queue of entities that have local changes waiting to be pushed to the API.
@DataClassName('SyncOutboxRow')
class SyncOutbox extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get entity => text()();
  TextColumn get entityId => text()();
  TextColumn get createdAt => text()();
}

/// Last pull cursor per entity returned by the API.
@DataClassName('SyncCursorRow')
class SyncCursors extends Table {
  TextColumn get entity => text()();
  TextColumn get cursor => text()();

  @override
  Set<Column<Object>> get primaryKey => {entity};
}

@DriftDatabase(
  tables: [
    Areas,
    Goals,
    GoalActions,
    TimeBlocks,
    TimeEntries,
    RunningTimers,
    Habits,
    HabitChecks,
    WeeklyReviews,
    SyncOutbox,
    SyncCursors,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : super(_wrapExecutor(executor ?? _openConnection()));

  @override
  int get schemaVersion => 7;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.createTable(goals);
        await m.createTable(goalActions);
      }
      if (from < 3) {
        await m.createTable(timeBlocks);
        await m.createTable(timeEntries);
      }
      if (from < 4) {
        await m.createTable(runningTimers);
      }
      if (from >= 2 && from < 5) {
        await m.alterTable(TableMigration(goals));
      }
      if (from < 6) {
        await m.createTable(habits);
        await m.createTable(habitChecks);
      }
      if (from < 7) {
        await m.createTable(weeklyReviews);
      }
    },
  );

  /// Records a pending sync operation for [entity] and [entityId].
  Future<void> enqueueOutbox({
    required String entity,
    required String entityId,
    required String createdAt,
  }) async {
    await into(syncOutbox).insert(
      SyncOutboxCompanion.insert(
        entity: entity,
        entityId: entityId,
        createdAt: createdAt,
      ),
    );
  }

  static QueryExecutor _wrapExecutor(QueryExecutor executor) {
    if (Platform.environment.containsKey('FLUTTER_TEST') &&
        executor is! DatabaseConnection) {
      return DatabaseConnection(executor, closeStreamsSynchronously: true);
    }
    return executor;
  }

  static QueryExecutor _openConnection() {
    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      return NativeDatabase.memory();
    }
    return driftDatabase(name: 'lifeforge');
  }
}
