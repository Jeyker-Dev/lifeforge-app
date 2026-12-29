import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeforge/core/db/app_database.dart';
import 'package:lifeforge/features/review/data/drift_weekly_review_repository.dart';
import 'package:lifeforge/features/review/domain/weekly_review.dart';
import 'package:lifeforge/features/review/domain/weekly_review_repository.dart';

void main() {
  late AppDatabase db;
  late DriftWeeklyReviewRepository repo;
  late DateTime now;
  var seq = 0;
  var writes = 0;

  final monday = DateTime.utc(2026, 12, 7);
  const areas = [
    NeglectedArea(areaId: 'area-1', reason: NeglectReason.noTime),
    NeglectedArea(areaId: 'area-2', reason: NeglectReason.unrealisticPlan),
  ];

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    now = DateTime.utc(2026, 12, 13, 20);
    seq = 0;
    writes = 0;
    repo = DriftWeeklyReviewRepository(
      db,
      clock: () => now,
      idGenerator: () => 'review-${++seq}',
      onWrite: () => writes++,
    );
  });

  tearDown(() => db.close());

  test(
    'upsert creates a review with outbox entry and triggers onWrite',
    () async {
      final review = await repo.upsert(
        weekStart: monday,
        neglectedAreas: areas,
        lesson: 'Agendar llamadas familiares antes de cenar',
      );

      expect(review.id, 'review-1');
      expect(review.weekStart, monday);
      expect(review.neglectedAreas, areas);
      expect(review.pendingSync, isTrue);
      expect(writes, 1);

      final outbox = await db.select(db.syncOutbox).get();
      expect(outbox.single.entity, 'weekly_review');
      expect(outbox.single.entityId, 'review-1');

      final listed = await repo.watchAll().first;
      expect(listed.single.id, 'review-1');
      expect(listed.single.neglectedAreas, areas);
      expect(
        listed.single.lesson,
        'Agendar llamadas familiares antes de cenar',
      );
      expect(listed.single.pendingSync, isTrue);
    },
  );

  test('upsert for the same week edits the same row', () async {
    await repo.upsert(weekStart: monday, neglectedAreas: areas);
    now = now.add(const Duration(hours: 1));
    final edited = await repo.upsert(
      weekStart: monday,
      neglectedAreas: const [
        NeglectedArea(areaId: 'area-1', reason: NeglectReason.forgot),
      ],
      lesson: 'Menos metas',
    );

    expect(edited.id, 'review-1');
    expect(await db.select(db.weeklyReviews).get(), hasLength(1));
    final listed = await repo.watchAll().first;
    expect(listed.single.neglectedAreas.single.reason, NeglectReason.forgot);
    expect(listed.single.lesson, 'Menos metas');
    expect(listed.single.updatedAt, now);
  });

  test('delete soft-deletes, hides from streams and queues a push', () async {
    final review = await repo.upsert(weekStart: monday, neglectedAreas: areas);
    now = now.add(const Duration(minutes: 5));
    await repo.delete(review.id);

    expect(await repo.watchAll().first, isEmpty);
    expect(await repo.watchByWeek(monday).first, isNull);
    final row = (await db.select(db.weeklyReviews).get()).single;
    expect(row.deletedAt, now.toIso8601String());
    expect(row.updatedAt, now.toIso8601String());
    expect(await db.select(db.syncOutbox).get(), hasLength(2));
  });

  test(
    'delete of a missing or already deleted review writes nothing',
    () async {
      await repo.delete('missing');
      expect(writes, 0);

      final review = await repo.upsert(
        weekStart: monday,
        neglectedAreas: areas,
      );
      await repo.delete(review.id);
      final outboxBefore = (await db.select(db.syncOutbox).get()).length;
      await repo.delete(review.id);
      expect((await db.select(db.syncOutbox).get()).length, outboxBefore);
    },
  );

  test('redoing a deleted week reuses the id and clears deletedAt', () async {
    final first = await repo.upsert(weekStart: monday, neglectedAreas: areas);
    await repo.delete(first.id);
    now = now.add(const Duration(days: 1));
    final redone = await repo.upsert(
      weekStart: monday,
      neglectedAreas: const [],
      lesson: 'De nuevo',
    );

    expect(redone.id, first.id);
    final row = (await db.select(db.weeklyReviews).get()).single;
    expect(row.deletedAt, isNull);
    expect(row.lesson, 'De nuevo');
    expect((await repo.watchByWeek(monday).first)?.id, first.id);
  });

  test('watchAll lists newest week first and watchByWeek finds one', () async {
    await repo.upsert(weekStart: monday, neglectedAreas: const []);
    await repo.upsert(
      weekStart: DateTime.utc(2026, 12, 14),
      neglectedAreas: const [],
    );

    final listed = await repo.watchAll().first;
    expect(listed.map((r) => r.weekStart), [
      DateTime.utc(2026, 12, 14),
      monday,
    ]);
    expect((await repo.watchByWeek(monday).first)?.id, 'review-1');
  });

  test('rejects a week that is not a Monday', () async {
    expect(
      () => repo.upsert(
        weekStart: DateTime.utc(2026, 12, 9),
        neglectedAreas: const [],
      ),
      throwsArgumentError,
    );
    expect(await db.select(db.weeklyReviews).get(), isEmpty);
    expect(await db.select(db.syncOutbox).get(), isEmpty);
  });

  test('accepts a 2000 character lesson and rejects a longer one', () async {
    await repo.upsert(
      weekStart: monday,
      neglectedAreas: const [],
      lesson: 'a' * maxWeeklyLessonLength,
    );
    expect(
      () => repo.upsert(
        weekStart: monday,
        neglectedAreas: const [],
        lesson: 'a' * (maxWeeklyLessonLength + 1),
      ),
      throwsArgumentError,
    );
  });
}
