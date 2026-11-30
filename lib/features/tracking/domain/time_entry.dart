/// Domain validation failure reasons for [TimeEntry] writes.
enum TimeEntryValidationReason {
  invalidTimeRange,
  goalNotFound,
  blockNotFound,
  immutableEntry,
}

/// Thrown when a local [TimeEntry] write violates a domain or API rule.
class TimeEntryValidationException implements Exception {
  const TimeEntryValidationException(this.reason, this.message);

  final TimeEntryValidationReason reason;
  final String message;

  @override
  String toString() => 'TimeEntryValidationException($reason): $message';
}

/// An immutable record of actual time spent, synced offline-first with the API.
class TimeEntry {
  const TimeEntry({
    required this.id,
    required this.startedAt,
    required this.endedAt,
    this.goalId,
    this.blockId,
    required this.updatedAt,
    this.deletedAt,
    this.serverUpdatedAt,
    this.pendingSync = false,
  });

  final String id;
  final DateTime startedAt;
  final DateTime endedAt;
  final String? goalId;
  final String? blockId;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final DateTime? serverUpdatedAt;

  /// True when the entry has a pending entry in the local sync outbox.
  final bool pendingSync;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TimeEntry &&
          id == other.id &&
          startedAt == other.startedAt &&
          endedAt == other.endedAt &&
          goalId == other.goalId &&
          blockId == other.blockId &&
          updatedAt == other.updatedAt &&
          deletedAt == other.deletedAt &&
          serverUpdatedAt == other.serverUpdatedAt &&
          pendingSync == other.pendingSync;

  @override
  int get hashCode => Object.hash(
    id,
    startedAt,
    endedAt,
    goalId,
    blockId,
    updatedAt,
    deletedAt,
    serverUpdatedAt,
    pendingSync,
  );
}
