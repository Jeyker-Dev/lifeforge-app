import 'time_block.dart';

/// Port for reading and mutating planned time blocks in the local store.
///
/// Every write validates API rules locally before persisting, stamps
/// `updated_at` in UTC, and records a sync outbox entry.
abstract interface class TimeBlockRepository {
  /// Watches all active (non-deleted) time blocks for calendar [date],
  /// ordered by `start_at` ascending.
  Stream<List<TimeBlock>> watchByDate(DateTime date);

  /// Watches all active time blocks whose calendar date is within
  /// `[startDate, endDate]` inclusive, ordered by `date` and `start_at`.
  Stream<List<TimeBlock>> watchRange(DateTime startDate, DateTime endDate);

  /// Creates or updates a time block and enqueues a sync outbox entry.
  ///
  /// Throws [TimeBlockValidationException] without writing if the block
  /// violates time-range, kind, goal/action ownership, or same-day overlap
  /// rules.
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
  });

  /// Soft-deletes a time block locally and enqueues a sync outbox entry.
  Future<void> delete(String id);

  /// Copies all active time blocks from [sourceDate] to [targetDate] as new,
  /// independent blocks in a single transaction.
  ///
  /// Aborts with zero writes or outbox entries and throws
  /// [TimeBlockCopyConflictException] for the first conflicting block if any
  /// block overlaps an existing block on [targetDate] or references a missing,
  /// deleted, or mismatched goal/action.
  Future<List<TimeBlock>> copyDay({
    required DateTime sourceDate,
    required DateTime targetDate,
  });
}
