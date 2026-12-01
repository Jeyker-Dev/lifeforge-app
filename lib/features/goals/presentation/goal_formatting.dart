import '../domain/goal.dart';

/// Visual progress state for a [Goal] card or detail header.
class GoalProgress {
  const GoalProgress({
    required this.label,
    required this.ratio,
    required this.percent,
  });

  final String label;
  final double ratio;
  final int percent;
}

/// Resolves [GoalProgress] from [goal]'s metric when defined, or from its
/// action plan counts when the goal has no metric and at least one action.
/// Returns `null` when the goal has neither a metric nor any actions.
GoalProgress? resolveGoalProgress(
  Goal goal, {
  int doneActions = 0,
  int totalActions = 0,
}) {
  if (goal.hasMetric) {
    final current = goal.metricCurrent ?? 0;
    final target = goal.metricTarget!;
    final unit = goal.metricUnit!.trim();
    return GoalProgress(
      label:
          '${formatMetricNumber(current)} de ${formatMetricNumber(target)} $unit',
      ratio: goalProgressRatio(current, target),
      percent: goalProgressPercent(current, target),
    );
  }
  if (totalActions <= 0) return null;
  final unitLabel = totalActions == 1 ? 'acción' : 'acciones';
  return GoalProgress(
    label: '$doneActions de $totalActions $unitLabel',
    ratio: goalProgressRatio(doneActions.toDouble(), totalActions.toDouble()),
    percent: goalProgressPercent(
      doneActions.toDouble(),
      totalActions.toDouble(),
    ),
  );
}

/// Parses a decimal number accepting both `.` and `,` as decimal separators.
double? parseGoalNumber(String raw) {
  final normalized = raw.trim().replaceAll(',', '.');
  if (normalized.isEmpty) return null;
  final parsed = double.tryParse(normalized);
  if (parsed == null || parsed.isNaN || parsed.isInfinite) return null;
  return parsed;
}

/// Formats a metric number, omitting `.0` for whole numbers (e.g. `3`, `2.5`).
String formatMetricNumber(double value) {
  if (value.isNaN || value.isInfinite) return '0';
  if (value == value.truncateToDouble()) {
    return value.toInt().toString();
  }
  return value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
}

/// Computes clamped progress ratio in `[0.0, 1.0]`, returning `0.0` when
/// [target] is `<= 0`.
double goalProgressRatio(double current, double target) {
  if (target <= 0 || current <= 0) return 0;
  return (current / target).clamp(0.0, 1.0);
}

/// Computes whole-number progress percentage in `[0, 100]`.
int goalProgressPercent(double current, double target) {
  return (goalProgressRatio(current, target) * 100).round().clamp(0, 100);
}

/// Formats weekly hours as `"6 h"`, `"4 h 30 min"`, or `"30 min"`.
String formatWeeklyHours(double hours) {
  if (hours.isNaN || hours.isInfinite || hours <= 0) return '0 h';
  final totalMinutes = (hours * 60).round();
  if (totalMinutes <= 0) return '0 h';
  final h = totalMinutes ~/ 60;
  final m = totalMinutes % 60;
  if (h > 0 && m > 0) return '$h h $m min';
  if (h > 0) return '$h h';
  return '$m min';
}

const _spanishMonths = [
  'ene',
  'feb',
  'mar',
  'abr',
  'may',
  'jun',
  'jul',
  'ago',
  'sep',
  'oct',
  'nov',
  'dic',
];

/// Formats a goal target date concisely in Spanish (e.g. `"1 mar 2027"`).
String formatGoalTargetDate(DateTime date) {
  final month = _spanishMonths[date.month - 1];
  return '${date.day} $month ${date.year}';
}
