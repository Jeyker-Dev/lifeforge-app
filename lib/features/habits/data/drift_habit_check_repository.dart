import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/db/app_database.dart';
import '../domain/habit_check.dart';
import '../domain/habit_check_repository.dart';

/// Drift-backed implementation of [HabitCheckRepository].
class DriftHabitCheckRepository implements HabitCheckRepository {
  DriftHabitCheckRepository(
    this._db, {
    DateTime Function()? clock,
    String Function()? idGenerator,
    void Function()? onWrite,
    Future<void> Function()? onChecksChanged,
  }) : _clock = clock ?? _utcNow,
       _idGenerator = idGenerator ?? const Uuid().v4,
       _onWrite = onWrite,
       _onChecksChanged = onChecksChanged;

  static const entityName = 'habit_check';

  final AppDatabase _db;
  final DateTime Function() _clock;
  final String Function() _idGenerator;
  final void Function()? _onWrite;
  final Future<void> Function()? _onChecksChanged;

  static DateTime _utcNow() => DateTime.now().toUtc();

  DateTime _nowUtc() => _clock().toUtc();

  @override
  Stream<List<HabitCheck>> watchByHabit(String habitId) {
    final query = _db.customSelect(
      '''
      SELECT c.id,
             c.habit_id,
             c.date,
             c.updated_at,
             c.deleted_at,
             c.server_updated_at,
             EXISTS (
               SELECT 1 FROM sync_outbox o
               WHERE o.entity = ? AND o.entity_id = c.id
             ) AS pending_sync
      FROM habit_checks c
      WHERE c.habit_id = ? AND c.deleted_at IS NULL
      ORDER BY c.date ASC, c.id ASC
      ''',
      variables: [
        Variable.withString(entityName),
        Variable.withString(habitId),
      ],
      readsFrom: {_db.habitChecks, _db.syncOutbox},
    );
    return query.watch().map((rows) => rows.map(_rowToCheck).toList());
  }

  @override
  Stream<List<HabitCheck>> watchAll() => _watchWhere('1 = 1', const []);

  @override
  Stream<List<HabitCheck>> watchByGoal(String goalId) =>
      _watchWhere('h.goal_id = ?', [Variable.withString(goalId)]);

  Stream<List<HabitCheck>> _watchWhere(
    String whereClause,
    List<Variable<Object>> extra,
  ) {
    final query = _db.customSelect(
      '''
      SELECT c.id,
             c.habit_id,
             c.date,
             c.updated_at,
             c.deleted_at,
             c.server_updated_at,
             EXISTS (
               SELECT 1 FROM sync_outbox o
               WHERE o.entity = ? AND o.entity_id = c.id
             ) AS pending_sync
      FROM habit_checks c
      INNER JOIN habits h ON h.id = c.habit_id
      LEFT JOIN goals g ON g.id = h.goal_id
      WHERE $whereClause
        AND c.deleted_at IS NULL
        AND h.deleted_at IS NULL
        AND (g.id IS NULL OR g.deleted_at IS NULL)
      ORDER BY c.date ASC, c.id ASC
      ''',
      variables: [Variable.withString(entityName), ...extra],
      readsFrom: {_db.habitChecks, _db.habits, _db.goals, _db.syncOutbox},
    );
    return query.watch().map((rows) => rows.map(_rowToCheck).toList());
  }

  @override
  Future<HabitCheck> checkIn({
    required String habitId,
    required DateTime date,
  }) async {
    final check = await _db.transaction(
      () => _checkInTx(habitId: habitId, date: date),
    );
    await _onChecksChanged?.call();
    _onWrite?.call();
    return check;
  }

  @override
  Future<void> uncheck({
    required String habitId,
    required DateTime date,
  }) async {
    final wrote = await _db.transaction(
      () => _uncheckTx(habitId: habitId, date: date),
    );
    if (wrote) {
      await _onChecksChanged?.call();
      _onWrite?.call();
    }
  }

  @override
  Future<bool> toggle({required String habitId, required DateTime date}) async {
    final dateStr = _formatDate(_normalizeDate(date));
    final checkedIn = await _db.transaction(() async {
      final existing =
          await (_db.select(_db.habitChecks)..where(
                (t) =>
                    t.habitId.equals(habitId) &
                    t.date.equals(dateStr) &
                    t.deletedAt.isNull(),
              ))
              .getSingleOrNull();
      if (existing != null) {
        await _uncheckTx(habitId: habitId, date: date);
        return false;
      }
      await _checkInTx(habitId: habitId, date: date);
      return true;
    });
    await _onChecksChanged?.call();
    _onWrite?.call();
    return checkedIn;
  }

  Future<HabitCheck> _checkInTx({
    required String habitId,
    required DateTime date,
  }) async {
    final normalizedDate = _normalizeDate(date);
    final dateStr = _formatDate(normalizedDate);
    final now = _nowUtc();
    final nowIso = now.toIso8601String();

    final existing =
        await (_db.select(
              _db.habitChecks,
            )..where((t) => t.habitId.equals(habitId) & t.date.equals(dateStr)))
            .getSingleOrNull();

    final checkId = existing?.id ?? _idGenerator();
    if (existing == null) {
      await _db
          .into(_db.habitChecks)
          .insert(
            HabitChecksCompanion.insert(
              id: checkId,
              habitId: habitId,
              date: dateStr,
              updatedAt: nowIso,
            ),
          );
    } else {
      await (_db.update(
        _db.habitChecks,
      )..where((t) => t.id.equals(checkId))).write(
        HabitChecksCompanion(
          updatedAt: Value(nowIso),
          deletedAt: const Value(null),
        ),
      );
    }

    await _db.enqueueOutbox(
      entity: entityName,
      entityId: checkId,
      createdAt: nowIso,
    );

    final serverUpdatedAt = existing?.serverUpdatedAt;
    return HabitCheck(
      id: checkId,
      habitId: habitId,
      date: normalizedDate,
      updatedAt: now,
      serverUpdatedAt: serverUpdatedAt == null
          ? null
          : DateTime.parse(serverUpdatedAt).toUtc(),
      pendingSync: true,
    );
  }

  Future<bool> _uncheckTx({
    required String habitId,
    required DateTime date,
  }) async {
    final dateStr = _formatDate(_normalizeDate(date));
    final nowIso = _nowUtc().toIso8601String();
    final existing =
        await (_db.select(_db.habitChecks)..where(
              (t) =>
                  t.habitId.equals(habitId) &
                  t.date.equals(dateStr) &
                  t.deletedAt.isNull(),
            ))
            .getSingleOrNull();
    if (existing == null) return false;

    await (_db.update(
      _db.habitChecks,
    )..where((t) => t.id.equals(existing.id))).write(
      HabitChecksCompanion(deletedAt: Value(nowIso), updatedAt: Value(nowIso)),
    );
    await _db.enqueueOutbox(
      entity: entityName,
      entityId: existing.id,
      createdAt: nowIso,
    );
    return true;
  }

  HabitCheck _rowToCheck(QueryRow row) {
    final deletedAt = row.readNullable<String>('deleted_at');
    final serverUpdatedAt = row.readNullable<String>('server_updated_at');
    return HabitCheck(
      id: row.read<String>('id'),
      habitId: row.read<String>('habit_id'),
      date: _parseDate(row.read<String>('date')),
      updatedAt: DateTime.parse(row.read<String>('updated_at')).toUtc(),
      deletedAt: deletedAt == null ? null : DateTime.parse(deletedAt).toUtc(),
      serverUpdatedAt: serverUpdatedAt == null
          ? null
          : DateTime.parse(serverUpdatedAt).toUtc(),
      pendingSync: row.read<bool>('pending_sync'),
    );
  }

  static DateTime _normalizeDate(DateTime date) =>
      DateTime.utc(date.year, date.month, date.day);

  static String _formatDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static DateTime _parseDate(String value) {
    final parsed = DateTime.parse(value);
    return DateTime.utc(parsed.year, parsed.month, parsed.day);
  }
}
