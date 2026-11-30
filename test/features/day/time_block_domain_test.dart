import 'package:flutter_test/flutter_test.dart';
import 'package:lifeforge/features/day/domain/time_block.dart';

void main() {
  final t09 = DateTime.utc(2026, 11, 28, 9);
  final t10 = DateTime.utc(2026, 11, 28, 10);

  test(
    'validateTimeBlockFields trims valid titles for goal and protected blocks',
    () {
      expect(
        validateTimeBlockFields(
          startAt: t09,
          endAt: t10,
          kind: TimeBlockKind.goal,
          goalId: 'goal-1',
          goalActionId: 'action-1',
          protectedKind: null,
          title: '  Deep work  ',
        ),
        'Deep work',
      );
      expect(
        validateTimeBlockFields(
          startAt: t09,
          endAt: t10,
          kind: TimeBlockKind.protected,
          goalId: null,
          goalActionId: null,
          protectedKind: ProtectedBlockKind.sleep,
          title: 'Sleep',
        ),
        'Sleep',
      );
    },
  );

  test(
    'validateTimeBlockFields rejects invalid time ranges, titles, and kind invariants',
    () {
      void expectReason(
        TimeBlockValidationReason reason,
        void Function() action,
      ) {
        expect(
          action,
          throwsA(
            isA<TimeBlockValidationException>().having(
              (e) => e.reason,
              'reason',
              reason,
            ),
          ),
        );
      }

      expectReason(
        TimeBlockValidationReason.invalidTimeRange,
        () => validateTimeBlockFields(
          startAt: t10,
          endAt: t10,
          kind: TimeBlockKind.goal,
          goalId: 'g',
          goalActionId: null,
          protectedKind: null,
          title: 'Zero',
        ),
      );
      expectReason(
        TimeBlockValidationReason.invalidTitle,
        () => validateTimeBlockFields(
          startAt: t09,
          endAt: t10,
          kind: TimeBlockKind.goal,
          goalId: 'g',
          goalActionId: null,
          protectedKind: null,
          title: '   ',
        ),
      );
      expectReason(
        TimeBlockValidationReason.missingGoal,
        () => validateTimeBlockFields(
          startAt: t09,
          endAt: t10,
          kind: TimeBlockKind.goal,
          goalId: null,
          goalActionId: null,
          protectedKind: null,
          title: 'No goal',
        ),
      );
      expectReason(
        TimeBlockValidationReason.unexpectedProtectedKind,
        () => validateTimeBlockFields(
          startAt: t09,
          endAt: t10,
          kind: TimeBlockKind.goal,
          goalId: 'g',
          goalActionId: null,
          protectedKind: ProtectedBlockKind.rest,
          title: 'Mixed',
        ),
      );
      expectReason(
        TimeBlockValidationReason.missingProtectedKind,
        () => validateTimeBlockFields(
          startAt: t09,
          endAt: t10,
          kind: TimeBlockKind.protected,
          goalId: null,
          goalActionId: null,
          protectedKind: null,
          title: 'Missing subtype',
        ),
      );
      expectReason(
        TimeBlockValidationReason.unexpectedGoalReference,
        () => validateTimeBlockFields(
          startAt: t09,
          endAt: t10,
          kind: TimeBlockKind.protected,
          goalId: 'g',
          goalActionId: null,
          protectedKind: ProtectedBlockKind.buffer,
          title: 'Protected with goal',
        ),
      );
    },
  );
}
