import 'package:flutter_test/flutter_test.dart';
import 'package:lifeforge/features/areas/domain/area.dart';
import 'package:lifeforge/features/goals/domain/goal.dart';
import 'package:lifeforge/features/habits/domain/habit.dart';
import 'package:lifeforge/features/habits/domain/habit_check.dart';
import 'package:lifeforge/features/review/domain/weekly_achievements.dart';
import 'package:lifeforge/features/tracking/domain/time_entry.dart';
import 'package:lifeforge/features/week/domain/weekly_summary.dart';

void main() {
  // Monday 2026-11-30 .. Sunday 2026-12-06.
  final week = weekRangeForLocalDate(DateTime.utc(2026, 12, 2));
  DateTime identity(DateTime d) => d;
  final t0 = DateTime.utc(2026, 12, 2);

  final area = Area(
    id: 'a1',
    name: 'Salud',
    color: '#E07A5F',
    position: 0,
    updatedAt: t0,
  );

  Goal goal(
    String id, {
    double target = 2,
    GoalStatus status = GoalStatus.active,
    DateTime? updatedAt,
  }) => Goal(
    id: id,
    areaId: 'a1',
    title: 'Meta $id',
    weeklyHoursTarget: target,
    status: status,
    updatedAt: updatedAt ?? DateTime.utc(2026, 1, 1),
  );

  TimeEntry entry(String goalId, Duration d) => TimeEntry(
    id: 'e-$goalId',
    startedAt: DateTime.utc(2026, 12, 2, 10),
    endedAt: DateTime.utc(2026, 12, 2, 10).add(d),
    goalId: goalId,
    updatedAt: t0,
  );

  HabitCheck check(String habitId, DateTime date) => HabitCheck(
    id: '$habitId-$date',
    habitId: habitId,
    date: date,
    updatedAt: t0,
  );

  Habit habit(String id, {HabitStatus status = HabitStatus.active}) => Habit(
    id: id,
    goalId: 'g1',
    title: 'Hábito $id',
    frequencyPerWeek: 1,
    status: status,
    updatedAt: t0,
  );

  List<WeeklyAchievement> compute({
    required List<Goal> goals,
    List<TimeEntry> entries = const [],
    List<Habit> habits = const [],
    List<HabitCheck> checks = const [],
  }) {
    final summary = computeWeeklySummary(
      week: week,
      areas: [area],
      goals: goals,
      blocks: const [],
      entries: entries,
      toLocal: identity,
    );
    return computeWeeklyAchievements(
      summary: summary,
      goals: goals,
      habits: habits,
      checks: checks,
      toLocal: identity,
    );
  }

  test('no data yields no achievements', () {
    expect(compute(goals: const []), isEmpty);
  });

  test('(a) goal reaching its weekly hours target is an achievement', () {
    final result = compute(
      goals: [goal('g1'), goal('g2')],
      entries: [
        entry('g1', const Duration(hours: 2, minutes: 30)),
        entry('g2', const Duration(hours: 1)),
      ],
    );
    expect(result, hasLength(1));
    expect(result.single.kind, AchievementKind.goalHoursReached);
    expect(result.single.title, 'Meta g1');
  });

  test('(a) goal without a target never counts', () {
    final result = compute(
      goals: [goal('g1', target: 0)],
      entries: [entry('g1', const Duration(hours: 1))],
    );
    expect(result, isEmpty);
  });

  test('(b) habit with a 2-week streak counts, 1-week streak does not', () {
    final twoWeeks = [
      check('h1', DateTime.utc(2026, 12, 1)),
      check('h1', DateTime.utc(2026, 11, 24)),
    ];
    final oneWeek = [check('h2', DateTime.utc(2026, 12, 1))];
    final result = compute(
      goals: const [],
      habits: [habit('h1'), habit('h2')],
      checks: [...twoWeeks, ...oneWeek],
    );
    expect(result, hasLength(1));
    expect(result.single.kind, AchievementKind.habitStreak);
    expect(result.single.title, 'Hábito h1');
    expect(result.single.detail, 'Racha: 2 semanas');
  });

  test('(b) paused habits are ignored', () {
    final result = compute(
      goals: const [],
      habits: [habit('h1', status: HabitStatus.paused)],
      checks: [
        check('h1', DateTime.utc(2026, 12, 1)),
        check('h1', DateTime.utc(2026, 11, 24)),
      ],
    );
    expect(result, isEmpty);
  });

  test('(b) check-ins after the reviewed week are ignored', () {
    final result = compute(
      goals: const [],
      habits: [habit('h1')],
      checks: [
        check('h1', DateTime.utc(2026, 12, 8)),
        check('h1', DateTime.utc(2026, 12, 15)),
      ],
    );
    expect(result, isEmpty);
  });

  test('(c) goal completed this week counts, other weeks do not', () {
    final result = compute(
      goals: [
        goal(
          'g1',
          status: GoalStatus.completed,
          updatedAt: DateTime.utc(2026, 12, 3),
        ),
        goal(
          'g2',
          status: GoalStatus.completed,
          updatedAt: DateTime.utc(2026, 11, 20),
        ),
        goal('g3', updatedAt: DateTime.utc(2026, 12, 3)),
      ],
    );
    expect(result, hasLength(1));
    expect(result.single.kind, AchievementKind.goalCompleted);
    expect(result.single.title, 'Meta g1');
  });
}
