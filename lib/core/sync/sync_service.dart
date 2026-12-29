import 'package:drift/drift.dart';

import '../../features/areas/data/areas_remote.dart';
import '../../features/areas/data/drift_area_repository.dart';
import '../../features/areas/domain/area_defaults.dart';
import '../../features/areas/domain/area_repository.dart';
import '../../features/day/data/drift_time_block_repository.dart';
import '../../features/day/data/time_blocks_remote.dart';
import '../../features/goals/data/drift_goal_action_repository.dart';
import '../../features/goals/data/drift_goal_repository.dart';
import '../../features/goals/data/goal_actions_remote.dart';
import '../../features/goals/data/goals_remote.dart';
import '../../features/habits/data/drift_habit_check_repository.dart';
import '../../features/habits/data/drift_habit_repository.dart';
import '../../features/habits/data/habit_checks_remote.dart';
import '../../features/habits/data/habits_remote.dart';
import '../../features/review/data/drift_weekly_review_repository.dart';
import '../../features/review/data/weekly_reviews_remote.dart';
import '../../features/tracking/data/drift_time_entry_repository.dart';
import '../../features/tracking/data/time_entries_remote.dart';
import '../db/app_database.dart';

enum _PullOutcome { succeeded, clientError, networkError }

/// Synchronizes local areas, goals, goal actions, time blocks, and time
/// entries with the LifeForge API using a push-then-pull flow.
///
/// Only one sync runs at a time; concurrent callers share the in-flight run.
class SyncService {
  SyncService(
    this._db,
    this._areasRemote, {
    GoalsRemote? goalsRemote,
    GoalActionsRemote? goalActionsRemote,
    HabitsRemote? habitsRemote,
    HabitChecksRemote? habitChecksRemote,
    WeeklyReviewsRemote? weeklyReviewsRemote,
    TimeBlocksRemote? timeBlocksRemote,
    TimeEntriesRemote? timeEntriesRemote,
    AreaRepository? areaRepository,
    Future<void> Function()? onTimeBlocksPulled,
    Future<void> Function()? onHabitsPulled,
  }) : _goalsRemote = goalsRemote,
       _goalActionsRemote = goalActionsRemote,
       _habitsRemote = habitsRemote,
       _habitChecksRemote = habitChecksRemote,
       _weeklyReviewsRemote = weeklyReviewsRemote,
       _timeBlocksRemote = timeBlocksRemote,
       _timeEntriesRemote = timeEntriesRemote,
       _areaRepository = areaRepository ?? DriftAreaRepository(_db),
       _onTimeBlocksPulled = onTimeBlocksPulled,
       _onHabitsPulled = onHabitsPulled;

  static const _areaEntity = DriftAreaRepository.entityName;
  static const _goalEntity = DriftGoalRepository.entityName;
  static const _goalActionEntity = DriftGoalActionRepository.entityName;
  static const _habitEntity = DriftHabitRepository.entityName;
  static const _habitCheckEntity = DriftHabitCheckRepository.entityName;
  static const _weeklyReviewEntity = DriftWeeklyReviewRepository.entityName;
  static const _timeBlockEntity = DriftTimeBlockRepository.entityName;
  static const _timeEntryEntity = DriftTimeEntryRepository.entityName;

  final AppDatabase _db;
  final AreasRemote _areasRemote;
  final GoalsRemote? _goalsRemote;
  final GoalActionsRemote? _goalActionsRemote;
  final HabitsRemote? _habitsRemote;
  final HabitChecksRemote? _habitChecksRemote;
  final WeeklyReviewsRemote? _weeklyReviewsRemote;
  final TimeBlocksRemote? _timeBlocksRemote;
  final TimeEntriesRemote? _timeEntriesRemote;
  final AreaRepository _areaRepository;
  final Future<void> Function()? _onTimeBlocksPulled;
  final Future<void> Function()? _onHabitsPulled;
  Future<void>? _inFlight;

  /// Pushes queued local changes and pulls remote changes in order:
  /// areas, goals, goal actions, habits, habit checks, weekly reviews, time blocks, time entries.
  Future<void> syncAll() {
    return _inFlight ??= _run().whenComplete(() => _inFlight = null);
  }

  /// Alias for [syncAll] kept for existing area-sync callers.
  Future<void> syncAreas() => syncAll();

  Future<void> _run() async {
    if (!await _pushAreas()) return;
    if (!await _pushGoals()) return;
    if (!await _pushGoalActions()) return;
    if (!await _pushHabits()) return;
    if (!await _pushHabitChecks()) return;
    if (!await _pushWeeklyReviews()) return;
    if (!await _pushTimeBlocks()) return;
    if (!await _pushTimeEntries()) return;

    final areaPull = await _pullAreas();
    if (areaPull == _PullOutcome.networkError) return;
    if (areaPull == _PullOutcome.succeeded) {
      final seeded = await _seedDefaultAreasIfNeeded();
      if (seeded && !await _pushAreas()) return;
    }

    var habitContextChanged = false;
    final goalPull = await _pullGoals(
      onChanged: () => habitContextChanged = true,
    );
    if (goalPull == _PullOutcome.networkError) return;
    if (await _pullGoalActions() == _PullOutcome.networkError) return;
    if (await _pullHabits(onChanged: () => habitContextChanged = true) ==
        _PullOutcome.networkError) {
      if (habitContextChanged) await _onHabitsPulled?.call();
      return;
    }
    if (await _pullHabitChecks(onChanged: () => habitContextChanged = true) ==
        _PullOutcome.networkError) {
      if (habitContextChanged) await _onHabitsPulled?.call();
      return;
    }
    if (habitContextChanged) {
      await _onHabitsPulled?.call();
    }
    if (await _pullWeeklyReviews() == _PullOutcome.networkError) return;
    if (await _pullTimeBlocks() == _PullOutcome.networkError) return;
    await _pullTimeEntries();
  }

  Future<bool> _pushAreas() => _pushEntity<AreaRow, RemoteArea>(
    entity: _areaEntity,
    findLocal: (id) => (_db.select(
      _db.areas,
    )..where((t) => t.id.equals(id))).getSingleOrNull(),
    pushRemote: (row) => _areasRemote.putArea(
      AreaPushPayload(
        id: row.id,
        name: row.name,
        color: row.color,
        position: row.position,
        updatedAt: row.updatedAt,
        deletedAt: row.deletedAt,
      ),
    ),
    upsertRemote: _upsertRemoteArea,
  );

  Future<bool> _pushGoals() {
    final remote = _goalsRemote;
    if (remote == null) return Future.value(true);
    return _pushEntity<GoalRow, RemoteGoal>(
      entity: _goalEntity,
      findLocal: (id) => (_db.select(
        _db.goals,
      )..where((t) => t.id.equals(id))).getSingleOrNull(),
      pushRemote: (row) => remote.putGoal(
        GoalPushPayload(
          id: row.id,
          areaId: row.areaId,
          title: row.title,
          why: row.why,
          targetDate: row.targetDate,
          metricCurrent: row.metricCurrent,
          metricTarget: row.metricTarget,
          metricUnit: row.metricUnit,
          weeklyHoursTarget: row.weeklyHoursTarget,
          status: row.status,
          updatedAt: row.updatedAt,
          deletedAt: row.deletedAt,
        ),
      ),
      upsertRemote: _upsertRemoteGoal,
    );
  }

  Future<bool> _pushGoalActions() {
    final remote = _goalActionsRemote;
    if (remote == null) return Future.value(true);
    return _pushEntity<GoalActionRow, RemoteGoalAction>(
      entity: _goalActionEntity,
      findLocal: (id) => (_db.select(
        _db.goalActions,
      )..where((t) => t.id.equals(id))).getSingleOrNull(),
      pushRemote: (row) => remote.putGoalAction(
        GoalActionPushPayload(
          id: row.id,
          goalId: row.goalId,
          title: row.title,
          kind: row.kind,
          done: row.done,
          position: row.position,
          updatedAt: row.updatedAt,
          deletedAt: row.deletedAt,
        ),
      ),
      upsertRemote: _upsertRemoteGoalAction,
    );
  }

  Future<bool> _pushHabits() {
    final remote = _habitsRemote;
    if (remote == null) return Future.value(true);
    return _pushEntity<HabitRow, RemoteHabit>(
      entity: _habitEntity,
      findLocal: (id) => (_db.select(
        _db.habits,
      )..where((t) => t.id.equals(id))).getSingleOrNull(),
      pushRemote: (row) => remote.putHabit(
        HabitPushPayload(
          id: row.id,
          goalId: row.goalId,
          title: row.title,
          frequencyPerWeek: row.frequencyPerWeek,
          reminderTime: row.reminderTime,
          status: row.status,
          updatedAt: row.updatedAt,
          deletedAt: row.deletedAt,
        ),
      ),
      upsertRemote: _upsertRemoteHabit,
    );
  }

  Future<bool> _pushHabitChecks() {
    final remote = _habitChecksRemote;
    if (remote == null) return Future.value(true);
    return _pushEntity<HabitCheckRow, RemoteHabitCheck>(
      entity: _habitCheckEntity,
      findLocal: (id) => (_db.select(
        _db.habitChecks,
      )..where((t) => t.id.equals(id))).getSingleOrNull(),
      pushRemote: (row) => remote.putHabitCheck(
        HabitCheckPushPayload(
          id: row.id,
          habitId: row.habitId,
          date: row.date,
          updatedAt: row.updatedAt,
          deletedAt: row.deletedAt,
        ),
      ),
      upsertRemote: _upsertRemoteHabitCheck,
    );
  }

  Future<bool> _pushWeeklyReviews() {
    final remote = _weeklyReviewsRemote;
    if (remote == null) return Future.value(true);
    return _pushEntity<WeeklyReviewRow, RemoteWeeklyReview>(
      entity: _weeklyReviewEntity,
      findLocal: (id) => (_db.select(
        _db.weeklyReviews,
      )..where((t) => t.id.equals(id))).getSingleOrNull(),
      pushRemote: (row) => remote.putWeeklyReview(
        WeeklyReviewPushPayload(
          id: row.id,
          weekStart: row.weekStart,
          neglectedAreas: decodeNeglectedAreas(row.neglectedAreas),
          lesson: row.lesson,
          updatedAt: row.updatedAt,
          deletedAt: row.deletedAt,
        ),
      ),
      upsertRemote: _upsertRemoteWeeklyReview,
    );
  }

  Future<bool> _pushTimeBlocks() {
    final remote = _timeBlocksRemote;
    if (remote == null) return Future.value(true);
    return _pushEntity<TimeBlockRow, RemoteTimeBlock>(
      entity: _timeBlockEntity,
      findLocal: (id) => (_db.select(
        _db.timeBlocks,
      )..where((t) => t.id.equals(id))).getSingleOrNull(),
      pushRemote: (row) => remote.putTimeBlock(
        TimeBlockPushPayload(
          id: row.id,
          date: row.date,
          startAt: row.startAt,
          endAt: row.endAt,
          kind: row.kind,
          goalId: row.goalId,
          goalActionId: row.goalActionId,
          protectedKind: row.protectedKind,
          title: row.title,
          note: row.note,
          updatedAt: row.updatedAt,
          deletedAt: row.deletedAt,
        ),
      ),
      upsertRemote: _upsertRemoteTimeBlock,
    );
  }

  Future<bool> _pushTimeEntries() {
    final remote = _timeEntriesRemote;
    if (remote == null) return Future.value(true);
    return _pushEntity<TimeEntryRow, RemoteTimeEntry>(
      entity: _timeEntryEntity,
      findLocal: (id) => (_db.select(
        _db.timeEntries,
      )..where((t) => t.id.equals(id))).getSingleOrNull(),
      pushRemote: (row) => remote.putTimeEntry(
        TimeEntryPushPayload(
          id: row.id,
          startedAt: row.startedAt,
          endedAt: row.endedAt,
          goalId: row.goalId,
          blockId: row.blockId,
          updatedAt: row.updatedAt,
          deletedAt: row.deletedAt,
        ),
      ),
      upsertRemote: _upsertRemoteTimeEntry,
    );
  }

  Future<_PullOutcome> _pullAreas() => _pullEntity<RemoteArea>(
    entity: _areaEntity,
    pullRemote: (since) async {
      final response = await _areasRemote.pullAreas(since: since);
      return (items: response.areas, cursor: response.cursor);
    },
    remoteId: (item) => item.id,
    remoteUpdatedAt: (item) => item.updatedAt,
    findLocalUpdatedAt: (id) async {
      final row = await (_db.select(
        _db.areas,
      )..where((t) => t.id.equals(id))).getSingleOrNull();
      return row?.updatedAt;
    },
    upsertRemote: _upsertRemoteArea,
  );

  /// Seeds the 5 default areas (A3) only when no areas exist at all (including
  /// soft-deleted rows) after a successful pull confirmed the server is empty.
  Future<bool> _seedDefaultAreasIfNeeded() async {
    final countExp = _db.areas.id.count();
    final countRow = await (_db.selectOnly(
      _db.areas,
    )..addColumns([countExp])).getSingle();
    final existingCount = countRow.read(countExp) ?? 0;
    if (existingCount > 0) return false;

    for (final spec in defaultLifeAreas) {
      await _areaRepository.create(name: spec.name, color: spec.color);
    }
    return true;
  }

  Future<_PullOutcome> _pullGoals({void Function()? onChanged}) {
    final remote = _goalsRemote;
    if (remote == null) return Future.value(_PullOutcome.succeeded);
    return _pullEntity<RemoteGoal>(
      entity: _goalEntity,
      pullRemote: (since) async {
        final response = await remote.pullGoals(since: since);
        return (items: response.goals, cursor: response.cursor);
      },
      remoteId: (item) => item.id,
      remoteUpdatedAt: (item) => item.updatedAt,
      findLocalUpdatedAt: (id) async {
        final row = await (_db.select(
          _db.goals,
        )..where((t) => t.id.equals(id))).getSingleOrNull();
        return row?.updatedAt;
      },
      upsertRemote: (item) {
        onChanged?.call();
        return _upsertRemoteGoal(item);
      },
    );
  }

  Future<_PullOutcome> _pullGoalActions() {
    final remote = _goalActionsRemote;
    if (remote == null) return Future.value(_PullOutcome.succeeded);
    return _pullEntity<RemoteGoalAction>(
      entity: _goalActionEntity,
      pullRemote: (since) async {
        final response = await remote.pullGoalActions(since: since);
        return (items: response.goalActions, cursor: response.cursor);
      },
      remoteId: (item) => item.id,
      remoteUpdatedAt: (item) => item.updatedAt,
      findLocalUpdatedAt: (id) async {
        final row = await (_db.select(
          _db.goalActions,
        )..where((t) => t.id.equals(id))).getSingleOrNull();
        return row?.updatedAt;
      },
      upsertRemote: _upsertRemoteGoalAction,
    );
  }

  Future<_PullOutcome> _pullHabits({void Function()? onChanged}) {
    final remote = _habitsRemote;
    if (remote == null) return Future.value(_PullOutcome.succeeded);
    return _pullEntity<RemoteHabit>(
      entity: _habitEntity,
      pullRemote: (since) async {
        final response = await remote.pullHabits(since: since);
        return (items: response.habits, cursor: response.cursor);
      },
      remoteId: (item) => item.id,
      remoteUpdatedAt: (item) => item.updatedAt,
      findLocalUpdatedAt: (id) async {
        final row = await (_db.select(
          _db.habits,
        )..where((t) => t.id.equals(id))).getSingleOrNull();
        return row?.updatedAt;
      },
      upsertRemote: (item) {
        onChanged?.call();
        return _upsertRemoteHabit(item);
      },
    );
  }

  Future<_PullOutcome> _pullHabitChecks({void Function()? onChanged}) {
    final remote = _habitChecksRemote;
    if (remote == null) return Future.value(_PullOutcome.succeeded);
    return _pullEntity<RemoteHabitCheck>(
      entity: _habitCheckEntity,
      pullRemote: (since) async {
        final response = await remote.pullHabitChecks(since: since);
        return (items: response.habitChecks, cursor: response.cursor);
      },
      remoteId: (item) => item.id,
      remoteUpdatedAt: (item) => item.updatedAt,
      findLocalUpdatedAt: (id) async {
        final row = await (_db.select(
          _db.habitChecks,
        )..where((t) => t.id.equals(id))).getSingleOrNull();
        return row?.updatedAt;
      },
      upsertRemote: (item) {
        onChanged?.call();
        return _upsertRemoteHabitCheck(item);
      },
    );
  }

  Future<_PullOutcome> _pullWeeklyReviews() {
    final remote = _weeklyReviewsRemote;
    if (remote == null) return Future.value(_PullOutcome.succeeded);
    return _pullEntity<RemoteWeeklyReview>(
      entity: _weeklyReviewEntity,
      pullRemote: (since) async {
        final response = await remote.pullWeeklyReviews(since: since);
        return (items: response.weeklyReviews, cursor: response.cursor);
      },
      remoteId: (item) => item.id,
      remoteUpdatedAt: (item) => item.updatedAt,
      findLocalUpdatedAt: (id) async {
        final row = await (_db.select(
          _db.weeklyReviews,
        )..where((t) => t.id.equals(id))).getSingleOrNull();
        return row?.updatedAt;
      },
      upsertRemote: _upsertRemoteWeeklyReview,
    );
  }

  Future<_PullOutcome> _pullTimeBlocks() async {
    final remote = _timeBlocksRemote;
    if (remote == null) return _PullOutcome.succeeded;
    var pulledChanges = false;
    final outcome = await _pullEntity<RemoteTimeBlock>(
      entity: _timeBlockEntity,
      pullRemote: (since) async {
        final response = await remote.pullTimeBlocks(since: since);
        return (items: response.timeBlocks, cursor: response.cursor);
      },
      remoteId: (item) => item.id,
      remoteUpdatedAt: (item) => item.updatedAt,
      findLocalUpdatedAt: (id) async {
        final row = await (_db.select(
          _db.timeBlocks,
        )..where((t) => t.id.equals(id))).getSingleOrNull();
        return row?.updatedAt;
      },
      upsertRemote: (item) {
        pulledChanges = true;
        return _upsertRemoteTimeBlock(item);
      },
    );
    if (pulledChanges) {
      await _onTimeBlocksPulled?.call();
    }
    return outcome;
  }

  Future<_PullOutcome> _pullTimeEntries() async {
    final remote = _timeEntriesRemote;
    if (remote == null) return _PullOutcome.succeeded;

    final cursorRow = await (_db.select(
      _db.syncCursors,
    )..where((t) => t.entity.equals(_timeEntryEntity))).getSingleOrNull();

    final TimeEntriesPullResponse response;
    try {
      response = await remote.pullTimeEntries(since: cursorRow?.cursor);
    } on SyncNetworkException {
      return _PullOutcome.networkError;
    } on SyncClientException {
      return _PullOutcome.clientError;
    }

    await _db.transaction(() async {
      final pendingRows = await (_db.select(
        _db.syncOutbox,
      )..where((t) => t.entity.equals(_timeEntryEntity))).get();
      final pendingIds = pendingRows.map((row) => row.entityId).toSet();

      for (final item in response.timeEntries) {
        if (pendingIds.contains(item.id)) continue;
        final local = await (_db.select(
          _db.timeEntries,
        )..where((t) => t.id.equals(item.id))).getSingleOrNull();
        if (local == null ||
            (local.deletedAt == null && item.deletedAt != null)) {
          await _upsertRemoteTimeEntry(item);
        }
      }

      final nextCursor = response.cursor;
      if (nextCursor != null) {
        await _db
            .into(_db.syncCursors)
            .insertOnConflictUpdate(
              SyncCursorsCompanion.insert(
                entity: _timeEntryEntity,
                cursor: nextCursor,
              ),
            );
      }
    });
    return _PullOutcome.succeeded;
  }

  /// Pushes outbox entries for [entity] in creation order.
  ///
  /// Returns `false` if a network error interrupted the push so the caller skips
  /// remaining pushes and pulls until connectivity returns.
  Future<bool> _pushEntity<TRow, TRemote>({
    required String entity,
    required Future<TRow?> Function(String id) findLocal,
    required Future<TRemote> Function(TRow row) pushRemote,
    required Future<void> Function(TRemote canonical) upsertRemote,
  }) async {
    final entries =
        await (_db.select(_db.syncOutbox)
              ..where((t) => t.entity.equals(entity))
              ..orderBy([(t) => OrderingTerm.asc(t.id)]))
            .get();

    for (final entry in entries) {
      final row = await findLocal(entry.entityId);
      if (row == null) {
        await _deleteOutboxEntry(entry.id);
        continue;
      }

      try {
        final canonical = await pushRemote(row);
        await _db.transaction(() async {
          await upsertRemote(canonical);
          await _deleteOutboxEntry(entry.id);
        });
      } on SyncNetworkException {
        return false;
      } on SyncClientException {
        // Drop the invalid outbox entry without logging sensitive data and keep
        // the local row untouched.
        await _deleteOutboxEntry(entry.id);
      }
    }
    return true;
  }

  /// Pulls remote changes for [entity] since its stored cursor using
  /// last-edit-wins (`updatedAt`): a strictly newer remote timestamp overwrites,
  /// while an older timestamp or tie keeps the local row.
  Future<_PullOutcome> _pullEntity<TRemote>({
    required String entity,
    required Future<({List<TRemote> items, String? cursor})> Function(
      String? since,
    )
    pullRemote,
    required String Function(TRemote item) remoteId,
    required String Function(TRemote item) remoteUpdatedAt,
    required Future<String?> Function(String id) findLocalUpdatedAt,
    required Future<void> Function(TRemote item) upsertRemote,
  }) async {
    final cursorRow = await (_db.select(
      _db.syncCursors,
    )..where((t) => t.entity.equals(entity))).getSingleOrNull();

    final ({List<TRemote> items, String? cursor}) response;
    try {
      response = await pullRemote(cursorRow?.cursor);
    } on SyncNetworkException {
      return _PullOutcome.networkError;
    } on SyncClientException {
      return _PullOutcome.clientError;
    }

    await _db.transaction(() async {
      final pendingRows = await (_db.select(
        _db.syncOutbox,
      )..where((t) => t.entity.equals(entity))).get();
      final pendingIds = pendingRows.map((row) => row.entityId).toSet();

      for (final item in response.items) {
        final id = remoteId(item);
        if (pendingIds.contains(id)) continue;

        final localUpdatedAtStr = await findLocalUpdatedAt(id);
        if (localUpdatedAtStr != null) {
          final localUpdatedAt = DateTime.parse(localUpdatedAtStr).toUtc();
          final incomingUpdatedAt = DateTime.parse(
            remoteUpdatedAt(item),
          ).toUtc();
          if (!incomingUpdatedAt.isAfter(localUpdatedAt)) {
            continue;
          }
        }

        await upsertRemote(item);
      }

      final nextCursor = response.cursor;
      if (nextCursor != null) {
        await _db
            .into(_db.syncCursors)
            .insertOnConflictUpdate(
              SyncCursorsCompanion.insert(entity: entity, cursor: nextCursor),
            );
      }
    });
    return _PullOutcome.succeeded;
  }

  Future<void> _upsertRemoteArea(RemoteArea area) async {
    await _db
        .into(_db.areas)
        .insertOnConflictUpdate(
          AreasCompanion.insert(
            id: area.id,
            name: area.name,
            color: area.color,
            position: area.position,
            updatedAt: area.updatedAt,
            deletedAt: Value(area.deletedAt),
            serverUpdatedAt: Value(area.serverUpdatedAt),
          ),
        );
  }

  Future<void> _upsertRemoteGoal(RemoteGoal goal) async {
    await _db
        .into(_db.goals)
        .insertOnConflictUpdate(
          GoalsCompanion.insert(
            id: goal.id,
            areaId: goal.areaId,
            title: goal.title,
            why: Value(goal.why),
            targetDate: Value(goal.targetDate),
            metricCurrent: Value(goal.metricCurrent),
            metricTarget: Value(goal.metricTarget),
            metricUnit: Value(goal.metricUnit),
            weeklyHoursTarget: goal.weeklyHoursTarget,
            status: goal.status,
            updatedAt: goal.updatedAt,
            deletedAt: Value(goal.deletedAt),
            serverUpdatedAt: Value(goal.serverUpdatedAt),
          ),
        );
  }

  Future<void> _upsertRemoteGoalAction(RemoteGoalAction action) async {
    await _db
        .into(_db.goalActions)
        .insertOnConflictUpdate(
          GoalActionsCompanion.insert(
            id: action.id,
            goalId: action.goalId,
            title: action.title,
            kind: action.kind,
            done: action.done,
            position: action.position,
            updatedAt: action.updatedAt,
            deletedAt: Value(action.deletedAt),
            serverUpdatedAt: Value(action.serverUpdatedAt),
          ),
        );
  }

  Future<void> _upsertRemoteHabit(RemoteHabit habit) async {
    await _db
        .into(_db.habits)
        .insertOnConflictUpdate(
          HabitsCompanion.insert(
            id: habit.id,
            goalId: habit.goalId,
            title: habit.title,
            frequencyPerWeek: habit.frequencyPerWeek,
            reminderTime: Value(habit.reminderTime),
            status: habit.status,
            updatedAt: habit.updatedAt,
            deletedAt: Value(habit.deletedAt),
            serverUpdatedAt: Value(habit.serverUpdatedAt),
          ),
        );
  }

  Future<void> _upsertRemoteHabitCheck(RemoteHabitCheck check) async {
    final conflicting =
        await (_db.select(_db.habitChecks)..where(
              (t) =>
                  t.habitId.equals(check.habitId) &
                  t.date.equals(check.date) &
                  t.id.equals(check.id).not(),
            ))
            .getSingleOrNull();
    if (conflicting != null) {
      final pendingConflicting =
          await (_db.select(_db.syncOutbox)..where(
                (t) =>
                    t.entity.equals(_habitCheckEntity) &
                    t.entityId.equals(conflicting.id),
              ))
              .get();
      if (pendingConflicting.isNotEmpty) return;
      await (_db.delete(
        _db.habitChecks,
      )..where((t) => t.id.equals(conflicting.id))).go();
    }
    await _db
        .into(_db.habitChecks)
        .insertOnConflictUpdate(
          HabitChecksCompanion.insert(
            id: check.id,
            habitId: check.habitId,
            date: check.date,
            updatedAt: check.updatedAt,
            deletedAt: Value(check.deletedAt),
            serverUpdatedAt: Value(check.serverUpdatedAt),
          ),
        );
  }

  /// Applies a canonical review. The API keeps one review per week, so a
  /// local row with a different id for the same week (for example after a 409
  /// on push) yields to the server copy unless it still has pending changes.
  Future<void> _upsertRemoteWeeklyReview(RemoteWeeklyReview review) async {
    final conflicting =
        await (_db.select(_db.weeklyReviews)..where(
              (t) =>
                  t.weekStart.equals(review.weekStart) &
                  t.id.equals(review.id).not(),
            ))
            .getSingleOrNull();
    if (conflicting != null) {
      final pendingConflicting =
          await (_db.select(_db.syncOutbox)..where(
                (t) =>
                    t.entity.equals(_weeklyReviewEntity) &
                    t.entityId.equals(conflicting.id),
              ))
              .get();
      if (pendingConflicting.isNotEmpty) return;
      await (_db.delete(
        _db.weeklyReviews,
      )..where((t) => t.id.equals(conflicting.id))).go();
    }
    await _db
        .into(_db.weeklyReviews)
        .insertOnConflictUpdate(
          WeeklyReviewsCompanion.insert(
            id: review.id,
            weekStart: review.weekStart,
            neglectedAreas: encodeNeglectedAreas(review.neglectedAreas),
            lesson: Value(review.lesson),
            updatedAt: review.updatedAt,
            deletedAt: Value(review.deletedAt),
            serverUpdatedAt: Value(review.serverUpdatedAt),
          ),
        );
  }

  Future<void> _upsertRemoteTimeBlock(RemoteTimeBlock block) async {
    await _db
        .into(_db.timeBlocks)
        .insertOnConflictUpdate(
          TimeBlocksCompanion.insert(
            id: block.id,
            date: block.date,
            startAt: block.startAt,
            endAt: block.endAt,
            kind: block.kind,
            goalId: Value(block.goalId),
            goalActionId: Value(block.goalActionId),
            protectedKind: Value(block.protectedKind),
            title: block.title,
            note: Value(block.note),
            updatedAt: block.updatedAt,
            deletedAt: Value(block.deletedAt),
            serverUpdatedAt: Value(block.serverUpdatedAt),
          ),
        );
  }

  Future<void> _upsertRemoteTimeEntry(RemoteTimeEntry entry) async {
    await _db
        .into(_db.timeEntries)
        .insertOnConflictUpdate(
          TimeEntriesCompanion.insert(
            id: entry.id,
            startedAt: entry.startedAt,
            endedAt: entry.endedAt,
            goalId: Value(entry.goalId),
            blockId: Value(entry.blockId),
            updatedAt: entry.updatedAt,
            deletedAt: Value(entry.deletedAt),
            serverUpdatedAt: Value(entry.serverUpdatedAt),
          ),
        );
  }

  Future<void> _deleteOutboxEntry(int id) async {
    await (_db.delete(_db.syncOutbox)..where((t) => t.id.equals(id))).go();
  }
}
