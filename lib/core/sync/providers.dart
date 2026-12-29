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
import '../../features/habits/data/drift_habit_check_repository.dart';
import '../../features/habits/data/drift_habit_repository.dart';
import '../../features/habits/data/habit_checks_remote.dart';
import '../../features/habits/data/habits_remote.dart';
import '../../features/habits/domain/habit.dart';
import '../../features/habits/domain/habit_check.dart';
import '../../features/habits/domain/habit_check_repository.dart';
import '../../features/habits/domain/habit_notification_scheduler.dart';
import '../../features/habits/domain/habit_repository.dart';
import '../../features/review/data/drift_weekly_review_repository.dart';
import '../../features/review/data/weekly_reviews_remote.dart';
import '../../features/review/domain/weekly_review.dart';
import '../../features/review/domain/weekly_review_repository.dart';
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

final habitsRemoteProvider = Provider<HabitsRemote>(
  (ref) => HttpHabitsRemote(ref.watch(apiClientProvider)),
);

final habitChecksRemoteProvider = Provider<HabitChecksRemote>(
  (ref) => HttpHabitChecksRemote(ref.watch(apiClientProvider)),
);

final weeklyReviewsRemoteProvider = Provider<WeeklyReviewsRemote>(
  (ref) => HttpWeeklyReviewsRemote(ref.watch(apiClientProvider)),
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

final habitNotificationSchedulerProvider = Provider<HabitNotificationScheduler>(
  (ref) => HabitNotificationScheduler(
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
    habitsRemote: ref.watch(habitsRemoteProvider),
    habitChecksRemote: ref.watch(habitChecksRemoteProvider),
    weeklyReviewsRemote: ref.watch(weeklyReviewsRemoteProvider),
    timeBlocksRemote: ref.watch(timeBlocksRemoteProvider),
    timeEntriesRemote: ref.watch(timeEntriesRemoteProvider),
    onTimeBlocksPulled: () =>
        ref.read(blockNotificationSchedulerProvider).rescheduleAll(),
    onHabitsPulled: () =>
        ref.read(habitNotificationSchedulerProvider).rescheduleAll(),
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
  final habitScheduler = ref.watch(habitNotificationSchedulerProvider);
  return DriftGoalRepository(
    db,
    onWrite: () => unawaited(sync.syncAll()),
    onBlocksChanged: scheduler.rescheduleAll,
    onHabitsChanged: habitScheduler.rescheduleAll,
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

final habitRepositoryProvider = Provider<HabitRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final sync = ref.watch(syncServiceProvider);
  final scheduler = ref.watch(habitNotificationSchedulerProvider);
  return DriftHabitRepository(
    db,
    onWrite: () => unawaited(sync.syncAll()),
    onHabitsChanged: scheduler.rescheduleAll,
  );
});

final habitCheckRepositoryProvider = Provider<HabitCheckRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final sync = ref.watch(syncServiceProvider);
  final scheduler = ref.watch(habitNotificationSchedulerProvider);
  return DriftHabitCheckRepository(
    db,
    onWrite: () => unawaited(sync.syncAll()),
    onChecksChanged: scheduler.rescheduleAll,
  );
});

final weeklyReviewRepositoryProvider = Provider<WeeklyReviewRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final sync = ref.watch(syncServiceProvider);
  return DriftWeeklyReviewRepository(
    db,
    onWrite: () => unawaited(sync.syncAll()),
  );
});

final weeklyReviewsStreamProvider = StreamProvider<List<WeeklyReview>>(
  (ref) => ref.watch(weeklyReviewRepositoryProvider).watchAll(),
);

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

final goalActionCountsStreamProvider =
    StreamProvider<Map<String, ({int done, int total})>>(
      (ref) => ref.watch(goalActionRepositoryProvider).watchCountsByGoal(),
    );

final habitsByGoalStreamProvider = StreamProvider.family<List<Habit>, String>(
  (ref, goalId) => ref.watch(habitRepositoryProvider).watchByGoal(goalId),
);

final habitsStreamProvider = StreamProvider<List<Habit>>(
  (ref) => ref.watch(habitRepositoryProvider).watchAll(),
);

final habitChecksStreamProvider = StreamProvider<List<HabitCheck>>(
  (ref) => ref.watch(habitCheckRepositoryProvider).watchAll(),
);

final habitChecksByGoalStreamProvider =
    StreamProvider.family<List<HabitCheck>, String>(
      (ref, goalId) =>
          ref.watch(habitCheckRepositoryProvider).watchByGoal(goalId),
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

Stream<List<TimeBlock>> _watchWeekTimeBlocks(Ref ref, WeekRange week) {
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
}

Stream<List<TimeEntry>> _watchWeekTimeEntries(Ref ref, WeekRange week) {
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
}

/// Watches planned time blocks across a padded +/- 1 day window around [week]
/// so [computeWeeklySummary] can assign blocks using local start time (A3, A4).
final weeklyTimeBlocksForWeekProvider =
    StreamProvider.family<List<TimeBlock>, WeekRange>(
      (ref, week) => _watchWeekTimeBlocks(ref, week),
    );

/// Watches active time entries whose `started_at` falls in [week] in the
/// phone's local time zone (A1, A3, A4).
final weeklyTimeEntriesForWeekProvider =
    StreamProvider.family<List<TimeEntry>, WeekRange>(
      (ref, week) => _watchWeekTimeEntries(ref, week),
    );

WeeklySummary _buildWeekSummary(
  Ref ref,
  WeekRange week,
  AsyncValue<List<TimeBlock>> blocksAsync,
  AsyncValue<List<TimeEntry>> entriesAsync,
) {
  final areas = ref.watch(areasStreamProvider).value ?? const <Area>[];
  final goals = ref.watch(goalsStreamProvider).value ?? const <Goal>[];
  final blocks = blocksAsync.value ?? const <TimeBlock>[];
  final entries = entriesAsync.value ?? const <TimeEntry>[];
  return computeWeeklySummary(
    week: week,
    areas: areas,
    goals: goals,
    blocks: blocks,
    entries: entries,
  );
}

/// Computes the reactive [WeeklySummary] for [week] (S6).
final weekSummaryProvider = Provider.family<WeeklySummary, WeekRange>(
  (ref, week) => _buildWeekSummary(
    ref,
    week,
    ref.watch(weeklyTimeBlocksForWeekProvider(week)),
    ref.watch(weeklyTimeEntriesForWeekProvider(week)),
  ),
);

/// Watches planned time blocks for the current week (A3, A4).
final weeklyTimeBlocksStreamProvider = StreamProvider<List<TimeBlock>>(
  (ref) => _watchWeekTimeBlocks(ref, ref.watch(currentWeekRangeProvider)),
);

/// Watches active time entries for the current week (A1, A3, A4).
final weeklyTimeEntriesStreamProvider = StreamProvider<List<TimeEntry>>(
  (ref) => _watchWeekTimeEntries(ref, ref.watch(currentWeekRangeProvider)),
);

/// Computes the reactive [WeeklySummary] for the current week (S6).
final currentWeekSummaryProvider = Provider<WeeklySummary>((ref) {
  final week = ref.watch(currentWeekRangeProvider);
  return _buildWeekSummary(
    ref,
    week,
    ref.watch(weeklyTimeBlocksStreamProvider),
    ref.watch(weeklyTimeEntriesStreamProvider),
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
  unawaited(ref.read(habitNotificationSchedulerProvider).rescheduleAll());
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
