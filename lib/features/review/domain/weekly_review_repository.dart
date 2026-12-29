import 'weekly_review.dart';

/// Maximum length of the weekly lesson text (S5).
const maxWeeklyLessonLength = 2000;

/// Port for reading and mutating weekly reviews in the local store (S2).
abstract interface class WeeklyReviewRepository {
  /// Watches all active (non-deleted) reviews, newest week first.
  Stream<List<WeeklyReview>> watchAll();

  /// Watches the active review for the week starting on [weekStart], if any.
  Stream<WeeklyReview?> watchByWeek(DateTime weekStart);

  /// Creates or edits the review for the week starting on [weekStart].
  ///
  /// There is one review per week: an existing row for that week (including a
  /// soft-deleted one) is reused with its id and `deletedAt` is cleared.
  /// Throws [ArgumentError] when [weekStart] is not a Monday or [lesson]
  /// exceeds [maxWeeklyLessonLength] characters.
  Future<WeeklyReview> upsert({
    required DateTime weekStart,
    required List<NeglectedArea> neglectedAreas,
    String? lesson,
  });

  /// Soft-deletes the review [id] locally and records a sync outbox entry.
  Future<void> delete(String id);
}
