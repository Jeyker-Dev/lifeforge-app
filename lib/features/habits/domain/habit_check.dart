/// A daily completion check-in for a [Habit] on a calendar [date] (S3).
class HabitCheck {
  const HabitCheck({
    required this.id,
    required this.habitId,
    required this.date,
    required this.updatedAt,
    this.deletedAt,
    this.serverUpdatedAt,
    this.pendingSync = false,
  });

  final String id;
  final String habitId;

  /// Normalized UTC midnight calendar date (`YYYY-MM-DD`).
  final DateTime date;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final DateTime? serverUpdatedAt;

  /// True when the check-in has a pending entry in the local sync outbox.
  final bool pendingSync;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HabitCheck &&
          id == other.id &&
          habitId == other.habitId &&
          date == other.date &&
          updatedAt == other.updatedAt &&
          deletedAt == other.deletedAt &&
          serverUpdatedAt == other.serverUpdatedAt &&
          pendingSync == other.pendingSync;

  @override
  int get hashCode => Object.hash(
    id,
    habitId,
    date,
    updatedAt,
    deletedAt,
    serverUpdatedAt,
    pendingSync,
  );
}
