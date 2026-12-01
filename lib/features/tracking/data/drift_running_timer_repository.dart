import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/db/app_database.dart';
import '../domain/running_timer.dart';
import '../domain/running_timer_repository.dart';

/// Drift-backed implementation of [RunningTimerRepository] (local-only, S3).
class DriftRunningTimerRepository implements RunningTimerRepository {
  DriftRunningTimerRepository(
    this._db, {
    DateTime Function()? clock,
    String Function()? idGenerator,
  }) : _clock = clock ?? _utcNow,
       _idGenerator = idGenerator ?? const Uuid().v4;

  final AppDatabase _db;
  final DateTime Function() _clock;
  final String Function() _idGenerator;

  static DateTime _utcNow() => DateTime.now().toUtc();

  DateTime _nowUtc() => _clock().toUtc();

  @override
  Stream<RunningTimer?> watchActive() {
    return (_db.select(_db.runningTimers)..limit(1)).watchSingleOrNull().map(
      (row) => row == null ? null : _rowToTimer(row),
    );
  }

  @override
  Future<RunningTimer?> getActive() async {
    final row = await (_db.select(
      _db.runningTimers,
    )..limit(1)).getSingleOrNull();
    return row == null ? null : _rowToTimer(row);
  }

  @override
  Future<RunningTimer> start({String? goalId, String? blockId}) async {
    final startedAt = _nowUtc();
    final id = _idGenerator();
    return _db.transaction(() async {
      final existing = await (_db.select(
        _db.runningTimers,
      )..limit(1)).getSingleOrNull();
      if (existing != null) {
        throw const RunningTimerAlreadyActiveException();
      }
      await _db
          .into(_db.runningTimers)
          .insert(
            RunningTimersCompanion.insert(
              id: id,
              startedAt: startedAt.toIso8601String(),
              goalId: Value(goalId),
              blockId: Value(blockId),
            ),
          );
      return RunningTimer(
        id: id,
        startedAt: startedAt,
        goalId: goalId,
        blockId: blockId,
      );
    });
  }

  @override
  Future<CompletedRunningTimer> stop({DateTime? endedAt}) async {
    final resolvedEnd = (endedAt ?? _nowUtc()).toUtc();
    return _db.transaction(() async {
      final existing = await (_db.select(
        _db.runningTimers,
      )..limit(1)).getSingleOrNull();
      if (existing == null) {
        throw const RunningTimerNotActiveException();
      }
      await (_db.delete(
        _db.runningTimers,
      )..where((t) => t.id.equals(existing.id))).go();
      return CompletedRunningTimer(
        startedAt: DateTime.parse(existing.startedAt).toUtc(),
        endedAt: resolvedEnd,
        goalId: existing.goalId,
        blockId: existing.blockId,
      );
    });
  }

  static RunningTimer _rowToTimer(RunningTimerRow row) {
    return RunningTimer(
      id: row.id,
      startedAt: DateTime.parse(row.startedAt).toUtc(),
      goalId: row.goalId,
      blockId: row.blockId,
    );
  }
}
