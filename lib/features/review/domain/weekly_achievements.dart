import '../../goals/domain/goal.dart';
import '../../habits/domain/habit.dart';
import '../../habits/domain/habit_check.dart';
import '../../habits/domain/habit_streak.dart';
import '../../week/domain/weekly_summary.dart';

/// Minimum consecutive weeks for a habit streak to count as an achievement.
const minAchievementStreakWeeks = 2;

/// Kind of win shown under "Logros de la semana" (A3).
enum AchievementKind { goalHoursReached, habitStreak, goalCompleted }

/// A win computed from existing data for a week. It is never persisted (A3).
class WeeklyAchievement {
  const WeeklyAchievement({
    required this.kind,
    required this.title,
    required this.detail,
  });

  final AchievementKind kind;
  final String title;
  final String detail;

  @override
  bool operator ==(Object other) =>
      other is WeeklyAchievement &&
      kind == other.kind &&
      title == other.title &&
      detail == other.detail;

  @override
  int get hashCode => Object.hash(kind, title, detail);
}

/// Computes the achievements of [summary]'s week from existing data (A3).
///
/// - (a) a goal whose real hours reached its weekly target hours;
/// - (b) an active habit whose weekly streak, as of the end of the week, is at
///   least [minAchievementStreakWeeks] (uses [computeHabitStreak]);
/// - (c) a goal in `completed` status whose `updatedAt` falls in the week
///   (goals have no dedicated completion timestamp). Limitation: any later edit
///   to a completed goal also moves `updatedAt`, so it can count as a win of
///   the week in which it was edited.
List<WeeklyAchievement> computeWeeklyAchievements({
  required WeeklySummary summary,
  required List<Goal> goals,
  required List<Habit> habits,
  required List<HabitCheck> checks,
  LocalTimeConverter? toLocal,
}) {
  final week = summary.week;
  final result = <WeeklyAchievement>[];

  for (final area in summary.areas) {
    for (final g in area.goals) {
      if (g.target > Duration.zero && g.real >= g.target) {
        result.add(
          WeeklyAchievement(
            kind: AchievementKind.goalHoursReached,
            title: g.goal.title,
            detail:
                '${formatForgeDuration(g.real)} de '
                '${formatForgeDuration(g.target)} semanales',
          ),
        );
      }
    }
  }

  final checksByHabit = <String, List<HabitCheck>>{};
  for (final check in checks) {
    checksByHabit.putIfAbsent(check.habitId, () => []).add(check);
  }
  for (final habit in habits) {
    if (habit.deletedAt != null || habit.status != HabitStatus.active) continue;
    final streak = computeHabitStreak(
      frequencyPerWeek: habit.frequencyPerWeek,
      checks: checksByHabit[habit.id] ?? const <HabitCheck>[],
      today: week.endDateInclusive,
    );
    if (streak >= minAchievementStreakWeeks) {
      result.add(
        WeeklyAchievement(
          kind: AchievementKind.habitStreak,
          title: habit.title,
          detail: 'Racha: $streak semanas',
        ),
      );
    }
  }

  for (final goal in goals) {
    if (goal.deletedAt != null || goal.status != GoalStatus.completed) continue;
    if (!week.containsInstant(goal.updatedAt, toLocal: toLocal)) continue;
    result.add(
      WeeklyAchievement(
        kind: AchievementKind.goalCompleted,
        title: goal.title,
        detail: 'Meta cumplida',
      ),
    );
  }

  return result;
}
