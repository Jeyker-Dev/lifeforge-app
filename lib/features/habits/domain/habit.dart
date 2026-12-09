/// Maximum allowed length for a habit's trimmed title (S2).
const maxHabitTitleLength = 200;

/// Minimum weekly target frequency for a habit (S2).
const minHabitFrequency = 1;

/// Maximum weekly target frequency for a habit (S2).
const maxHabitFrequency = 7;

/// 24-hour `HH:mm` pattern accepted for habit reminder times (S2).
final RegExp habitReminderTimePattern = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

/// Lifecycle status of a [Habit] (`active` or `paused`, S2).
enum HabitStatus {
  active('active'),
  paused('paused');

  const HabitStatus(this.value);

  /// Wire value expected by the LifeForge API (`active` or `paused`).
  final String value;

  static HabitStatus fromValue(String value) => switch (value) {
    'active' => HabitStatus.active,
    'paused' => HabitStatus.paused,
    _ => throw FormatException('Unknown habit status: $value'),
  };
}

/// Reason a local habit write failed domain validation.
enum HabitValidationReason {
  emptyTitle,
  titleTooLong,
  invalidFrequency,
  invalidReminderTime,
}

/// Thrown when a habit write violates domain constraints (S2).
class HabitValidationException implements Exception {
  const HabitValidationException(this.reason);

  final HabitValidationReason reason;

  @override
  String toString() => 'HabitValidationException($reason)';
}

/// Validates and normalizes habit inputs before persisting (S2).
String validateHabitInputs({
  required String title,
  required int frequencyPerWeek,
  String? reminderTime,
}) {
  final trimmed = title.trim();
  if (trimmed.isEmpty) {
    throw const HabitValidationException(HabitValidationReason.emptyTitle);
  }
  if (trimmed.length > maxHabitTitleLength) {
    throw const HabitValidationException(HabitValidationReason.titleTooLong);
  }
  if (frequencyPerWeek < minHabitFrequency ||
      frequencyPerWeek > maxHabitFrequency) {
    throw const HabitValidationException(
      HabitValidationReason.invalidFrequency,
    );
  }
  if (reminderTime != null &&
      !habitReminderTimePattern.hasMatch(reminderTime)) {
    throw const HabitValidationException(
      HabitValidationReason.invalidReminderTime,
    );
  }
  return trimmed;
}

/// A recurring habit linked to a [Goal] with a weekly frequency target (S2).
class Habit {
  const Habit({
    required this.id,
    required this.goalId,
    required this.title,
    required this.frequencyPerWeek,
    this.reminderTime,
    required this.status,
    required this.updatedAt,
    this.deletedAt,
    this.serverUpdatedAt,
    this.pendingSync = false,
  });

  final String id;
  final String goalId;
  final String title;
  final int frequencyPerWeek;
  final String? reminderTime;
  final HabitStatus status;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final DateTime? serverUpdatedAt;

  /// True when the habit has a pending entry in the local sync outbox.
  final bool pendingSync;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Habit &&
          id == other.id &&
          goalId == other.goalId &&
          title == other.title &&
          frequencyPerWeek == other.frequencyPerWeek &&
          reminderTime == other.reminderTime &&
          status == other.status &&
          updatedAt == other.updatedAt &&
          deletedAt == other.deletedAt &&
          serverUpdatedAt == other.serverUpdatedAt &&
          pendingSync == other.pendingSync;

  @override
  int get hashCode => Object.hash(
    id,
    goalId,
    title,
    frequencyPerWeek,
    reminderTime,
    status,
    updatedAt,
    deletedAt,
    serverUpdatedAt,
    pendingSync,
  );
}
