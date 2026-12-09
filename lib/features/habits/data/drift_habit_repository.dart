import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/db/app_database.dart';
import '../domain/habit.dart';
import '../domain/habit_repository.dart';

/// Drift-backed implementation of [HabitRepository].
class DriftHabitRepository implements HabitRepository {
  DriftHabitRepository(
    this._db, {
    DateTime Function()? clock,
    String Function()? idGenerator,
    void Function()? onWrite,
    Future<void> Function()? onHabitsChanged,
  }) : _clock = clock ?? _utcNow,
       _idGenerator = idGenerator ?? const Uuid().v4,
       _onWrite = onWrite,
       _onHabitsChanged = onHabitsChanged;

  static const entityName = 'habit';

  final AppDatabase _db;
  final DateTime Function() _clock;
  final String Function() _idGenerator;
  final void Function()? _onWrite;
  final Future<void> Function()? _onHabitsChanged;

  static DateTime _utcNow() => DateTime.now().toUtc();

  DateTime _nowUtc() => _clock().toUtc();

  @override
  Stream<List<Habit>> watchAll() => _watchWhere(
    'h.deleted_at IS NULL AND (g.id IS NULL OR g.deleted_at IS NULL)',
    [Variable.withString(entityName)],
  );

  @override
  Stream<List<Habit>> watchByGoal(String goalId) => _watchWhere(
    'h.goal_id = ? AND h.deleted_at IS NULL AND (g.id IS NULL OR g.deleted_at IS NULL)',
    [Variable.withString(entityName), Variable.withString(goalId)],
  );

  Stream<List<Habit>> _watchWhere(
    String whereClause,
    List<Variable<Object>> variables,
  ) {
    final query = _db.customSelect(
      '''
      SELECT h.id,
             h.goal_id,
             h.title,
             h.frequency_per_week,
             h.reminder_time,
             h.status,
             h.updated_at,
             h.deleted_at,
             h.server_updated_at,
             EXISTS (
               SELECT 1 FROM sync_outbox o
               WHERE o.entity = ? AND o.entity_id = h.id
             ) AS pending_sync
      FROM habits h
      LEFT JOIN goals g ON g.id = h.goal_id
      WHERE $whereClause
      ORDER BY h.updated_at ASC, h.id ASC
      ''',
      variables: variables,
      readsFrom: {_db.habits, _db.goals, _db.syncOutbox},
    );
    return query.watch().map((rows) => rows.map(_rowToHabit).toList());
  }

  @override
  Future<Habit> upsert({
    String? id,
    required String goalId,
    required String title,
    required int frequencyPerWeek,
    String? reminderTime,
    HabitStatus status = HabitStatus.active,
  }) async {
    final normalizedTitle = validateHabitInputs(
      title: title,
      frequencyPerWeek: frequencyPerWeek,
      reminderTime: reminderTime,
    );
    final now = _nowUtc();
    final nowIso = now.toIso8601String();
    final habitId = id ?? _idGenerator();

    final habit = await _db.transaction(() async {
      final existing = await (_db.select(
        _db.habits,
      )..where((t) => t.id.equals(habitId))).getSingleOrNull();

      if (existing == null) {
        await _db
            .into(_db.habits)
            .insert(
              HabitsCompanion.insert(
                id: habitId,
                goalId: goalId,
                title: normalizedTitle,
                frequencyPerWeek: frequencyPerWeek,
                reminderTime: Value(reminderTime),
                status: status.value,
                updatedAt: nowIso,
              ),
            );
      } else {
        await (_db.update(
          _db.habits,
        )..where((t) => t.id.equals(habitId))).write(
          HabitsCompanion(
            goalId: Value(goalId),
            title: Value(normalizedTitle),
            frequencyPerWeek: Value(frequencyPerWeek),
            reminderTime: Value(reminderTime),
            status: Value(status.value),
            updatedAt: Value(nowIso),
            deletedAt: const Value(null),
          ),
        );
      }

      await _db.enqueueOutbox(
        entity: entityName,
        entityId: habitId,
        createdAt: nowIso,
      );

      final serverUpdatedAt = existing?.serverUpdatedAt;
      return Habit(
        id: habitId,
        goalId: goalId,
        title: normalizedTitle,
        frequencyPerWeek: frequencyPerWeek,
        reminderTime: reminderTime,
        status: status,
        updatedAt: now,
        serverUpdatedAt: serverUpdatedAt == null
            ? null
            : DateTime.parse(serverUpdatedAt).toUtc(),
        pendingSync: true,
      );
    });

    await _onHabitsChanged?.call();
    _onWrite?.call();
    return habit;
  }

  @override
  Future<void> delete(String id) async {
    final nowIso = _nowUtc().toIso8601String();
    var wrote = false;
    await _db.transaction(() async {
      final count =
          await (_db.update(
            _db.habits,
          )..where((t) => t.id.equals(id) & t.deletedAt.isNull())).write(
            HabitsCompanion(deletedAt: Value(nowIso), updatedAt: Value(nowIso)),
          );
      if (count > 0) {
        wrote = true;
        await _db.enqueueOutbox(
          entity: entityName,
          entityId: id,
          createdAt: nowIso,
        );
      }
    });
    if (wrote) {
      await _onHabitsChanged?.call();
      _onWrite?.call();
    }
  }

  Habit _rowToHabit(QueryRow row) {
    final deletedAt = row.readNullable<String>('deleted_at');
    final serverUpdatedAt = row.readNullable<String>('server_updated_at');
    return Habit(
      id: row.read<String>('id'),
      goalId: row.read<String>('goal_id'),
      title: row.read<String>('title'),
      frequencyPerWeek: row.read<int>('frequency_per_week'),
      reminderTime: row.readNullable<String>('reminder_time'),
      status: HabitStatus.fromValue(row.read<String>('status')),
      updatedAt: DateTime.parse(row.read<String>('updated_at')).toUtc(),
      deletedAt: deletedAt == null ? null : DateTime.parse(deletedAt).toUtc(),
      serverUpdatedAt: serverUpdatedAt == null
          ? null
          : DateTime.parse(serverUpdatedAt).toUtc(),
      pendingSync: row.read<bool>('pending_sync'),
    );
  }
}
