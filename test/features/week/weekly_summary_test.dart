import 'package:flutter_test/flutter_test.dart';
import 'package:lifeforge/features/areas/domain/area.dart';
import 'package:lifeforge/features/day/domain/time_block.dart';
import 'package:lifeforge/features/goals/domain/goal.dart';
import 'package:lifeforge/features/tracking/domain/time_entry.dart';
import 'package:lifeforge/features/week/domain/weekly_summary.dart';

void main() {
  final stamp = DateTime.utc(2026, 11, 30, 12, 0);

  Area makeArea(
    String id,
    String name, {
    int position = 0,
    DateTime? deletedAt,
  }) {
    return Area(
      id: id,
      name: name,
      color: '#E07A5F',
      position: position,
      updatedAt: stamp,
      deletedAt: deletedAt,
    );
  }

  Goal makeGoal(
    String id,
    String areaId, {
    double weeklyHoursTarget = 5,
    GoalStatus status = GoalStatus.active,
    DateTime? deletedAt,
  }) {
    return Goal(
      id: id,
      areaId: areaId,
      title: 'Goal $id',
      metricCurrent: 0,
      metricTarget: 10,
      metricUnit: 'unidades',
      weeklyHoursTarget: weeklyHoursTarget,
      status: status,
      updatedAt: stamp,
      deletedAt: deletedAt,
    );
  }

  TimeBlock makeBlock(
    String id, {
    required DateTime startAt,
    required DateTime endAt,
    TimeBlockKind kind = TimeBlockKind.goal,
    String? goalId,
    ProtectedBlockKind? protectedKind,
    DateTime? deletedAt,
  }) {
    return TimeBlock(
      id: id,
      date: DateTime.utc(startAt.year, startAt.month, startAt.day),
      startAt: startAt,
      endAt: endAt,
      kind: kind,
      goalId: goalId,
      protectedKind: protectedKind,
      title: 'Block $id',
      updatedAt: stamp,
      deletedAt: deletedAt,
    );
  }

  TimeEntry makeEntry(
    String id, {
    required DateTime startedAt,
    required DateTime endedAt,
    String? goalId,
    DateTime? deletedAt,
  }) {
    return TimeEntry(
      id: id,
      startedAt: startedAt,
      endedAt: endedAt,
      goalId: goalId,
      updatedAt: stamp,
      deletedAt: deletedAt,
    );
  }

  DateTime utcMinus4(DateTime instant) =>
      instant.toUtc().subtract(const Duration(hours: 4));

  DateTime utcPlus2(DateTime instant) =>
      instant.toUtc().add(const Duration(hours: 2));

  group('week bounds (A1, A3)', () {
    test(
      'week starts on Monday and ends on Sunday for any day of the week (A1)',
      () {
        final monday = weekRangeForLocalDate(DateTime(2026, 11, 30));
        final wednesday = weekRangeForLocalDate(DateTime(2026, 12, 2));
        final sunday = weekRangeForLocalDate(DateTime(2026, 12, 6));
        final nextMonday = weekRangeForLocalDate(DateTime(2026, 12, 7));

        expect(monday.startDate, DateTime.utc(2026, 11, 30));
        expect(monday.endDateInclusive, DateTime.utc(2026, 12, 6));
        expect(monday.endDateExclusive, DateTime.utc(2026, 12, 7));

        expect(wednesday, monday);
        expect(sunday, monday);
        expect(nextMonday.startDate, DateTime.utc(2026, 12, 7));
        expect(nextMonday.endDateInclusive, DateTime.utc(2026, 12, 13));
      },
    );

    test(
      'computes week boundaries in the phone time zone from UTC instants (A3)',
      () {
        // 2026-11-30 02:00 UTC is Sunday 2026-11-29 22:00 in UTC-04:00,
        // but Monday 2026-11-30 04:00 in UTC+02:00.
        final instant = DateTime.utc(2026, 11, 30, 2, 0);

        final weekMinus4 = weekRangeForInstant(instant, toLocal: utcMinus4);
        final weekPlus2 = weekRangeForInstant(instant, toLocal: utcPlus2);

        expect(weekMinus4.startDate, DateTime.utc(2026, 11, 23));
        expect(weekMinus4.endDateInclusive, DateTime.utc(2026, 11, 29));
        expect(weekPlus2.startDate, DateTime.utc(2026, 11, 30));
        expect(weekPlus2.endDateInclusive, DateTime.utc(2026, 12, 6));
      },
    );

    test('shifts weeks forward and backward across month and year bounds', () {
      final week = weekRangeForLocalDate(DateTime(2026, 1, 5));
      final prev = week.shiftWeeks(-1);
      final next = week.shiftWeeks(1);

      expect(prev.startDate, DateTime.utc(2025, 12, 29));
      expect(prev.endDateInclusive, DateTime.utc(2026, 1, 4));
      expect(next.startDate, DateTime.utc(2026, 1, 12));
      expect(next.endDateInclusive, DateTime.utc(2026, 1, 18));
    });

    test('computes ISO week number for Monday-start weeks', () {
      expect(weekRangeForLocalDate(DateTime(2025, 11, 17)).isoWeekNumber, 47);
      expect(weekRangeForLocalDate(DateTime(2026, 11, 30)).isoWeekNumber, 49);
      expect(weekRangeForLocalDate(DateTime(2025, 12, 29)).isoWeekNumber, 1);
      expect(weekRangeForLocalDate(DateTime(2024, 12, 30)).isoWeekNumber, 1);
    });
  });

  group('computeWeeklySummary (S6, A1, A3, A4)', () {
    test(
      'sums planned goal blocks and real entries per goal and per area, with active-only area targets (S6)',
      () {
        final salud = makeArea('a1', 'Salud', position: 0);
        final carrera = makeArea('a2', 'Carrera', position: 1);
        final ocio = makeArea('a3', 'Ocio', position: 2);

        final gRun = makeGoal('g1', 'a1', weeklyHoursTarget: 3);
        final gSleepHabit = makeGoal('g2', 'a1', weeklyHoursTarget: 1.5);
        final gCompleted = makeGoal(
          'g3',
          'a1',
          weeklyHoursTarget: 10,
          status: GoalStatus.completed,
        );
        final gJob = makeGoal('g4', 'a2', weeklyHoursTarget: 6);
        final gOldCompleted = makeGoal(
          'g5',
          'a3',
          weeklyHoursTarget: 4,
          status: GoalStatus.completed,
        );

        final week = weekRangeForLocalDate(DateTime(2026, 11, 30));

        final blocks = [
          // g1: 1 h 30 min planned
          makeBlock(
            'b1',
            startAt: DateTime.utc(2026, 11, 30, 12, 0),
            endAt: DateTime.utc(2026, 11, 30, 13, 30),
            goalId: gRun.id,
          ),
          // g3 (completed mid-week): 1 h planned
          makeBlock(
            'b2',
            startAt: DateTime.utc(2026, 12, 1, 14, 0),
            endAt: DateTime.utc(2026, 12, 1, 15, 0),
            goalId: gCompleted.id,
          ),
          // Protected block must NOT count toward planned goal/area hours
          makeBlock(
            'b3',
            startAt: DateTime.utc(2026, 12, 1, 16, 0),
            endAt: DateTime.utc(2026, 12, 1, 18, 0),
            kind: TimeBlockKind.protected,
            protectedKind: ProtectedBlockKind.rest,
          ),
          // g4: 2 h planned
          makeBlock(
            'b4',
            startAt: DateTime.utc(2026, 12, 2, 13, 0),
            endAt: DateTime.utc(2026, 12, 2, 15, 0),
            goalId: gJob.id,
          ),
        ];

        final entries = [
          // g1: 45 min + 45 min = 1 h 30 min real
          makeEntry(
            'e1',
            startedAt: DateTime.utc(2026, 11, 30, 12, 0),
            endedAt: DateTime.utc(2026, 11, 30, 12, 45),
            goalId: gRun.id,
          ),
          makeEntry(
            'e2',
            startedAt: DateTime.utc(2026, 12, 3, 12, 0),
            endedAt: DateTime.utc(2026, 12, 3, 12, 45),
            goalId: gRun.id,
          ),
          // g4: 3 h real
          makeEntry(
            'e3',
            startedAt: DateTime.utc(2026, 12, 2, 13, 0),
            endedAt: DateTime.utc(2026, 12, 2, 16, 0),
            goalId: gJob.id,
          ),
          // Unlinked entry (Tiempo libre): counts only in totalReal
          makeEntry(
            'e4',
            startedAt: DateTime.utc(2026, 12, 4, 15, 0),
            endedAt: DateTime.utc(2026, 12, 4, 15, 30),
            goalId: null,
          ),
        ];

        final summary = computeWeeklySummary(
          week: week,
          areas: [ocio, carrera, salud],
          goals: [gRun, gSleepHabit, gCompleted, gJob, gOldCompleted],
          blocks: blocks,
          entries: entries,
          toLocal: utcMinus4,
        );

        // Areas ordered by position
        expect(summary.areas.map((a) => a.area.id).toList(), [
          'a1',
          'a2',
          'a3',
        ]);

        final saludSummary = summary.areas[0];
        // Active goals only: 3h + 1.5h = 4h 30min (completed 10h excluded)
        expect(saludSummary.target, const Duration(hours: 4, minutes: 30));
        expect(saludSummary.planned, const Duration(hours: 2, minutes: 30));
        expect(saludSummary.real, const Duration(hours: 1, minutes: 30));
        expect(saludSummary.realToTargetPercent, 33);
        // Includes active goals + completed goal that had activity this week
        expect(saludSummary.goals.map((g) => g.goal.id).toList(), [
          'g1',
          'g2',
          'g3',
        ]);
        expect(
          saludSummary.goals[0].planned,
          const Duration(hours: 1, minutes: 30),
        );
        expect(
          saludSummary.goals[0].real,
          const Duration(hours: 1, minutes: 30),
        );
        expect(saludSummary.goals[0].target, const Duration(hours: 3));

        final carreraSummary = summary.areas[1];
        expect(carreraSummary.target, const Duration(hours: 6));
        expect(carreraSummary.planned, const Duration(hours: 2));
        expect(carreraSummary.real, const Duration(hours: 3));
        expect(carreraSummary.realToTargetPercent, 50);

        // Area with only an inactive completed goal with no weekly activity:
        final ocioSummary = summary.areas[2];
        expect(ocioSummary.target, Duration.zero);
        expect(ocioSummary.planned, Duration.zero);
        expect(ocioSummary.real, Duration.zero);
        expect(ocioSummary.realToTargetRatio, 0.0);
        expect(ocioSummary.realToTargetPercent, 0);
        expect(ocioSummary.goals, isEmpty);

        expect(summary.totalPlanned, const Duration(hours: 4, minutes: 30));
        expect(summary.totalReal, const Duration(hours: 5));
        expect(summary.totalTarget, const Duration(hours: 10, minutes: 30));
        expect(summary.totalGoalsCount, 4);
        expect(summary.realToPlannedRatio, 1.0);
        expect(summary.realToPlannedPercent, 100);
        expect(summary.realToTargetPercent, 48);

        expect(saludSummary.goals[0].realToTargetPercent, 50);
        expect(saludSummary.goals[0].plannedToTargetRatio, 0.5);
        expect(saludSummary.goals[0].realToTargetRatio, 0.5);
      },
    );

    test(
      'assigns midnight-crossing blocks and entries to start day and excludes adjacent weeks (A1, A3, A4)',
      () {
        final area = makeArea('a1', 'Salud');
        final goal = makeGoal('g1', 'a1', weeklyHoursTarget: 5);
        final week = weekRangeForLocalDate(DateTime(2026, 11, 30));

        final blocks = [
          // Starts Sunday Nov 29 23:00 UTC-4 (Nov 30 03:00Z), ends Monday Nov 30 01:00 UTC-4 -> PREVIOUS week
          makeBlock(
            'prev_overnight',
            startAt: DateTime.utc(2026, 11, 30, 3, 0),
            endAt: DateTime.utc(2026, 11, 30, 5, 0),
            goalId: goal.id,
          ),
          // Starts Sunday Dec 6 23:00 UTC-4 (Dec 7 03:00Z), ends Monday Dec 7 01:30 UTC-4 -> THIS week (all 2h 30m!)
          makeBlock(
            'end_overnight',
            startAt: DateTime.utc(2026, 12, 7, 3, 0),
            endAt: DateTime.utc(2026, 12, 7, 5, 30),
            goalId: goal.id,
          ),
          // Starts Monday Dec 7 00:00 UTC-4 (Dec 7 04:00Z) -> NEXT week
          makeBlock(
            'next_monday',
            startAt: DateTime.utc(2026, 12, 7, 4, 0),
            endAt: DateTime.utc(2026, 12, 7, 5, 0),
            goalId: goal.id,
          ),
        ];

        final entries = [
          // Starts Sunday Nov 29 23:30 UTC-4 (Nov 30 03:30Z) -> PREVIOUS week
          makeEntry(
            'e_prev',
            startedAt: DateTime.utc(2026, 11, 30, 3, 30),
            endedAt: DateTime.utc(2026, 11, 30, 4, 30),
            goalId: goal.id,
          ),
          // Starts Monday Nov 30 00:00 UTC-4 (Nov 30 04:00Z) -> THIS week
          makeEntry(
            'e_mon_start',
            startedAt: DateTime.utc(2026, 11, 30, 4, 0),
            endedAt: DateTime.utc(2026, 11, 30, 5, 0),
            goalId: goal.id,
          ),
          // Starts Sunday Dec 6 23:15 UTC-4 (Dec 7 03:15Z), ends Monday Dec 7 00:45 UTC-4 -> THIS week (all 1h 30m!)
          makeEntry(
            'e_sun_overnight',
            startedAt: DateTime.utc(2026, 12, 7, 3, 15),
            endedAt: DateTime.utc(2026, 12, 7, 4, 45),
            goalId: goal.id,
          ),
        ];

        final summaryMinus4 = computeWeeklySummary(
          week: week,
          areas: [area],
          goals: [goal],
          blocks: blocks,
          entries: entries,
          toLocal: utcMinus4,
        );

        expect(
          summaryMinus4.areas.single.planned,
          const Duration(hours: 2, minutes: 30),
        );
        expect(
          summaryMinus4.areas.single.real,
          const Duration(hours: 2, minutes: 30),
        );

        // Verify the same UTC inputs produce different inclusion under UTC+02:00 (A3)
        final summaryPlus2 = computeWeeklySummary(
          week: week,
          areas: [area],
          goals: [goal],
          blocks: blocks,
          entries: entries,
          toLocal: utcPlus2,
        );
        // In UTC+2: prev_overnight is Mon 05:00 (in), end_overnight is Mon Dec 7 05:00 (out), next_monday is Mon Dec 7 06:00 (out)
        expect(summaryPlus2.areas.single.planned, const Duration(hours: 2));
        // In UTC+2: e_prev is Mon 05:30 (in), e_mon_start is Mon 06:00 (in), e_sun_overnight is Mon Dec 7 05:15 (out)
        expect(summaryPlus2.areas.single.real, const Duration(hours: 2));
      },
    );

    test(
      'clamps over-target ring ratio to 1.0 and ignores soft-deleted items',
      () {
        final area = makeArea('a1', 'Salud');
        final deletedArea = makeArea('a_del', 'Borrada', deletedAt: stamp);
        final goal = makeGoal('g1', 'a1', weeklyHoursTarget: 2);
        final deletedGoal = makeGoal(
          'g_del',
          'a1',
          weeklyHoursTarget: 5,
          deletedAt: stamp,
        );
        final week = weekRangeForLocalDate(DateTime(2026, 11, 30));

        final summary = computeWeeklySummary(
          week: week,
          areas: [area, deletedArea],
          goals: [goal, deletedGoal],
          blocks: [
            makeBlock(
              'b1',
              startAt: DateTime.utc(2026, 11, 30, 12, 0),
              endAt: DateTime.utc(2026, 11, 30, 15, 0),
              goalId: goal.id,
            ),
            makeBlock(
              'b_del',
              startAt: DateTime.utc(2026, 11, 30, 16, 0),
              endAt: DateTime.utc(2026, 11, 30, 18, 0),
              goalId: goal.id,
              deletedAt: stamp,
            ),
          ],
          entries: [
            makeEntry(
              'e1',
              startedAt: DateTime.utc(2026, 11, 30, 12, 0),
              endedAt: DateTime.utc(2026, 11, 30, 15, 0),
              goalId: goal.id,
            ),
            makeEntry(
              'e_del',
              startedAt: DateTime.utc(2026, 11, 30, 16, 0),
              endedAt: DateTime.utc(2026, 11, 30, 18, 0),
              goalId: goal.id,
              deletedAt: stamp,
            ),
          ],
          toLocal: utcMinus4,
        );

        expect(summary.areas.length, 1);
        final salud = summary.areas.single;
        expect(salud.target, const Duration(hours: 2));
        expect(salud.real, const Duration(hours: 3));
        expect(salud.planned, const Duration(hours: 3));
        expect(salud.realToTargetRatio, 1.0);
        expect(salud.realToTargetPercent, 100);
        expect(salud.plannedToTargetRatio, 1.0);
      },
    );
  });

  group('formatForgeDuration', () {
    test('formats durations as 0 h, 45 min, 1 h, and 1 h 30 min', () {
      expect(formatForgeDuration(Duration.zero), '0 h');
      expect(formatForgeDuration(const Duration(minutes: 45)), '45 min');
      expect(formatForgeDuration(const Duration(hours: 1)), '1 h');
      expect(
        formatForgeDuration(const Duration(hours: 1, minutes: 30)),
        '1 h 30 min',
      );
    });
  });
}
