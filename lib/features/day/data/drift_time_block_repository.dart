import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/db/app_database.dart';
import '../domain/time_block.dart';
import '../domain/time_block_repository.dart';

/// Drift-backed implementation of [TimeBlockRepository].
class DriftTimeBlockRepository implements TimeBlockRepository {
  DriftTimeBlockRepository(
    this._db, {
    DateTime Function()? clock,
    String Function()? idGenerator,
    void Function()? onWrite,
    Future<void> Function()? onBlocksChanged,
  }) : _clock = clock ?? _utcNow,
       _idGenerator = idGenerator ?? const Uuid().v4,
       _onWrite = onWrite,
       _onBlocksChanged = onBlocksChanged;

  static const entityName = 'time_block';

  final AppDatabase _db;
  final DateTime Function() _clock;
  final String Function() _idGenerator;
  final void Function()? _onWrite;
  final Future<void> Function()? _onBlocksChanged;

  static DateTime _utcNow() => DateTime.now().toUtc();

  DateTime _nowUtc() => _clock().toUtc();

  @override
  Stream<List<TimeBlock>> watchByDate(DateTime date) {
    final dateStr = _formatDate(date);
    return _watchWhere('b.date = ? AND b.deleted_at IS NULL', [
      Variable.withString(entityName),
      Variable.withString(dateStr),
    ]);
  }

  @override
  Stream<List<TimeBlock>> watchRange(DateTime startDate, DateTime endDate) {
    return _watchWhere('b.date >= ? AND b.date <= ? AND b.deleted_at IS NULL', [
      Variable.withString(entityName),
      Variable.withString(_formatDate(startDate)),
      Variable.withString(_formatDate(endDate)),
    ]);
  }

  Stream<List<TimeBlock>> _watchWhere(
    String whereClause,
    List<Variable<Object>> variables,
  ) {
    final query = _db.customSelect(
      '''
      SELECT b.id,
             b.date,
             b.start_at,
             b.end_at,
             b.kind,
             b.goal_id,
             b.goal_action_id,
             b.protected_kind,
             b.title,
             b.note,
             b.updated_at,
             b.deleted_at,
             b.server_updated_at,
             EXISTS (
               SELECT 1 FROM sync_outbox o
               WHERE o.entity = ? AND o.entity_id = b.id
             ) AS pending_sync
      FROM time_blocks b
      WHERE $whereClause
      ORDER BY b.date ASC, b.start_at ASC, b.id ASC
      ''',
      variables: variables,
      readsFrom: {_db.timeBlocks, _db.syncOutbox},
    );
    return query.watch().map((rows) => rows.map(_rowToBlock).toList());
  }

  @override
  Future<TimeBlock> upsert({
    String? id,
    required DateTime date,
    required DateTime startAt,
    required DateTime endAt,
    required TimeBlockKind kind,
    String? goalId,
    String? goalActionId,
    ProtectedBlockKind? protectedKind,
    required String title,
    String? note,
  }) async {
    final startUtc = startAt.toUtc();
    final endUtc = endAt.toUtc();
    final cleanedTitle = validateTimeBlockFields(
      startAt: startUtc,
      endAt: endUtc,
      kind: kind,
      goalId: goalId,
      goalActionId: goalActionId,
      protectedKind: protectedKind,
      title: title,
    );

    final normalizedDate = DateTime.utc(date.year, date.month, date.day);
    final dateStr = _formatDate(normalizedDate);
    final startIso = startUtc.toIso8601String();
    final endIso = endUtc.toIso8601String();
    final now = _nowUtc();
    final nowIso = now.toIso8601String();

    final block = await _db.transaction(() async {
      if (kind == TimeBlockKind.goal) {
        await _validateGoalAndAction(goalId!, goalActionId);
      }
      await _validateNoOverlap(
        dateStr: dateStr,
        startAt: startUtc,
        endAt: endUtc,
        excludeId: id,
      );

      final blockId = id ?? _idGenerator();
      final existing = await (_db.select(
        _db.timeBlocks,
      )..where((t) => t.id.equals(blockId))).getSingleOrNull();

      if (existing == null) {
        await _db
            .into(_db.timeBlocks)
            .insert(
              TimeBlocksCompanion.insert(
                id: blockId,
                date: dateStr,
                startAt: startIso,
                endAt: endIso,
                kind: kind.value,
                goalId: Value(goalId),
                goalActionId: Value(goalActionId),
                protectedKind: Value(protectedKind?.value),
                title: cleanedTitle,
                note: Value(note),
                updatedAt: nowIso,
              ),
            );
      } else {
        await (_db.update(
          _db.timeBlocks,
        )..where((t) => t.id.equals(blockId))).write(
          TimeBlocksCompanion(
            date: Value(dateStr),
            startAt: Value(startIso),
            endAt: Value(endIso),
            kind: Value(kind.value),
            goalId: Value(goalId),
            goalActionId: Value(goalActionId),
            protectedKind: Value(protectedKind?.value),
            title: Value(cleanedTitle),
            note: Value(note),
            updatedAt: Value(nowIso),
            deletedAt: const Value(null),
          ),
        );
      }

      await _db.enqueueOutbox(
        entity: entityName,
        entityId: blockId,
        createdAt: nowIso,
      );

      final serverUpdatedAt = existing?.serverUpdatedAt;
      return TimeBlock(
        id: blockId,
        date: normalizedDate,
        startAt: startUtc,
        endAt: endUtc,
        kind: kind,
        goalId: goalId,
        goalActionId: goalActionId,
        protectedKind: protectedKind,
        title: cleanedTitle,
        note: note,
        updatedAt: now,
        serverUpdatedAt: serverUpdatedAt == null
            ? null
            : DateTime.parse(serverUpdatedAt).toUtc(),
        pendingSync: true,
      );
    });
    await _onBlocksChanged?.call();
    _onWrite?.call();
    return block;
  }

  @override
  Future<void> delete(String id) async {
    final nowIso = _nowUtc().toIso8601String();
    var wrote = false;
    await _db.transaction(() async {
      final count =
          await (_db.update(
            _db.timeBlocks,
          )..where((t) => t.id.equals(id) & t.deletedAt.isNull())).write(
            TimeBlocksCompanion(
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
    if (wrote) {
      await _onBlocksChanged?.call();
      _onWrite?.call();
    }
  }

  @override
  Future<List<TimeBlock>> copyDay({
    required DateTime sourceDate,
    required DateTime targetDate,
  }) async {
    final sourceNormalized = _normalizeDate(sourceDate);
    final targetNormalized = _normalizeDate(targetDate);
    final sourceDateStr = _formatDate(sourceNormalized);
    final targetDateStr = _formatDate(targetNormalized);
    final dayDelta = targetNormalized.difference(sourceNormalized).inDays;
    final now = _nowUtc();

    final created = await _db.transaction(() async {
      final sourceRows =
          await (_db.select(_db.timeBlocks)
                ..where(
                  (t) => t.date.equals(sourceDateStr) & t.deletedAt.isNull(),
                )
                ..orderBy([
                  (t) => OrderingTerm.asc(t.startAt),
                  (t) => OrderingTerm.asc(t.id),
                ]))
              .get();
      if (sourceRows.isEmpty) return const <TimeBlock>[];

      final targetRows =
          await (_db.select(_db.timeBlocks)..where(
                (t) => t.date.equals(targetDateStr) & t.deletedAt.isNull(),
              ))
              .get();
      final staged = await _stageCopiedBlocks(
        sourceRows: sourceRows,
        targetRows: targetRows,
        dayDelta: dayDelta,
      );
      return _insertCopiedBlocks(
        staged: staged,
        targetDate: targetNormalized,
        targetDateStr: targetDateStr,
        now: now,
      );
    });

    if (created.isNotEmpty) {
      await _onBlocksChanged?.call();
      _onWrite?.call();
    }
    return created;
  }

  Future<List<_StagedCopyBlock>> _stageCopiedBlocks({
    required List<TimeBlockRow> sourceRows,
    required List<TimeBlockRow> targetRows,
    required int dayDelta,
  }) async {
    final occupied = <(DateTime, DateTime)>[
      for (final row in targetRows)
        (
          DateTime.parse(row.startAt).toUtc(),
          DateTime.parse(row.endAt).toUtc(),
        ),
    ];
    final staged = <_StagedCopyBlock>[];

    for (final row in sourceRows) {
      final sourceStart = DateTime.parse(row.startAt).toUtc();
      final sourceEnd = DateTime.parse(row.endAt).toUtc();
      final newStart = _shiftLocalCalendarDays(sourceStart, dayDelta);
      final newEnd = _shiftLocalCalendarDays(sourceEnd, dayDelta);
      final kind = TimeBlockKind.fromValue(row.kind);
      final protectedKind = row.protectedKind == null
          ? null
          : ProtectedBlockKind.fromValue(row.protectedKind!);

      try {
        final cleanedTitle = validateTimeBlockFields(
          startAt: newStart,
          endAt: newEnd,
          kind: kind,
          goalId: row.goalId,
          goalActionId: row.goalActionId,
          protectedKind: protectedKind,
          title: row.title,
        );
        if (kind == TimeBlockKind.goal) {
          await _validateGoalAndActionActive(row.goalId!, row.goalActionId);
        }
        for (final (otherStart, otherEnd) in occupied) {
          if (otherStart.isBefore(newEnd) && otherEnd.isAfter(newStart)) {
            throw const TimeBlockValidationException(
              TimeBlockValidationReason.overlappingBlock,
              'Time block overlaps with an existing block on the same date.',
            );
          }
        }
        occupied.add((newStart, newEnd));
        staged.add(
          _StagedCopyBlock(
            startAt: newStart,
            endAt: newEnd,
            kind: kind,
            goalId: row.goalId,
            goalActionId: row.goalActionId,
            protectedKind: protectedKind,
            title: cleanedTitle,
            note: row.note,
          ),
        );
      } on TimeBlockValidationException catch (error) {
        throw TimeBlockCopyConflictException(
          reason: error.reason,
          blockTitle: row.title,
          sourceStartAt: sourceStart,
          sourceEndAt: sourceEnd,
          message: error.message,
        );
      }
    }
    return staged;
  }

  Future<List<TimeBlock>> _insertCopiedBlocks({
    required List<_StagedCopyBlock> staged,
    required DateTime targetDate,
    required String targetDateStr,
    required DateTime now,
  }) async {
    final nowIso = now.toIso8601String();
    final blocks = <TimeBlock>[];
    for (final item in staged) {
      final blockId = _idGenerator();
      await _db
          .into(_db.timeBlocks)
          .insert(
            TimeBlocksCompanion.insert(
              id: blockId,
              date: targetDateStr,
              startAt: item.startAt.toIso8601String(),
              endAt: item.endAt.toIso8601String(),
              kind: item.kind.value,
              goalId: Value(item.goalId),
              goalActionId: Value(item.goalActionId),
              protectedKind: Value(item.protectedKind?.value),
              title: item.title,
              note: Value(item.note),
              updatedAt: nowIso,
            ),
          );
      await _db.enqueueOutbox(
        entity: entityName,
        entityId: blockId,
        createdAt: nowIso,
      );
      blocks.add(
        TimeBlock(
          id: blockId,
          date: targetDate,
          startAt: item.startAt,
          endAt: item.endAt,
          kind: item.kind,
          goalId: item.goalId,
          goalActionId: item.goalActionId,
          protectedKind: item.protectedKind,
          title: item.title,
          note: item.note,
          updatedAt: now,
          pendingSync: true,
        ),
      );
    }
    return blocks;
  }

  Future<void> _validateGoalAndActionActive(
    String goalId,
    String? goalActionId,
  ) async {
    await _validateGoalAndAction(goalId, goalActionId);
    if (goalActionId == null) return;
    final activeAction =
        await (_db.select(_db.goalActions)
              ..where((t) => t.id.equals(goalActionId) & t.deletedAt.isNull()))
            .getSingleOrNull();
    if (activeAction == null) {
      throw const TimeBlockValidationException(
        TimeBlockValidationReason.goalActionNotFound,
        'Goal action not found.',
      );
    }
  }

  static DateTime _normalizeDate(DateTime date) =>
      DateTime.utc(date.year, date.month, date.day);

  static DateTime _shiftLocalCalendarDays(DateTime utcInstant, int dayDelta) {
    final local = utcInstant.toLocal();
    return DateTime(
      local.year,
      local.month,
      local.day + dayDelta,
      local.hour,
      local.minute,
      local.second,
      local.millisecond,
      local.microsecond,
    ).toUtc();
  }

  Future<void> _validateGoalAndAction(
    String goalId,
    String? goalActionId,
  ) async {
    final goal =
        await (_db.select(_db.goals)
              ..where((t) => t.id.equals(goalId) & t.deletedAt.isNull()))
            .getSingleOrNull();
    if (goal == null) {
      throw const TimeBlockValidationException(
        TimeBlockValidationReason.inactiveOrMissingGoal,
        'Goal must exist and be active.',
      );
    }
    if (goalActionId == null) return;
    final action = await (_db.select(
      _db.goalActions,
    )..where((t) => t.id.equals(goalActionId))).getSingleOrNull();
    if (action == null) {
      throw const TimeBlockValidationException(
        TimeBlockValidationReason.goalActionNotFound,
        'Goal action not found.',
      );
    }
    if (action.goalId != goalId) {
      throw const TimeBlockValidationException(
        TimeBlockValidationReason.goalActionGoalMismatch,
        'Goal action does not belong to the selected goal.',
      );
    }
  }

  Future<void> _validateNoOverlap({
    required String dateStr,
    required DateTime startAt,
    required DateTime endAt,
    required String? excludeId,
  }) async {
    final sameDay = await (_db.select(
      _db.timeBlocks,
    )..where((t) => t.date.equals(dateStr) & t.deletedAt.isNull())).get();
    for (final existing in sameDay) {
      if (excludeId != null && existing.id == excludeId) continue;
      final otherStart = DateTime.parse(existing.startAt).toUtc();
      final otherEnd = DateTime.parse(existing.endAt).toUtc();
      if (otherStart.isBefore(endAt) && otherEnd.isAfter(startAt)) {
        throw const TimeBlockValidationException(
          TimeBlockValidationReason.overlappingBlock,
          'Time block overlaps with an existing block on the same date.',
        );
      }
    }
  }

  TimeBlock _rowToBlock(QueryRow row) {
    final protectedKind = row.readNullable<String>('protected_kind');
    final deletedAt = row.readNullable<String>('deleted_at');
    final serverUpdatedAt = row.readNullable<String>('server_updated_at');
    return TimeBlock(
      id: row.read<String>('id'),
      date: _parseDate(row.read<String>('date')),
      startAt: DateTime.parse(row.read<String>('start_at')).toUtc(),
      endAt: DateTime.parse(row.read<String>('end_at')).toUtc(),
      kind: TimeBlockKind.fromValue(row.read<String>('kind')),
      goalId: row.readNullable<String>('goal_id'),
      goalActionId: row.readNullable<String>('goal_action_id'),
      protectedKind: protectedKind == null
          ? null
          : ProtectedBlockKind.fromValue(protectedKind),
      title: row.read<String>('title'),
      note: row.readNullable<String>('note'),
      updatedAt: DateTime.parse(row.read<String>('updated_at')).toUtc(),
      deletedAt: deletedAt == null ? null : DateTime.parse(deletedAt).toUtc(),
      serverUpdatedAt: serverUpdatedAt == null
          ? null
          : DateTime.parse(serverUpdatedAt).toUtc(),
      pendingSync: row.read<bool>('pending_sync'),
    );
  }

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

class _StagedCopyBlock {
  const _StagedCopyBlock({
    required this.startAt,
    required this.endAt,
    required this.kind,
    required this.goalId,
    required this.goalActionId,
    required this.protectedKind,
    required this.title,
    required this.note,
  });

  final DateTime startAt;
  final DateTime endAt;
  final TimeBlockKind kind;
  final String? goalId;
  final String? goalActionId;
  final ProtectedBlockKind? protectedKind;
  final String title;
  final String? note;
}
