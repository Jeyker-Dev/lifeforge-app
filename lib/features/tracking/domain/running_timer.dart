/// Thrown when starting a timer while another timer is already running.
class RunningTimerAlreadyActiveException implements Exception {
  const RunningTimerAlreadyActiveException();

  @override
  String toString() =>
      'RunningTimerAlreadyActiveException: A timer is already running.';
}

/// Thrown when stopping a timer while no timer is running.
class RunningTimerNotActiveException implements Exception {
  const RunningTimerNotActiveException();

  @override
  String toString() =>
      'RunningTimerNotActiveException: No running timer to stop.';
}

/// Local-only active stopwatch state persisted on the device (S3).
class RunningTimer {
  const RunningTimer({
    required this.id,
    required this.startedAt,
    this.goalId,
    this.blockId,
  });

  final String id;
  final DateTime startedAt;
  final String? goalId;
  final String? blockId;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RunningTimer &&
          id == other.id &&
          startedAt == other.startedAt &&
          goalId == other.goalId &&
          blockId == other.blockId;

  @override
  int get hashCode => Object.hash(id, startedAt, goalId, blockId);
}

/// Snapshot returned when stopping a [RunningTimer] so the caller can persist
/// an immutable [TimeEntry].
class CompletedRunningTimer {
  const CompletedRunningTimer({
    required this.startedAt,
    required this.endedAt,
    this.goalId,
    this.blockId,
  });

  final DateTime startedAt;
  final DateTime endedAt;
  final String? goalId;
  final String? blockId;
}
