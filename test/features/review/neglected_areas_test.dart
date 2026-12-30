import 'package:flutter_test/flutter_test.dart';
import 'package:lifeforge/features/areas/domain/area.dart';
import 'package:lifeforge/features/review/domain/neglected_areas.dart';
import 'package:lifeforge/features/week/domain/weekly_summary.dart';

void main() {
  Duration hrs(int n) => Duration(hours: n);
  const h = Duration(hours: 1);

  group('isAreaNeglected (A1)', () {
    test('real below 50 % of planned is neglected', () {
      expect(isAreaNeglected(planned: hrs(3), real: h), isTrue);
    });

    test('real exactly 50 % of planned is not neglected', () {
      expect(isAreaNeglected(planned: hrs(4), real: hrs(2)), isFalse);
    });

    test('one minute under the 50 % boundary is neglected', () {
      expect(
        isAreaNeglected(
          planned: hrs(4),
          real: hrs(2) - const Duration(minutes: 1),
        ),
        isTrue,
      );
    });

    test('no planned hours is never neglected, even with zero real', () {
      expect(
        isAreaNeglected(planned: Duration.zero, real: Duration.zero),
        isFalse,
      );
      expect(isAreaNeglected(planned: Duration.zero, real: h), isFalse);
    });

    test('real above planned is not neglected', () {
      expect(isAreaNeglected(planned: hrs(2), real: hrs(5)), isFalse);
    });

    test('planned with zero real is neglected', () {
      expect(isAreaNeglected(planned: h, real: Duration.zero), isTrue);
    });
  });

  group('findNeglectedAreas', () {
    final t0 = DateTime.utc(2026, 12, 2);

    AreaWeeklySummary summaryOf(String id, Duration planned, Duration real) =>
        AreaWeeklySummary(
          area: Area(
            id: id,
            name: id,
            color: '#E07A5F',
            position: 0,
            updatedAt: t0,
          ),
          planned: planned,
          real: real,
          target: Duration.zero,
          goals: const [],
        );

    test('keeps summary order and only flagged areas', () {
      final summary = WeeklySummary(
        week: weekRangeForLocalDate(DateTime(2026, 12, 2)),
        areas: [
          summaryOf('a', hrs(3), h),
          summaryOf('b', hrs(2), hrs(2)),
          summaryOf('c', Duration.zero, Duration.zero),
          summaryOf('d', hrs(4), Duration.zero),
        ],
        totalPlanned: hrs(9),
        totalReal: hrs(3),
        totalTarget: Duration.zero,
      );

      expect(findNeglectedAreas(summary).map((a) => a.area.id), ['a', 'd']);
    });
  });
}
