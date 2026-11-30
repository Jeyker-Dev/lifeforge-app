import 'goal.dart';

/// Port for reading and mutating life goals in the local store.
///
/// Every local write stamps `updated_at` in UTC and records an outbox entry
/// so the sync service can push the change to the server.
abstract interface class GoalRepository {
  /// Watches all active (non-deleted) goals across all areas.
  Stream<List<Goal>> watchAll();

  /// Watches all active (non-deleted) goals belonging to [areaId].
  Stream<List<Goal>> watchByArea(String areaId);

  /// Creates or updates a goal and records a sync outbox entry.
  ///
  /// When [id] is omitted, a new client UUID is generated.
  Future<Goal> upsert({
    String? id,
    required String areaId,
    required String title,
    String? why,
    DateTime? targetDate,
    required double metricCurrent,
    required double metricTarget,
    required String metricUnit,
    required double weeklyHoursTarget,
    GoalStatus status = GoalStatus.active,
  });

  /// Soft-deletes a goal, all of its active actions, and its active future
  /// time blocks (`start_at > deleted_at`) locally in one transaction,
  /// enqueueing separate outbox entries for each. Past blocks and all time
  /// entries are preserved.
  Future<void> delete(String id);
}
