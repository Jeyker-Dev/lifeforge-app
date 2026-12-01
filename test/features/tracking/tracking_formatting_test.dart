import 'package:flutter_test/flutter_test.dart';
import 'package:lifeforge/features/day/domain/time_block.dart';
import 'package:lifeforge/features/tracking/domain/time_entry.dart';
import 'package:lifeforge/features/tracking/presentation/tracking_formatting.dart';

void main() {
  TimeEntry makeEntry(int startHour, int startMin, int endHour, int endMin) {
    final start = DateTime(2026, 11, 30, startHour, startMin).toUtc();
    final end = DateTime(2026, 11, 30, endHour, endMin).toUtc();
    return TimeEntry(
      id: 'e-$startHour-$startMin',
      startedAt: start,
      endedAt: end,
      updatedAt: end,
    );
  }

  test(
    'formatForgedToday sums entry durations into "Forjaste X h Y min hoy"',
    () {
      expect(formatForgedToday(const []), 'Forjaste 0 h 0 min hoy');
      expect(
        formatForgedToday([makeEntry(9, 0, 9, 45)]),
        'Forjaste 0 h 45 min hoy',
      );
      expect(
        formatForgedToday([makeEntry(9, 0, 10, 30), makeEntry(14, 0, 14, 45)]),
        'Forjaste 2 h 15 min hoy',
      );
      expect(
        formatForgedToday([
          makeEntry(9, 0, 10, 30),
          makeEntry(9, 30, 10, 30), // overlapping entries both count (A2)
        ]),
        'Forjaste 2 h 30 min hoy',
      );
    },
  );

  test('formatElapsedStopwatch formats mm:ss and hh:mm:ss', () {
    expect(
      formatElapsedStopwatch(const Duration(minutes: 5, seconds: 9)),
      '05:09',
    );
    expect(
      formatElapsedStopwatch(const Duration(hours: 1, minutes: 2, seconds: 3)),
      '01:02:03',
    );
  });

  test(
    'needsEndTimeAdjustment detects overrun block and long unblocked timer',
    () {
      final block = TimeBlock(
        id: 'b-1',
        date: DateTime.utc(2026, 11, 30),
        startAt: DateTime(2026, 11, 30, 9, 0).toUtc(),
        endAt: DateTime(2026, 11, 30, 10, 0).toUtc(),
        kind: TimeBlockKind.goal,
        goalId: 'g-1',
        title: 'Deep work',
        updatedAt: DateTime.utc(2026, 11, 30, 8),
      );

      // Within planned 1h block: no adjustment needed.
      expect(
        needsEndTimeAdjustment(
          startedAt: DateTime(2026, 11, 30, 9, 0).toUtc(),
          endedAt: DateTime(2026, 11, 30, 10, 0).toUtc(),
          block: block,
        ),
        isFalse,
      );

      // Exceeds planned 1h block: adjustment needed.
      expect(
        needsEndTimeAdjustment(
          startedAt: DateTime(2026, 11, 30, 9, 0).toUtc(),
          endedAt: DateTime(2026, 11, 30, 10, 15).toUtc(),
          block: block,
        ),
        isTrue,
      );

      // Without block: < 3h no adjustment, >= 3h adjustment needed.
      expect(
        needsEndTimeAdjustment(
          startedAt: DateTime(2026, 11, 30, 9, 0).toUtc(),
          endedAt: DateTime(2026, 11, 30, 11, 30).toUtc(),
        ),
        isFalse,
      );
      expect(
        needsEndTimeAdjustment(
          startedAt: DateTime(2026, 11, 30, 9, 0).toUtc(),
          endedAt: DateTime(2026, 11, 30, 12, 0).toUtc(),
        ),
        isTrue,
      );
    },
  );
}
