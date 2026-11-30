import 'time_entry.dart';

/// Port for reading, creating, and soft-deleting immutable time entries.
///
/// Time entries are append-only (ADR-002 / S4): existing entries cannot be
/// edited; corrections are performed by soft-deleting and creating a new entry.
abstract interface class TimeEntryRepository {
  /// Watches all active (non-deleted) time entries ordered by `started_at`.
  Stream<List<TimeEntry>> watchAll();

  /// Watches active time entries whose `started_at` falls in
  /// `[startInclusive, endExclusive)`.
  Stream<List<TimeEntry>> watchRange(
    DateTime startInclusive,
    DateTime endExclusive,
  );

  /// Creates a complete immutable time entry and enqueues a sync outbox entry.
  ///
  /// Throws [TimeEntryValidationException] without writing if `endedAt <=
  /// startedAt`, an entry with [id] already exists, or referenced `goalId` /
  /// `blockId` rows do not exist.
  Future<TimeEntry> create({
    String? id,
    required DateTime startedAt,
    required DateTime endedAt,
    String? goalId,
    String? blockId,
  });

  /// Soft-deletes an active time entry locally and enqueues a sync outbox
  /// entry. Calling delete on a missing or already-deleted entry is a no-op.
  Future<void> delete(String id);
}
