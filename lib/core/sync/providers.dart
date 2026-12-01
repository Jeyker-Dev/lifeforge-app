import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/areas/data/areas_remote.dart';
import '../../features/areas/data/drift_area_repository.dart';
import '../../features/areas/domain/area.dart';
import '../../features/areas/domain/area_repository.dart';
import '../../features/auth/domain/auth.dart';
import '../../features/auth/presentation/auth_controller.dart';
import '../../features/day/data/drift_time_block_repository.dart';
import '../../features/day/data/flutter_local_notification_client.dart';
import '../../features/day/data/time_blocks_remote.dart';
import '../../features/day/domain/block_notification_scheduler.dart';
import '../../features/day/domain/time_block.dart';
import '../../features/day/domain/time_block_repository.dart';
import '../../features/goals/data/drift_goal_action_repository.dart';
import '../../features/goals/data/drift_goal_repository.dart';
import '../../features/goals/data/goal_actions_remote.dart';
import '../../features/goals/data/goals_remote.dart';
import '../../features/goals/domain/goal.dart';
import '../../features/goals/domain/goal_action.dart';
import '../../features/goals/domain/goal_action_repository.dart';
import '../../features/goals/domain/goal_repository.dart';
import '../../features/tracking/data/drift_running_timer_repository.dart';
import '../../features/tracking/data/drift_time_entry_repository.dart';
import '../../features/tracking/data/time_entries_remote.dart';
import '../../features/tracking/domain/running_timer.dart';
import '../../features/tracking/domain/running_timer_repository.dart';
import '../../features/tracking/domain/time_entry.dart';
import '../../features/tracking/domain/time_entry_repository.dart';
import '../../features/week/domain/weekly_summary.dart';
import '../db/database_provider.dart';
import '../network/providers.dart';
import 'sync_service.dart';

final areasRemoteProvider = Provider<AreasRemote>(
  (ref) => HttpAreasRemote(ref.watch(apiClientProvider)),
);

final goalsRemoteProvider = Provider<GoalsRemote>(
  (ref) => HttpGoalsRemote(ref.watch(apiClientProvider)),
);

final goalActionsRemoteProvider = Provider<GoalActionsRemote>(
  (ref) => HttpGoalActionsRemote(ref.watch(apiClientProvider)),
);

final timeBlocksRemoteProvider = Provider<TimeBlocksRemote>(
  (ref) => HttpTimeBlocksRemote(ref.watch(apiClientProvider)),
);

final timeEntriesRemoteProvider = Provider<TimeEntriesRemote>(
  (ref) => HttpTimeEntriesRemote(ref.watch(apiClientProvider)),
);

final localNotificationClientProvider = Provider<LocalNotificationClient>(
  (ref) => FlutterLocalNotificationClient(),
);

final blockNotificationSchedulerProvider = Provider<BlockNotificationScheduler>(
  (ref) => BlockNotificationScheduler(
    ref.watch(appDatabaseProvider),
    ref.watch(localNotificationClientProvider),
    clock: ref.watch(nowUtcProvider),
  ),
);

final syncServiceProvider = Provider<SyncService>(
  (ref) => SyncService(
    ref.watch(appDatabaseProvider),
    ref.watch(areasRemoteProvider),
    goalsRemote: ref.watch(goalsRemoteProvider),
    goalActionsRemote: ref.watch(goalActionsRemoteProvider),
    timeBlocksRemote: ref.watch(timeBlocksRemoteProvider),
    timeEntriesRemote: ref.watch(timeEntriesRemoteProvider),
    onTimeBlocksPulled: () =>
        ref.read(blockNotificationSchedulerProvider).rescheduleAll(),
  ),
);

final areaRepositoryProvider = Provider<AreaRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final sync = ref.watch(syncServiceProvider);
  return DriftAreaRepository(db, onWrite: () => unawaited(sync.syncAll()));
});

final goalRepositoryProvider = Provider<GoalRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final sync = ref.watch(syncServiceProvider);
  final scheduler = ref.watch(blockNotificationSchedulerProvider);
  return DriftGoalRepository(
    db,
    onWrite: () => unawaited(sync.syncAll()),
    onBlocksChanged: scheduler.rescheduleAll,
  );
});

final goalActionRepositoryProvider = Provider<GoalActionRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final sync = ref.watch(syncServiceProvider);
  return DriftGoalActionRepository(
    db,
    onWrite: () => unawaited(sync.syncAll()),
  );
});

final timeBlockRepositoryProvider = Provider<TimeBlockRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final sync = ref.watch(syncServiceProvider);
  final scheduler = ref.watch(blockNotificationSchedulerProvider);
  return DriftTimeBlockRepository(
    db,
    onWrite: () => unawaited(sync.syncAll()),
    onBlocksChanged: scheduler.rescheduleAll,
  );
});

final timeEntryRepositoryProvider = Provider<TimeEntryRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final sync = ref.watch(syncServiceProvider);
  final now = ref.watch(nowUtcProvider);
  return DriftTimeEntryRepository(
    db,
    clock: now,
    onWrite: () => unawaited(sync.syncAll()),
  );
});

final runningTimerRepositoryProvider = Provider<RunningTimerRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final now = ref.watch(nowUtcProvider);
  return DriftRunningTimerRepository(db, clock: now);
});

final areasStreamProvider = StreamProvider<List<Area>>(
  (ref) => ref.watch(areaRepositoryProvider).watchAll(),
);

final goalsStreamProvider = StreamProvider<List<Goal>>(
  (ref) => ref.watch(goalRepositoryProvider).watchAll(),
);

final goalActionsStreamProvider =
    StreamProvider.family<List<GoalAction>, String>(
      (ref, goalId) =>
          ref.watch(goalActionRepositoryProvider).watchByGoal(goalId),
    );

final timeBlocksByDateStreamProvider =
    StreamProvider.family<List<TimeBlock>, DateTime>(
      (ref, date) => ref.watch(timeBlockRepositoryProvider).watchByDate(date),
    );

/// Provides the current local calendar date (midnight), overridable in tests.
final todayDateProvider = Provider<DateTime>((ref) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
});

final timeEntriesStreamProvider = StreamProvider<List<TimeEntry>>(
  (ref) => ref.watch(timeEntryRepositoryProvider).watchAll(),
);

final timeEntriesByDateStreamProvider =
    StreamProvider.family<List<TimeEntry>, DateTime>((ref, date) {
      final dayStart = DateTime(date.year, date.month, date.day).toUtc();
      final dayEnd = DateTime(date.year, date.month, date.day + 1).toUtc();
      return ref
          .watch(timeEntryRepositoryProvider)
          .watchRange(dayStart, dayEnd);
    });

final activeTimerStreamProvider = StreamProvider<RunningTimer?>(
  (ref) => ref.watch(runningTimerRepositoryProvider).watchActive(),
);

/// Current Monday-to-Sunday [WeekRange] based on [todayDateProvider] (A1, A3).
final currentWeekRangeProvider = Provider<WeekRange>(
  (ref) => weekRangeForLocalDate(ref.watch(todayDateProvider)),
);

/// Watches planned time blocks across a padded +/- 1 day window around the
/// current week so [computeWeeklySummary] can assign blocks using local start
/// time (A3, A4).
final weeklyTimeBlocksStreamProvider = StreamProvider<List<TimeBlock>>((ref) {
  final week = ref.watch(currentWeekRangeProvider);
  final padStart = DateTime.utc(
    week.startDate.year,
    week.startDate.month,
    week.startDate.day - 1,
  );
  final padEnd = DateTime.utc(
    week.endDateInclusive.year,
    week.endDateInclusive.month,
    week.endDateInclusive.day + 1,
  );
  return ref.watch(timeBlockRepositoryProvider).watchRange(padStart, padEnd);
});

/// Watches active time entries whose `started_at` falls in the current local
/// Monday-to-Sunday week (A1, A3, A4).
final weeklyTimeEntriesStreamProvider = StreamProvider<List<TimeEntry>>((ref) {
  final week = ref.watch(currentWeekRangeProvider);
  final startUtc = DateTime(
    week.startDate.year,
    week.startDate.month,
    week.startDate.day,
  ).toUtc();
  final endUtc = DateTime(
    week.endDateExclusive.year,
    week.endDateExclusive.month,
    week.endDateExclusive.day,
  ).toUtc();
  return ref.watch(timeEntryRepositoryProvider).watchRange(startUtc, endUtc);
});

/// Computes the reactive [WeeklySummary] for the current week (S6).
final currentWeekSummaryProvider = Provider<WeeklySummary>((ref) {
  final week = ref.watch(currentWeekRangeProvider);
  final areas = ref.watch(areasStreamProvider).value ?? const <Area>[];
  final goals = ref.watch(goalsStreamProvider).value ?? const <Goal>[];
  final blocks =
      ref.watch(weeklyTimeBlocksStreamProvider).value ?? const <TimeBlock>[];
  final entries =
      ref.watch(weeklyTimeEntriesStreamProvider).value ?? const <TimeEntry>[];
  return computeWeeklySummary(
    week: week,
    areas: areas,
    goals: goals,
    blocks: blocks,
    entries: entries,
  );
});

/// Provides a UTC clock callback, overridable in tests.
final nowUtcProvider = Provider<DateTime Function()>(
  (ref) =>
      () => DateTime.now().toUtc(),
);

/// Emits connectivity transitions from [Connectivity.onConnectivityChanged].
final connectivityStreamProvider = StreamProvider<List<ConnectivityResult>>(
  (ref) => Connectivity().onConnectivityChanged,
);

/// Triggers [SyncService.syncAll] when signed in at startup and whenever
/// connectivity returns.
final syncTriggerProvider = Provider<void>((ref) {
  final auth = ref.watch(authControllerProvider).value;
  if (auth != AuthStatus.signedIn) return;

  unawaited(ref.read(blockNotificationSchedulerProvider).rescheduleAll());
  final sync = ref.watch(syncServiceProvider);
  unawaited(sync.syncAll());

  ref.listen<AsyncValue<List<ConnectivityResult>>>(connectivityStreamProvider, (
    previous,
    next,
  ) {
    final results = next.value;
    if (results == null) return;
    final isOnline = results.any((r) => r != ConnectivityResult.none);
    if (isOnline) {
      unawaited(sync.syncAll());
    }
  });
});
