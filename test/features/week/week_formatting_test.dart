import 'package:flutter_test/flutter_test.dart';
import 'package:lifeforge/features/week/domain/weekly_summary.dart';
import 'package:lifeforge/features/week/presentation/week_formatting.dart';

void main() {
  group('formatWeekRange', () {
    test('formats a week within the same month and year', () {
      final week = weekRangeForLocalDate(DateTime(2025, 11, 17));
      expect(formatWeekRange(week), '17 – 23 nov 2025');
    });

    test('formats a week spanning two months in the same year', () {
      final week = weekRangeForLocalDate(DateTime(2026, 11, 30));
      expect(formatWeekRange(week), '30 nov – 6 dic 2026');
    });

    test('formats a week spanning two years', () {
      final week = weekRangeForLocalDate(DateTime(2025, 12, 29));
      expect(formatWeekRange(week), '29 dic 2025 – 4 ene 2026');
    });
  });
}
