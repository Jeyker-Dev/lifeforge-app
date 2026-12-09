import 'package:flutter_test/flutter_test.dart';
import 'package:lifeforge/features/habits/domain/habit_check.dart';
import 'package:lifeforge/features/habits/domain/habit_streak.dart';

HabitCheck _check(
  int year,
  int month,
  int day, {
  String id = 'c',
  DateTime? deletedAt,
}) {
  final d = DateTime.utc(year, month, day);
  return HabitCheck(
    id: '$id-$year-$month-$day',
    habitId: 'habit-1',
    date: d,
    updatedAt: d,
    deletedAt: deletedAt,
  );
}

void main() {
  // Wednesday 2026-12-09 -> current week is Mon 2026-12-07 .. Sun 2026-12-13.
  final today = DateTime(2026, 12, 9);

  test('returns 0 when there are no check-ins (S4)', () {
    expect(
      computeHabitStreak(frequencyPerWeek: 3, checks: const [], today: today),
      0,
    );
  });

  test(
    'counts current week when it has exactly frequency_per_week check-ins (S4)',
    () {
      final checks = [
        _check(2026, 12, 7),
        _check(2026, 12, 8),
        _check(2026, 12, 9),
      ];

      expect(
        computeHabitStreak(frequencyPerWeek: 3, checks: checks, today: today),
        1,
      );
    },
  );

  test(
    'breaks streak when the last completed week is one check-in short (S4)',
    () {
      // Week -2 (Nov 23..29): 3/3 (meets)
      // Week -1 (Nov 30..Dec 6): 2/3 (one short -> breaks)
      // Current week (Dec 7..13): 0/3 (in progress)
      final checks = [
        _check(2026, 11, 23),
        _check(2026, 11, 25),
        _check(2026, 11, 27),
        _check(2026, 11, 30),
        _check(2026, 12, 2),
      ];

      expect(
        computeHabitStreak(frequencyPerWeek: 3, checks: checks, today: today),
        0,
      );
    },
  );

  test(
    'current week in progress below frequency does not break consecutive prior streak (S4)',
    () {
      // Week -2 (Nov 23..29): 3/3
      // Week -1 (Nov 30..Dec 6): 4/3 (>= frequency)
      // Current week (Dec 7..13): 2/3 (in progress -> preserves streak of 2)
      final checks = [
        _check(2026, 11, 23),
        _check(2026, 11, 25),
        _check(2026, 11, 28),
        _check(2026, 11, 30),
        _check(2026, 12, 1),
        _check(2026, 12, 3),
        _check(2026, 12, 5),
        _check(2026, 12, 7),
        _check(2026, 12, 9),
      ];

      expect(
        computeHabitStreak(frequencyPerWeek: 3, checks: checks, today: today),
        2,
      );

      // Completing the 3rd check-in this week advances the streak to 3.
      expect(
        computeHabitStreak(
          frequencyPerWeek: 3,
          checks: [...checks, _check(2026, 12, 10)],
          today: today,
        ),
        3,
      );
    },
  );

  test('stops counting at a gap week in the middle (S4)', () {
    // Week -4 (Nov 9..15): 3/3
    // Week -3 (Nov 16..22): 3/3
    // Week -2 (Nov 23..29): 0/3 (gap!)
    // Week -1 (Nov 30..Dec 6): 3/3
    // Current week (Dec 7..13): 1/3 (in progress)
    final checks = [
      _check(2026, 11, 9),
      _check(2026, 11, 11),
      _check(2026, 11, 13),
      _check(2026, 11, 16),
      _check(2026, 11, 18),
      _check(2026, 11, 20),
      _check(2026, 11, 30),
      _check(2026, 12, 2),
      _check(2026, 12, 4),
      _check(2026, 12, 8),
    ];

    expect(
      computeHabitStreak(frequencyPerWeek: 3, checks: checks, today: today),
      1,
    );
  });

  test(
    'ignores soft-deleted checks, deduplicates same day, handles year boundary, and exposes week/today helpers',
    () {
      // Monday 2027-01-04; previous week is Mon 2026-12-28 .. Sun 2027-01-03.
      final janToday = DateTime(2027, 1, 4);
      final checks = [
        _check(2026, 12, 29),
        _check(2027, 1, 2),
        // Duplicate date in previous week should not double-count.
        _check(2027, 1, 2, id: 'dup'),
        // Soft-deleted check should not count.
        _check(2027, 1, 3, deletedAt: DateTime.utc(2027, 1, 3, 18)),
        // Current week check-in on Jan 4.
        _check(2027, 1, 4),
      ];

      expect(
        computeHabitStreak(
          frequencyPerWeek: 3,
          checks: checks,
          today: janToday,
        ),
        0,
      );
      expect(
        computeHabitStreak(
          frequencyPerWeek: 2,
          checks: checks,
          today: janToday,
        ),
        1,
      );
      expect(countCheckInsInWeek(checks: checks, dateInWeek: janToday), 1);
      expect(
        countCheckInsInWeek(checks: checks, dateInWeek: DateTime(2026, 12, 31)),
        2,
      );
      expect(isHabitCheckedOnDate(checks: checks, date: janToday), isTrue);
      expect(
        isHabitCheckedOnDate(checks: checks, date: DateTime(2027, 1, 3)),
        isFalse,
      );
    },
  );
}
