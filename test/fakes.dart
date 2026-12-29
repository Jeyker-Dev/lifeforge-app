import 'dart:async';

import 'package:lifeforge/features/areas/data/areas_remote.dart';
import 'package:lifeforge/features/auth/domain/auth.dart';
import 'package:lifeforge/features/day/data/time_blocks_remote.dart';
import 'package:lifeforge/features/day/domain/block_notification_scheduler.dart';
import 'package:lifeforge/features/goals/data/goal_actions_remote.dart';
import 'package:lifeforge/features/goals/data/goals_remote.dart';
import 'package:lifeforge/features/habits/data/habit_checks_remote.dart';
import 'package:lifeforge/features/habits/data/habits_remote.dart';
import 'package:lifeforge/features/review/data/weekly_reviews_remote.dart';
import 'package:lifeforge/features/tracking/data/time_entries_remote.dart';

class InMemoryTokenStore implements TokenStore {
  InMemoryTokenStore([this.tokens]);

  AuthTokens? tokens;

  @override
  Future<AuthTokens?> read() async => tokens;

  @override
  Future<void> save(AuthTokens tokens) async => this.tokens = tokens;

  @override
  Future<void> clear() async => tokens = null;
}

class FakeAuthGateway implements AuthGateway {
  AuthFailure? loginFailure;
  AuthFailure? refreshFailure;
  Completer<void>? refreshGate;
  int loginCalls = 0;
  int refreshCalls = 0;
  final List<String> loggedOut = [];
  final List<String> refreshedWith = [];

  @override
  Future<AuthTokens> login({
    required String email,
    required String password,
  }) async {
    loginCalls++;
    if (loginFailure != null) throw loginFailure!;
    return const AuthTokens(accessToken: 'access-1', refreshToken: 'refresh-1');
  }

  @override
  Future<AuthTokens> refresh(String refreshToken) async {
    refreshCalls++;
    refreshedWith.add(refreshToken);
    await refreshGate?.future;
    if (refreshFailure != null) throw refreshFailure!;
    return AuthTokens(
      accessToken: 'access-$refreshCalls-new',
      refreshToken: 'refresh-$refreshCalls-new',
    );
  }

  @override
  Future<void> logout(String refreshToken) async => loggedOut.add(refreshToken);
}

class FakeAreasRemote implements AreasRemote {
  Exception? putError;
  Exception? pullError;
  Completer<void>? putGate;
  final List<AreaPushPayload> pushed = [];
  final List<String?> pulledSince = [];
  final Map<String, RemoteArea> serverAreas = {};
  List<RemoteArea> pullResponseAreas = [];
  String? nextCursor;
  RemoteArea Function(AreaPushPayload payload)? onPut;
  void Function(String? since)? onPull;

  @override
  Future<RemoteArea> putArea(AreaPushPayload payload) async {
    pushed.add(payload);
    await putGate?.future;
    if (putError != null) throw putError!;
    if (onPut != null) return onPut!(payload);
    final saved = RemoteArea(
      id: payload.id,
      name: payload.name,
      color: payload.color,
      position: payload.position,
      updatedAt: payload.updatedAt,
      deletedAt: payload.deletedAt,
      serverUpdatedAt: '2026-11-24T12:05:00.000Z',
    );
    serverAreas[payload.id] = saved;
    return saved;
  }

  @override
  Future<AreasPullResponse> pullAreas({String? since}) async {
    pulledSince.add(since);
    onPull?.call(since);
    if (pullError != null) throw pullError!;
    return AreasPullResponse(areas: pullResponseAreas, cursor: nextCursor);
  }
}

class FakeGoalsRemote implements GoalsRemote {
  Exception? putError;
  Exception? pullError;
  Completer<void>? putGate;
  final List<GoalPushPayload> pushed = [];
  final List<String?> pulledSince = [];
  final Map<String, RemoteGoal> serverGoals = {};
  List<RemoteGoal> pullResponseGoals = [];
  String? nextCursor;
  RemoteGoal Function(GoalPushPayload payload)? onPut;
  void Function(String? since)? onPull;

  @override
  Future<RemoteGoal> putGoal(GoalPushPayload payload) async {
    pushed.add(payload);
    await putGate?.future;
    if (putError != null) throw putError!;
    if (onPut != null) return onPut!(payload);
    final saved = RemoteGoal(
      id: payload.id,
      areaId: payload.areaId,
      title: payload.title,
      why: payload.why,
      targetDate: payload.targetDate,
      metricCurrent: payload.metricCurrent,
      metricTarget: payload.metricTarget,
      metricUnit: payload.metricUnit,
      weeklyHoursTarget: payload.weeklyHoursTarget,
      status: payload.status,
      updatedAt: payload.updatedAt,
      deletedAt: payload.deletedAt,
      serverUpdatedAt: '2026-11-24T12:05:00.000Z',
    );
    serverGoals[payload.id] = saved;
    return saved;
  }

  @override
  Future<GoalsPullResponse> pullGoals({String? since}) async {
    pulledSince.add(since);
    onPull?.call(since);
    if (pullError != null) throw pullError!;
    return GoalsPullResponse(goals: pullResponseGoals, cursor: nextCursor);
  }
}

class FakeGoalActionsRemote implements GoalActionsRemote {
  Exception? putError;
  Exception? pullError;
  Completer<void>? putGate;
  final List<GoalActionPushPayload> pushed = [];
  final List<String?> pulledSince = [];
  final Map<String, RemoteGoalAction> serverActions = {};
  List<RemoteGoalAction> pullResponseActions = [];
  String? nextCursor;
  RemoteGoalAction Function(GoalActionPushPayload payload)? onPut;
  void Function(String? since)? onPull;

  @override
  Future<RemoteGoalAction> putGoalAction(GoalActionPushPayload payload) async {
    pushed.add(payload);
    await putGate?.future;
    if (putError != null) throw putError!;
    if (onPut != null) return onPut!(payload);
    final saved = RemoteGoalAction(
      id: payload.id,
      goalId: payload.goalId,
      title: payload.title,
      kind: payload.kind,
      done: payload.done,
      position: payload.position,
      updatedAt: payload.updatedAt,
      deletedAt: payload.deletedAt,
      serverUpdatedAt: '2026-11-24T12:05:00.000Z',
    );
    serverActions[payload.id] = saved;
    return saved;
  }

  @override
  Future<GoalActionsPullResponse> pullGoalActions({String? since}) async {
    pulledSince.add(since);
    onPull?.call(since);
    if (pullError != null) throw pullError!;
    return GoalActionsPullResponse(
      goalActions: pullResponseActions,
      cursor: nextCursor,
    );
  }
}

class FakeTimeBlocksRemote implements TimeBlocksRemote {
  Exception? putError;
  Exception? pullError;
  final List<TimeBlockPushPayload> pushed = [];
  final List<String?> pulledSince = [];
  List<RemoteTimeBlock> pullResponseBlocks = [];
  String? nextCursor;
  RemoteTimeBlock Function(TimeBlockPushPayload payload)? onPut;
  void Function(String? since)? onPull;

  @override
  Future<RemoteTimeBlock> putTimeBlock(TimeBlockPushPayload payload) async {
    pushed.add(payload);
    if (putError != null) throw putError!;
    if (onPut != null) return onPut!(payload);
    return RemoteTimeBlock(
      id: payload.id,
      date: payload.date,
      startAt: payload.startAt,
      endAt: payload.endAt,
      kind: payload.kind,
      goalId: payload.goalId,
      goalActionId: payload.goalActionId,
      protectedKind: payload.protectedKind,
      title: payload.title,
      note: payload.note,
      updatedAt: payload.updatedAt,
      deletedAt: payload.deletedAt,
      serverUpdatedAt: '2026-11-28T12:05:00.000Z',
    );
  }

  @override
  Future<TimeBlocksPullResponse> pullTimeBlocks({String? since}) async {
    pulledSince.add(since);
    onPull?.call(since);
    if (pullError != null) throw pullError!;
    return TimeBlocksPullResponse(
      timeBlocks: pullResponseBlocks,
      cursor: nextCursor,
    );
  }
}

class FakeTimeEntriesRemote implements TimeEntriesRemote {
  Exception? putError;
  Exception? pullError;
  final List<TimeEntryPushPayload> pushed = [];
  final List<String?> pulledSince = [];
  List<RemoteTimeEntry> pullResponseEntries = [];
  String? nextCursor;
  RemoteTimeEntry Function(TimeEntryPushPayload payload)? onPut;
  void Function(String? since)? onPull;

  @override
  Future<RemoteTimeEntry> putTimeEntry(TimeEntryPushPayload payload) async {
    pushed.add(payload);
    if (putError != null) throw putError!;
    if (onPut != null) return onPut!(payload);
    return RemoteTimeEntry(
      id: payload.id,
      startedAt: payload.startedAt,
      endedAt: payload.endedAt,
      goalId: payload.goalId,
      blockId: payload.blockId,
      updatedAt: payload.updatedAt,
      deletedAt: payload.deletedAt,
      serverUpdatedAt: '2026-11-28T12:05:00.000Z',
    );
  }

  @override
  Future<TimeEntriesPullResponse> pullTimeEntries({String? since}) async {
    pulledSince.add(since);
    onPull?.call(since);
    if (pullError != null) throw pullError!;
    return TimeEntriesPullResponse(
      timeEntries: pullResponseEntries,
      cursor: nextCursor,
    );
  }
}

class FakeHabitsRemote implements HabitsRemote {
  Exception? putError;
  Exception? pullError;
  final List<HabitPushPayload> pushed = [];
  final List<String?> pulledSince = [];
  List<RemoteHabit> pullResponseHabits = [];
  String? nextCursor;
  RemoteHabit Function(HabitPushPayload payload)? onPut;
  void Function(String? since)? onPull;

  @override
  Future<RemoteHabit> putHabit(HabitPushPayload payload) async {
    pushed.add(payload);
    if (putError != null) throw putError!;
    if (onPut != null) return onPut!(payload);
    return RemoteHabit(
      id: payload.id,
      goalId: payload.goalId,
      title: payload.title,
      frequencyPerWeek: payload.frequencyPerWeek,
      reminderTime: payload.reminderTime,
      status: payload.status,
      updatedAt: payload.updatedAt,
      deletedAt: payload.deletedAt,
      serverUpdatedAt: '2026-12-09T12:05:00.000Z',
    );
  }

  @override
  Future<HabitsPullResponse> pullHabits({String? since}) async {
    pulledSince.add(since);
    onPull?.call(since);
    if (pullError != null) throw pullError!;
    return HabitsPullResponse(habits: pullResponseHabits, cursor: nextCursor);
  }
}

class FakeHabitChecksRemote implements HabitChecksRemote {
  Exception? putError;
  Exception? pullError;
  final List<HabitCheckPushPayload> pushed = [];
  final List<String?> pulledSince = [];
  List<RemoteHabitCheck> pullResponseChecks = [];
  String? nextCursor;
  RemoteHabitCheck Function(HabitCheckPushPayload payload)? onPut;
  void Function(String? since)? onPull;

  @override
  Future<RemoteHabitCheck> putHabitCheck(HabitCheckPushPayload payload) async {
    pushed.add(payload);
    if (putError != null) throw putError!;
    if (onPut != null) return onPut!(payload);
    return RemoteHabitCheck(
      id: payload.id,
      habitId: payload.habitId,
      date: payload.date,
      updatedAt: payload.updatedAt,
      deletedAt: payload.deletedAt,
      serverUpdatedAt: '2026-12-09T12:05:00.000Z',
    );
  }

  @override
  Future<HabitChecksPullResponse> pullHabitChecks({String? since}) async {
    pulledSince.add(since);
    onPull?.call(since);
    if (pullError != null) throw pullError!;
    return HabitChecksPullResponse(
      habitChecks: pullResponseChecks,
      cursor: nextCursor,
    );
  }
}

class FakeWeeklyReviewsRemote implements WeeklyReviewsRemote {
  Exception? putError;
  Exception? pullError;
  final List<WeeklyReviewPushPayload> pushed = [];
  final List<String?> pulledSince = [];
  List<RemoteWeeklyReview> pullResponseReviews = [];
  String? nextCursor;
  RemoteWeeklyReview Function(WeeklyReviewPushPayload payload)? onPut;

  @override
  Future<RemoteWeeklyReview> putWeeklyReview(
    WeeklyReviewPushPayload payload,
  ) async {
    pushed.add(payload);
    if (putError != null) throw putError!;
    if (onPut != null) return onPut!(payload);
    return RemoteWeeklyReview(
      id: payload.id,
      weekStart: payload.weekStart,
      neglectedAreas: payload.neglectedAreas,
      lesson: payload.lesson,
      updatedAt: payload.updatedAt,
      deletedAt: payload.deletedAt,
      serverUpdatedAt: '2026-12-09T12:05:00.000Z',
    );
  }

  @override
  Future<WeeklyReviewsPullResponse> pullWeeklyReviews({String? since}) async {
    pulledSince.add(since);
    if (pullError != null) throw pullError!;
    return WeeklyReviewsPullResponse(
      weeklyReviews: pullResponseReviews,
      cursor: nextCursor,
    );
  }
}

class FakeLocalNotificationClient implements LocalNotificationClient {
  int initializeCalls = 0;
  int cancelAllCalls = 0;
  final Map<int, ScheduledBlockNotification> scheduled = {};
  final Map<int, ScheduledHabitNotification> scheduledHabits = {};

  @override
  Future<void> initialize() async {
    initializeCalls++;
  }

  @override
  Future<void> cancelAll() async {
    cancelAllCalls++;
    scheduled.clear();
    scheduledHabits.clear();
  }

  @override
  Future<void> cancel(int id) async {
    scheduled.remove(id);
    scheduledHabits.remove(id);
  }

  @override
  Future<void> schedule(ScheduledBlockNotification notification) async {
    scheduled[notification.id] = notification;
  }

  @override
  Future<void> scheduleHabit(ScheduledHabitNotification notification) async {
    scheduledHabits[notification.id] = notification;
  }

  @override
  Future<List<PendingLocalNotification>> pendingNotifications() async => [
    for (final block in scheduled.values)
      (id: block.id, payload: block.blockId),
    for (final habit in scheduledHabits.values)
      (
        id: habit.id,
        payload:
            '$habitNotificationPayloadPrefix${habit.habitId}:${habit.date}',
      ),
  ];
}
