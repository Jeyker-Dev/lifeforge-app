import 'package:flutter_test/flutter_test.dart';
import 'package:lifeforge/features/day/domain/time_block.dart';
import 'package:lifeforge/features/day/presentation/day_formatting.dart';

void main() {
  test('formatDayHeaderDate formats Spanish weekday and month', () {
    expect(
      formatDayHeaderDate(
        DateTime(2026, 11, 23),
        referenceDate: DateTime(2026, 11, 30),
      ),
      'Lunes 23 de noviembre',
    );
    expect(
      formatDayHeaderDate(
        DateTime(2027, 1, 5),
        referenceDate: DateTime(2026, 11, 30),
      ),
      'Martes 5 de enero de 2027',
    );
  });

  test('formatBlockTimeRange formats 24h range and midnight crossing', () {
    final sameDay = formatBlockTimeRange(
      DateTime(2026, 11, 30, 9, 0),
      DateTime(2026, 11, 30, 11, 30),
    );
    expect(sameDay, '09:00 – 11:30');

    final crossMidnight = formatBlockTimeRange(
      DateTime(2026, 11, 30, 23, 0),
      DateTime(2026, 12, 1, 7, 0),
    );
    expect(crossMidnight, '23:00 – 07:00 (+1 d)');
  });

  test('formatBlockDuration formats minutes and hours', () {
    final base = DateTime(2026, 11, 30, 9, 0);
    expect(
      formatBlockDuration(base, base.add(const Duration(minutes: 45))),
      '45 min',
    );
    expect(
      formatBlockDuration(base, base.add(const Duration(hours: 1))),
      '1 h',
    );
    expect(
      formatBlockDuration(
        base,
        base.add(const Duration(hours: 1, minutes: 30)),
      ),
      '1 h 30 min',
    );
  });

  test('protectedBlockKindLabel maps rest, sleep, and buffer', () {
    expect(protectedBlockKindLabel(ProtectedBlockKind.rest), 'Descanso');
    expect(protectedBlockKindLabel(ProtectedBlockKind.sleep), 'Sueño');
    expect(protectedBlockKindLabel(ProtectedBlockKind.buffer), 'Margen');
  });

  test('timeBlockCopyConflictMessage includes block title and source time', () {
    final message = timeBlockCopyConflictMessage(
      TimeBlockCopyConflictException(
        reason: TimeBlockValidationReason.overlappingBlock,
        blockTitle: 'Entrevista técnica',
        sourceStartAt: DateTime(2026, 11, 29, 14, 0),
        sourceEndAt: DateTime(2026, 11, 29, 15, 0),
        message: 'overlap',
      ),
    );

    expect(message, contains('Entrevista técnica'));
    expect(message, contains('14:00 – 15:00'));
    expect(message, contains('solapa'));
  });
}
