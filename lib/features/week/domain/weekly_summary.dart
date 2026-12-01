import '../../areas/domain/area.dart';
import '../../day/domain/time_block.dart';
import '../../goals/domain/goal.dart';
import '../../tracking/domain/time_entry.dart';

/// Converts a UTC [instant] into the phone's local wall-clock representation.
typedef LocalTimeConverter = DateTime Function(DateTime instant);

DateTime _defaultToLocal(DateTime instant) => instant.toLocal();

/// Calendar date window `[startDate, endDateInclusive]` starting on Monday (A1).
///
/// Dates are stored as normalized UTC midnight calendar values (`year`, `month`,
/// `day`) so calendar arithmetic is independent of host DST transitions.
class WeekRange {
  const WeekRange._({
    required this.startDate,
    required this.endDateInclusive,
    required this.endDateExclusive,
  });

  final DateTime startDate;
  final DateTime endDateInclusive;
  final DateTime endDateExclusive;

  /// Whether the local calendar date of [instant] (per [toLocal], A3) falls
  /// inside this week `[startDate, endDateExclusive)`.
  bool containsInstant(DateTime instant, {LocalTimeConverter? toLocal}) {
    final day = localCalendarDateOf(instant, toLocal: toLocal);
    return !day.isBefore(startDate) && day.isBefore(endDateExclusive);
  }

  /// Returns the Monday-to-Sunday [WeekRange] shifted by [deltaWeeks].
  WeekRange shiftWeeks(int deltaWeeks) {
    return weekRangeForLocalDate(
      DateTime.utc(
        startDate.year,
        startDate.month,
        startDate.day + deltaWeeks * 7,
      ),
    );
  }

  /// ISO-8601 week number (1–53) for this Monday-start week (A1).
  int get isoWeekNumber {
    final thursday = DateTime.utc(
      startDate.year,
      startDate.month,
      startDate.day + 3,
    );
    final jan1 = DateTime.utc(thursday.year, 1, 1);
    final dayOfYear = thursday.difference(jan1).inDays + 1;
    return ((dayOfYear - 1) ~/ 7) + 1;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WeekRange &&
          startDate == other.startDate &&
          endDateInclusive == other.endDateInclusive &&
          endDateExclusive == other.endDateExclusive;

  @override
  int get hashCode =>
      Object.hash(startDate, endDateInclusive, endDateExclusive);
}

/// Returns the normalized calendar date `(year, month, day)` of [instant] in
/// the phone's time zone (A3).
DateTime localCalendarDateOf(DateTime instant, {LocalTimeConverter? toLocal}) {
  final local = (toLocal ?? _defaultToLocal)(instant);
  return DateTime.utc(local.year, local.month, local.day);
}

/// Computes the Monday-to-Sunday [WeekRange] containing [localDate] (A1).
WeekRange weekRangeForLocalDate(DateTime localDate) {
  final normalized = DateTime.utc(
    localDate.year,
    localDate.month,
    localDate.day,
  );
  final daysFromMonday = normalized.weekday - DateTime.monday;
  final start = DateTime.utc(
    normalized.year,
    normalized.month,
    normalized.day - daysFromMonday,
  );
  return WeekRange._(
    startDate: start,
    endDateInclusive: DateTime.utc(start.year, start.month, start.day + 6),
    endDateExclusive: DateTime.utc(start.year, start.month, start.day + 7),
  );
}

/// Computes the Monday-to-Sunday [WeekRange] for UTC [instant] using the
/// phone's time zone (A1, A3).
WeekRange weekRangeForInstant(DateTime instant, {LocalTimeConverter? toLocal}) {
  return weekRangeForLocalDate(localCalendarDateOf(instant, toLocal: toLocal));
}

/// Planned vs. real hours and weekly target for a single [Goal] in a week (S6).
class GoalWeeklySummary {
  const GoalWeeklySummary({
    required this.goal,
    required this.planned,
    required this.real,
    required this.target,
  });

  final Goal goal;
  final Duration planned;
  final Duration real;
  final Duration target;

  /// Clamped real/target progress ratio in `[0.0, 1.0]` (`0.0` if target <= 0).
  double get realToTargetRatio => _clampedRatio(real, target);

  /// Clamped real/target progress percentage in `[0, 100]`.
  int get realToTargetPercent =>
      (realToTargetRatio * 100).round().clamp(0, 100);

  /// Clamped planned/target ratio in `[0.0, 1.0]` (`0.0` if target <= 0).
  double get plannedToTargetRatio => _clampedRatio(planned, target);
}

/// Planned vs. real hours and weekly target for an [Area] in a week (S6).
class AreaWeeklySummary {
  const AreaWeeklySummary({
    required this.area,
    required this.planned,
    required this.real,
    required this.target,
    required this.goals,
  });

  final Area area;
  final Duration planned;
  final Duration real;
  final Duration target;
  final List<GoalWeeklySummary> goals;

  /// Clamped real/target progress ratio in `[0.0, 1.0]` (`0.0` if target <= 0).
  double get realToTargetRatio => _clampedRatio(real, target);

  /// Clamped real/target progress percentage in `[0, 100]`.
  int get realToTargetPercent =>
      (realToTargetRatio * 100).round().clamp(0, 100);

  /// Clamped planned/target ratio in `[0.0, 1.0]` (`0.0` if target <= 0).
  double get plannedToTargetRatio => _clampedRatio(planned, target);
}

/// Full weekly breakdown per area and goal for [week] (S6).
class WeeklySummary {
  const WeeklySummary({
    required this.week,
    required this.areas,
    required this.totalPlanned,
    required this.totalReal,
    required this.totalTarget,
  });

  final WeekRange week;
  final List<AreaWeeklySummary> areas;
  final Duration totalPlanned;
  final Duration totalReal;
  final Duration totalTarget;

  /// Clamped real/planned ratio in `[0.0, 1.0]` (`0.0` if totalPlanned <= 0).
  double get realToPlannedRatio => _clampedRatio(totalReal, totalPlanned);

  /// Clamped real/planned percentage in `[0, 100]`.
  int get realToPlannedPercent =>
      (realToPlannedRatio * 100).round().clamp(0, 100);

  /// Clamped real/target ratio in `[0.0, 1.0]` (`0.0` if totalTarget <= 0).
  double get realToTargetRatio => _clampedRatio(totalReal, totalTarget);

  /// Clamped real/target percentage in `[0, 100]`.
  int get realToTargetPercent =>
      (realToTargetRatio * 100).round().clamp(0, 100);

  /// Total number of goals included across all areas in this summary.
  int get totalGoalsCount =>
      areas.fold(0, (sum, area) => sum + area.goals.length);
}

/// Computes planned vs. real weekly totals per goal and per area (S6, A1, A3, A4).
///
/// - Planned hours sum [TimeBlockKind.goal] blocks whose `startAt` begins in
///   [week] in the phone's time zone (A3, A4). Protected blocks are excluded.
/// - Real hours sum [TimeEntry] durations whose `startedAt` begins in [week]
///   in the phone's time zone (A3, A4).
/// - Each area's target is the sum of `weeklyHoursTarget` of its active goals.
WeeklySummary computeWeeklySummary({
  required WeekRange week,
  required List<Area> areas,
  required List<Goal> goals,
  required List<TimeBlock> blocks,
  required List<TimeEntry> entries,
  LocalTimeConverter? toLocal,
}) {
  final activeAreas = areas.where((a) => a.deletedAt == null).toList()
    ..sort((a, b) {
      final posCmp = a.position.compareTo(b.position);
      return posCmp != 0 ? posCmp : a.id.compareTo(b.id);
    });

  final activeGoals = goals.where((g) => g.deletedAt == null).toList();
  final goalById = {for (final g in activeGoals) g.id: g};

  final plannedByGoal = <String, Duration>{};
  var totalPlanned = Duration.zero;
  for (final block in blocks) {
    if (block.deletedAt != null) continue;
    if (block.kind != TimeBlockKind.goal || block.goalId == null) continue;
    if (!week.containsInstant(block.startAt, toLocal: toLocal)) continue;
    final duration = block.endAt.toUtc().difference(block.startAt.toUtc());
    if (duration <= Duration.zero) continue;
    totalPlanned += duration;
    if (goalById.containsKey(block.goalId)) {
      plannedByGoal[block.goalId!] =
          (plannedByGoal[block.goalId!] ?? Duration.zero) + duration;
    }
  }

  final realByGoal = <String, Duration>{};
  var totalReal = Duration.zero;
  for (final entry in entries) {
    if (entry.deletedAt != null) continue;
    if (!week.containsInstant(entry.startedAt, toLocal: toLocal)) continue;
    final duration = entry.endedAt.toUtc().difference(entry.startedAt.toUtc());
    if (duration <= Duration.zero) continue;
    totalReal += duration;
    if (entry.goalId != null && goalById.containsKey(entry.goalId)) {
      realByGoal[entry.goalId!] =
          (realByGoal[entry.goalId!] ?? Duration.zero) + duration;
    }
  }

  final goalsByArea = <String, List<Goal>>{};
  for (final goal in activeGoals) {
    goalsByArea.putIfAbsent(goal.areaId, () => []).add(goal);
  }

  final areaSummaries = <AreaWeeklySummary>[];
  var totalTarget = Duration.zero;
  for (final area in activeAreas) {
    final areaGoals = goalsByArea[area.id] ?? const <Goal>[];
    final goalSummaries = <GoalWeeklySummary>[];
    var areaPlanned = Duration.zero;
    var areaReal = Duration.zero;
    var areaTarget = Duration.zero;

    for (final goal in areaGoals) {
      final planned = plannedByGoal[goal.id] ?? Duration.zero;
      final real = realByGoal[goal.id] ?? Duration.zero;
      final goalTarget = _hoursToDuration(goal.weeklyHoursTarget);

      areaPlanned += planned;
      areaReal += real;
      if (goal.status == GoalStatus.active) {
        areaTarget += goalTarget;
      }

      if (goal.status == GoalStatus.active ||
          planned > Duration.zero ||
          real > Duration.zero) {
        goalSummaries.add(
          GoalWeeklySummary(
            goal: goal,
            planned: planned,
            real: real,
            target: goalTarget,
          ),
        );
      }
    }

    totalTarget += areaTarget;
    areaSummaries.add(
      AreaWeeklySummary(
        area: area,
        planned: areaPlanned,
        real: areaReal,
        target: areaTarget,
        goals: goalSummaries,
      ),
    );
  }

  return WeeklySummary(
    week: week,
    areas: areaSummaries,
    totalPlanned: totalPlanned,
    totalReal: totalReal,
    totalTarget: totalTarget,
  );
}

/// Formats a [Duration] in LifeForge's `"X h Y min"` convention
/// (`"0 h"`, `"45 min"`, `"1 h"`, `"1 h 30 min"`).
String formatForgeDuration(Duration duration) {
  final totalMinutes = duration.inMinutes;
  if (totalMinutes <= 0) return '0 h';
  final h = totalMinutes ~/ 60;
  final m = totalMinutes % 60;
  if (h > 0 && m > 0) return '$h h $m min';
  if (h > 0) return '$h h';
  return '$m min';
}

Duration _hoursToDuration(double hours) {
  if (hours.isNaN || hours.isInfinite || hours <= 0) return Duration.zero;
  final minutes = (hours * 60).round();
  if (minutes <= 0) return Duration.zero;
  return Duration(minutes: minutes);
}

double _clampedRatio(Duration actual, Duration target) {
  if (target.inMicroseconds <= 0 || actual.inMicroseconds <= 0) return 0;
  return (actual.inMicroseconds / target.inMicroseconds).clamp(0.0, 1.0);
}
