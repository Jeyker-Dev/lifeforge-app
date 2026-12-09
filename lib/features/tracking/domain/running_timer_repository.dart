import 'running_timer.dart';

/// Port for the local-only running stopwatch persisted on the device (S3).
///
/// The running timer is never synced; only the completed [TimeEntry] created
/// when stopping enters the sync outbox.
abstract interface class RunningTimerRepository {
  /// Watches the currently running timer, or `null` when idle.
  Stream<RunningTimer?> watchActive();

  /// Reads the currently running timer, or `null` when idle.
  Future<RunningTimer?> getActive();

  /// Starts a local timer. Throws [RunningTimerAlreadyActiveException] if a
  /// timer is already running.
  Future<RunningTimer> start({String? goalId, String? blockId});

  /// Stops and clears the active timer, returning its [CompletedRunningTimer]
  /// snapshot using [endedAt] (defaulting to current UTC time). Throws
  /// [RunningTimerNotActiveException] when no timer is active.
  Future<CompletedRunningTimer> stop({DateTime? endedAt});
}
