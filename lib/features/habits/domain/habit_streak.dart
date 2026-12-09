import '../../week/domain/weekly_summary.dart';
import 'habit_check.dart';

DateTime _normalizeCalendarDate(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day);

Set<DateTime> _activeDates(Iterable<HabitCheck> checks) {
  final dates = <DateTime>{};
  for (final check in checks) {
    if (check.deletedAt != null) continue;
    dates.add(_normalizeCalendarDate(check.date));
  }
  return dates;
}

/// Computes the consecutive weekly streak for a habit backwards from [today]
/// (S4, L4).
///
/// A Monday-to-Sunday week meets the habit when it contains at least
/// [frequencyPerWeek] distinct active check-in dates. The current week adds to
/// the streak once it meets [frequencyPerWeek], and never breaks the streak
/// while still in progress.
int computeHabitStreak({
  required int frequencyPerWeek,
  required Iterable<HabitCheck> checks,
  required DateTime today,
}) {
  if (frequencyPerWeek <= 0) return 0;

  final activeDates = _activeDates(checks);
  if (activeDates.isEmpty) return 0;

  final currentWeek = weekRangeForLocalDate(today);
  final countsByWeekStart = <DateTime, int>{};
  for (final date in activeDates) {
    final weekStart = weekRangeForLocalDate(date).startDate;
    if (weekStart.isAfter(currentWeek.startDate)) continue;
    countsByWeekStart[weekStart] = (countsByWeekStart[weekStart] ?? 0) + 1;
  }

  var streak = 0;
  var cursor = currentWeek;
  final currentCount = countsByWeekStart[currentWeek.startDate] ?? 0;
  if (currentCount >= frequencyPerWeek) {
    streak = 1;
  }
  cursor = cursor.shiftWeeks(-1);

  while ((countsByWeekStart[cursor.startDate] ?? 0) >= frequencyPerWeek) {
    streak += 1;
    cursor = cursor.shiftWeeks(-1);
  }

  return streak;
}

/// Counts distinct active check-ins falling inside the Monday-to-Sunday week
/// containing [dateInWeek].
int countCheckInsInWeek({
  required Iterable<HabitCheck> checks,
  required DateTime dateInWeek,
}) {
  final week = weekRangeForLocalDate(dateInWeek);
  var count = 0;
  for (final date in _activeDates(checks)) {
    if (!date.isBefore(week.startDate) &&
        date.isBefore(week.endDateExclusive)) {
      count += 1;
    }
  }
  return count;
}

/// Returns whether [checks] contains an active check-in on calendar [date].
bool isHabitCheckedOnDate({
  required Iterable<HabitCheck> checks,
  required DateTime date,
}) {
  final normalized = _normalizeCalendarDate(date);
  return _activeDates(checks).contains(normalized);
}
