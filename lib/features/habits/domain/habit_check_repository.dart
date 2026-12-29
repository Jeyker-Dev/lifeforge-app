import 'habit_check.dart';

/// Port for reading and toggling daily habit check-ins in the local store (S3).
abstract interface class HabitCheckRepository {
  /// Watches active (non-deleted) check-ins for [habitId].
  Stream<List<HabitCheck>> watchByHabit(String habitId);

  /// Watches active check-ins across all visible habits belonging to [goalId].
  /// Watches all active check-ins across every habit.
  Stream<List<HabitCheck>> watchAll();

  Stream<List<HabitCheck>> watchByGoal(String goalId);

  /// Marks [date] as completed for [habitId], reusing any soft-deleted row for
  /// the same `(habitId, date)` pair to preserve uniqueness (S3).
  Future<HabitCheck> checkIn({required String habitId, required DateTime date});

  /// Soft-deletes the active check-in for [habitId] on [date], if present.
  Future<void> uncheck({required String habitId, required DateTime date});

  /// Toggles the check-in for [habitId] on [date] and returns `true` if checked
  /// in or `false` if unchecked.
  Future<bool> toggle({required String habitId, required DateTime date});
}
