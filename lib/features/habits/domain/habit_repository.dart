import 'habit.dart';

/// Port for reading and mutating recurring habits in the local store.
///
/// Habits belonging to a soft-deleted goal are hidden in streams (S7).
abstract interface class HabitRepository {
  /// Watches all active habits whose goal is not soft-deleted.
  Stream<List<Habit>> watchAll();

  /// Watches all active habits belonging to [goalId] (hidden if goal deleted).
  Stream<List<Habit>> watchByGoal(String goalId);

  /// Creates or updates a habit and records a sync outbox entry.
  ///
  /// When [id] is omitted, a new client UUID is generated.
  Future<Habit> upsert({
    String? id,
    required String goalId,
    required String title,
    required int frequencyPerWeek,
    String? reminderTime,
    HabitStatus status = HabitStatus.active,
  });

  /// Soft-deletes a habit locally and records a sync outbox entry.
  Future<void> delete(String id);
}
