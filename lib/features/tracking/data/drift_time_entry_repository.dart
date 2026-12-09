import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/db/app_database.dart';
import '../domain/time_entry.dart';
import '../domain/time_entry_repository.dart';

/// Drift-backed implementation of [TimeEntryRepository].
class DriftTimeEntryRepository implements TimeEntryRepository {
  DriftTimeEntryRepository(
    this._db, {
    DateTime Function()? clock,
    String Function()? idGenerator,
    void Function()? onWrite,
  }) : _clock = clock ?? _utcNow,
       _idGenerator = idGenerator ?? const Uuid().v4,
       _onWrite = onWrite;

  static const entityName = 'time_entry';

  final AppDatabase _db;
  final DateTime Function() _clock;
  final String Function() _idGenerator;
  final void Function()? _onWrite;

  static DateTime _utcNow() => DateTime.now().toUtc();

  DateTime _nowUtc() => _clock().toUtc();

  @override
  Stream<List<TimeEntry>> watchAll() {
    final query = _db.customSelect(
      '''
      SELECT e.id,
             e.started_at,
             e.ended_at,
             e.goal_id,
             e.block_id,
             e.updated_at,
             e.deleted_at,
             e.server_updated_at,
             EXISTS (
               SELECT 1 FROM sync_outbox o
               WHERE o.entity = ? AND o.entity_id = e.id
             ) AS pending_sync
      FROM time_entries e
      WHERE e.deleted_at IS NULL
      ORDER BY e.started_at ASC, e.id ASC
      ''',
      variables: [Variable.withString(entityName)],
      readsFrom: {_db.timeEntries, _db.syncOutbox},
    );
    return query.watch().map((rows) => rows.map(_rowToEntry).toList());
  }

  @override
  Stream<List<TimeEntry>> watchRange(
    DateTime startInclusive,
    DateTime endExclusive,
  ) {
    final startUtc = startInclusive.toUtc();
    final endUtc = endExclusive.toUtc();
    return watchAll().map(
      (entries) => entries
          .where(
            (e) =>
                !e.startedAt.isBefore(startUtc) && e.startedAt.isBefore(endUtc),
          )
          .toList(),
    );
  }

  @override
  Future<TimeEntry> create({
    String? id,
    required DateTime startedAt,
    required DateTime endedAt,
    String? goalId,
    String? blockId,
  }) async {
    final startUtc = startedAt.toUtc();
    final endUtc = endedAt.toUtc();
    if (!endUtc.isAfter(startUtc)) {
      throw const TimeEntryValidationException(
        TimeEntryValidationReason.invalidTimeRange,
        'ended_at must be after started_at.',
      );
    }

    final now = _nowUtc();
    final nowIso = now.toIso8601String();
    final startIso = startUtc.toIso8601String();
    final endIso = endUtc.toIso8601String();

    final entry = await _db.transaction(() async {
      if (id != null) {
        final existing = await (_db.select(
          _db.timeEntries,
        )..where((t) => t.id.equals(id))).getSingleOrNull();
        if (existing != null) {
          throw const TimeEntryValidationException(
            TimeEntryValidationReason.immutableEntry,
            'Time entries are immutable and can only be soft-deleted.',
          );
        }
      }
      if (goalId != null) {
        final goal = await (_db.select(
          _db.goals,
        )..where((t) => t.id.equals(goalId))).getSingleOrNull();
        if (goal == null) {
          throw const TimeEntryValidationException(
            TimeEntryValidationReason.goalNotFound,
            'Goal not found.',
          );
        }
      }
      if (blockId != null) {
        final block = await (_db.select(
          _db.timeBlocks,
        )..where((t) => t.id.equals(blockId))).getSingleOrNull();
        if (block == null) {
          throw const TimeEntryValidationException(
            TimeEntryValidationReason.blockNotFound,
            'Time block not found.',
          );
        }
      }

      final entryId = id ?? _idGenerator();
      await _db
          .into(_db.timeEntries)
          .insert(
            TimeEntriesCompanion.insert(
              id: entryId,
              startedAt: startIso,
              endedAt: endIso,
              goalId: Value(goalId),
              blockId: Value(blockId),
              updatedAt: nowIso,
            ),
          );
      await _db.enqueueOutbox(
        entity: entityName,
        entityId: entryId,
        createdAt: nowIso,
      );

      return TimeEntry(
        id: entryId,
        startedAt: startUtc,
        endedAt: endUtc,
        goalId: goalId,
        blockId: blockId,
        updatedAt: now,
        pendingSync: true,
      );
    });
    _onWrite?.call();
    return entry;
  }

  @override
  Future<void> delete(String id) async {
    final nowIso = _nowUtc().toIso8601String();
    var wrote = false;
    await _db.transaction(() async {
      final count =
          await (_db.update(
            _db.timeEntries,
          )..where((t) => t.id.equals(id) & t.deletedAt.isNull())).write(
            TimeEntriesCompanion(
              deletedAt: Value(nowIso),
              updatedAt: Value(nowIso),
            ),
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
    if (wrote) _onWrite?.call();
  }

  TimeEntry _rowToEntry(QueryRow row) {
    final deletedAt = row.readNullable<String>('deleted_at');
    final serverUpdatedAt = row.readNullable<String>('server_updated_at');
    return TimeEntry(
      id: row.read<String>('id'),
      startedAt: DateTime.parse(row.read<String>('started_at')).toUtc(),
      endedAt: DateTime.parse(row.read<String>('ended_at')).toUtc(),
      goalId: row.readNullable<String>('goal_id'),
      blockId: row.readNullable<String>('block_id'),
      updatedAt: DateTime.parse(row.read<String>('updated_at')).toUtc(),
      deletedAt: deletedAt == null ? null : DateTime.parse(deletedAt).toUtc(),
      serverUpdatedAt: serverUpdatedAt == null
          ? null
          : DateTime.parse(serverUpdatedAt).toUtc(),
      pendingSync: row.read<bool>('pending_sync'),
    );
  }
}
