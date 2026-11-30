/// Maximum trimmed character length of a [TimeBlock.title].
const maxTimeBlockTitleLength = 200;

/// Kind of planned block in a day.
enum TimeBlockKind {
  goal('goal'),
  protected('protected');

  const TimeBlockKind(this.value);

  final String value;

  static TimeBlockKind fromValue(String value) => switch (value) {
    'goal' => TimeBlockKind.goal,
    'protected' => TimeBlockKind.protected,
    _ => throw FormatException('Unknown time block kind: $value'),
  };
}

/// Subtype of a protected time block.
enum ProtectedBlockKind {
  rest('rest'),
  sleep('sleep'),
  buffer('buffer');

  const ProtectedBlockKind(this.value);

  final String value;

  static ProtectedBlockKind fromValue(String value) => switch (value) {
    'rest' => ProtectedBlockKind.rest,
    'sleep' => ProtectedBlockKind.sleep,
    'buffer' => ProtectedBlockKind.buffer,
    _ => throw FormatException('Unknown protected block kind: $value'),
  };
}

/// Domain validation failure reasons for [TimeBlock] writes.
enum TimeBlockValidationReason {
  invalidTimeRange,
  invalidTitle,
  missingGoal,
  unexpectedProtectedKind,
  missingProtectedKind,
  unexpectedGoalReference,
  inactiveOrMissingGoal,
  goalActionNotFound,
  goalActionGoalMismatch,
  overlappingBlock,
}

/// Thrown when a local [TimeBlock] write violates a domain or API rule.
class TimeBlockValidationException implements Exception {
  const TimeBlockValidationException(this.reason, this.message);

  final TimeBlockValidationReason reason;
  final String message;

  @override
  String toString() => 'TimeBlockValidationException($reason): $message';
}

/// Thrown when [TimeBlockRepository.copyDay] aborts due to a conflicting or
/// invalid source block.
class TimeBlockCopyConflictException implements Exception {
  const TimeBlockCopyConflictException({
    required this.reason,
    required this.blockTitle,
    required this.sourceStartAt,
    required this.sourceEndAt,
    required this.message,
  });

  final TimeBlockValidationReason reason;
  final String blockTitle;
  final DateTime sourceStartAt;
  final DateTime sourceEndAt;
  final String message;

  @override
  String toString() =>
      'TimeBlockCopyConflictException($reason, $blockTitle): $message';
}

/// Validates pure [TimeBlock] field invariants matching the API and returns
/// the trimmed title.
String validateTimeBlockFields({
  required DateTime startAt,
  required DateTime endAt,
  required TimeBlockKind kind,
  required String? goalId,
  required String? goalActionId,
  required ProtectedBlockKind? protectedKind,
  required String title,
}) {
  if (!endAt.toUtc().isAfter(startAt.toUtc())) {
    throw const TimeBlockValidationException(
      TimeBlockValidationReason.invalidTimeRange,
      'end_at must be after start_at.',
    );
  }
  final cleaned = title.trim();
  if (cleaned.isEmpty || cleaned.length > maxTimeBlockTitleLength) {
    throw const TimeBlockValidationException(
      TimeBlockValidationReason.invalidTitle,
      'title must be between 1 and $maxTimeBlockTitleLength characters.',
    );
  }
  if (kind == TimeBlockKind.goal) {
    if (goalId == null) {
      throw const TimeBlockValidationException(
        TimeBlockValidationReason.missingGoal,
        'goal_id is required when kind is goal.',
      );
    }
    if (protectedKind != null) {
      throw const TimeBlockValidationException(
        TimeBlockValidationReason.unexpectedProtectedKind,
        'protected_kind must be null when kind is goal.',
      );
    }
  } else {
    if (protectedKind == null) {
      throw const TimeBlockValidationException(
        TimeBlockValidationReason.missingProtectedKind,
        'protected_kind is required when kind is protected.',
      );
    }
    if (goalId != null || goalActionId != null) {
      throw const TimeBlockValidationException(
        TimeBlockValidationReason.unexpectedGoalReference,
        'goal_id and goal_action_id must be null when kind is protected.',
      );
    }
  }
  return cleaned;
}

/// A planned time block for a day, synced offline-first with the API.
class TimeBlock {
  const TimeBlock({
    required this.id,
    required this.date,
    required this.startAt,
    required this.endAt,
    required this.kind,
    this.goalId,
    this.goalActionId,
    this.protectedKind,
    required this.title,
    this.note,
    required this.updatedAt,
    this.deletedAt,
    this.serverUpdatedAt,
    this.pendingSync = false,
  });

  final String id;
  final DateTime date;
  final DateTime startAt;
  final DateTime endAt;
  final TimeBlockKind kind;
  final String? goalId;
  final String? goalActionId;
  final ProtectedBlockKind? protectedKind;
  final String title;
  final String? note;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final DateTime? serverUpdatedAt;

  /// True when the block has a pending entry in the local sync outbox.
  final bool pendingSync;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TimeBlock &&
          id == other.id &&
          date == other.date &&
          startAt == other.startAt &&
          endAt == other.endAt &&
          kind == other.kind &&
          goalId == other.goalId &&
          goalActionId == other.goalActionId &&
          protectedKind == other.protectedKind &&
          title == other.title &&
          note == other.note &&
          updatedAt == other.updatedAt &&
          deletedAt == other.deletedAt &&
          serverUpdatedAt == other.serverUpdatedAt &&
          pendingSync == other.pendingSync;

  @override
  int get hashCode => Object.hash(
    id,
    date,
    startAt,
    endAt,
    kind,
    goalId,
    goalActionId,
    protectedKind,
    title,
    note,
    updatedAt,
    deletedAt,
    serverUpdatedAt,
    pendingSync,
  );
}
