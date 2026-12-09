import '../domain/weekly_summary.dart';

const _monthsShort = [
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

/// Formats a Monday-to-Sunday [WeekRange] concisely in Spanish
/// (e.g. `"17 – 23 nov 2025"`, `"30 nov – 6 dic 2026"`,
/// `"29 dic 2025 – 4 ene 2026"`).
String formatWeekRange(WeekRange week) {
  final start = week.startDate;
  final end = week.endDateInclusive;
  final startMonth = _monthsShort[start.month - 1];
  final endMonth = _monthsShort[end.month - 1];

  if (start.year == end.year && start.month == end.month) {
    return '${start.day} – ${end.day} $endMonth ${end.year}';
  }
  if (start.year == end.year) {
    return '${start.day} $startMonth – ${end.day} $endMonth ${end.year}';
  }
  return '${start.day} $startMonth ${start.year} – '
      '${end.day} $endMonth ${end.year}';
}
