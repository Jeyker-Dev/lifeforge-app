import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/db/app_database.dart';
import '../domain/weekly_review.dart';
import '../domain/weekly_review_repository.dart';

/// Encodes [areas] as the JSON stored in `weekly_reviews.neglected_areas`.
String encodeNeglectedAreas(List<NeglectedArea> areas) =>
    jsonEncode(areas.map((area) => area.toJson()).toList());

/// Decodes the JSON stored in `weekly_reviews.neglected_areas`.
List<NeglectedArea> decodeNeglectedAreas(String json) =>
    (jsonDecode(json) as List<dynamic>)
        .map((item) => NeglectedArea.fromJson(item as Map<String, dynamic>))
        .toList();

/// Drift-backed implementation of [WeeklyReviewRepository].
class DriftWeeklyReviewRepository implements WeeklyReviewRepository {
  DriftWeeklyReviewRepository(
    this._db, {
    DateTime Function()? clock,
    String Function()? idGenerator,
    void Function()? onWrite,
  }) : _clock = clock ?? _utcNow,
       _idGenerator = idGenerator ?? const Uuid().v4,
       _onWrite = onWrite;

  static const entityName = 'weekly_review';

  final AppDatabase _db;
  final DateTime Function() _clock;
  final String Function() _idGenerator;
  final void Function()? _onWrite;

  static DateTime _utcNow() => DateTime.now().toUtc();

  static const _selectSql = '''
      SELECT r.id,
             r.week_start,
             r.neglected_areas,
             r.lesson,
             r.updated_at,
             r.deleted_at,
             r.server_updated_at,
             EXISTS (
               SELECT 1 FROM sync_outbox o
               WHERE o.entity = ? AND o.entity_id = r.id
             ) AS pending_sync
      FROM weekly_reviews r
''';

  @override
  Stream<List<WeeklyReview>> watchAll() {
    final query = _db.customSelect(
      '$_selectSql WHERE r.deleted_at IS NULL ORDER BY r.week_start DESC',
      variables: [Variable.withString(entityName)],
      readsFrom: {_db.weeklyReviews, _db.syncOutbox},
    );
    return query.watch().map((rows) => rows.map(_rowToReview).toList());
  }

  @override
  Stream<WeeklyReview?> watchByWeek(DateTime weekStart) {
    final query = _db.customSelect(
      '$_selectSql WHERE r.week_start = ? AND r.deleted_at IS NULL',
      variables: [
        Variable.withString(entityName),
        Variable.withString(_formatDate(_normalizeDate(weekStart))),
      ],
      readsFrom: {_db.weeklyReviews, _db.syncOutbox},
    );
    return query.watch().map(
      (rows) => rows.isEmpty ? null : _rowToReview(rows.first),
    );
  }

  @override
  Future<WeeklyReview> upsert({
    required DateTime weekStart,
    required List<NeglectedArea> neglectedAreas,
    String? lesson,
  }) async {
    final week = _normalizeDate(weekStart);
    if (week.weekday != DateTime.monday) {
      throw ArgumentError.value(weekStart, 'weekStart', 'Must be a Monday.');
    }
    if (lesson != null && lesson.length > maxWeeklyLessonLength) {
      throw ArgumentError.value(
        lesson.length,
        'lesson',
        'Must be at most $maxWeeklyLessonLength characters.',
      );
    }

    final weekStr = _formatDate(week);
    final now = _clock().toUtc();
    final nowIso = now.toIso8601String();
    final encodedAreas = encodeNeglectedAreas(neglectedAreas);

    final saved = await _db.transaction(() async {
      final existing = await (_db.select(
        _db.weeklyReviews,
      )..where((t) => t.weekStart.equals(weekStr))).getSingleOrNull();
      final id = existing?.id ?? _idGenerator();
      if (existing == null) {
        await _db
            .into(_db.weeklyReviews)
            .insert(
              WeeklyReviewsCompanion.insert(
                id: id,
                weekStart: weekStr,
                neglectedAreas: encodedAreas,
                lesson: Value(lesson),
                updatedAt: nowIso,
              ),
            );
      } else {
        await (_db.update(
          _db.weeklyReviews,
        )..where((t) => t.id.equals(id))).write(
          WeeklyReviewsCompanion(
            neglectedAreas: Value(encodedAreas),
            lesson: Value(lesson),
            updatedAt: Value(nowIso),
            deletedAt: const Value(null),
          ),
        );
      }
      await _db.enqueueOutbox(
        entity: entityName,
        entityId: id,
        createdAt: nowIso,
      );
      final serverUpdatedAt = existing?.serverUpdatedAt;
      return WeeklyReview(
        id: id,
        weekStart: week,
        neglectedAreas: List.unmodifiable(neglectedAreas),
        lesson: lesson,
        updatedAt: now,
        serverUpdatedAt: serverUpdatedAt == null
            ? null
            : DateTime.parse(serverUpdatedAt).toUtc(),
        pendingSync: true,
      );
    });
    _onWrite?.call();
    return saved;
  }

  @override
  Future<void> delete(String id) async {
    final nowIso = _clock().toUtc().toIso8601String();
    final wrote = await _db.transaction(() async {
      final existing = await (_db.select(
        _db.weeklyReviews,
      )..where((t) => t.id.equals(id))).getSingleOrNull();
      if (existing == null || existing.deletedAt != null) return false;
      await (_db.update(
        _db.weeklyReviews,
      )..where((t) => t.id.equals(id))).write(
        WeeklyReviewsCompanion(
          deletedAt: Value(nowIso),
          updatedAt: Value(nowIso),
        ),
      );
      await _db.enqueueOutbox(
        entity: entityName,
        entityId: id,
        createdAt: nowIso,
      );
      return true;
    });
    if (wrote) _onWrite?.call();
  }

  WeeklyReview _rowToReview(QueryRow row) {
    final deletedAt = row.readNullable<String>('deleted_at');
    final serverUpdatedAt = row.readNullable<String>('server_updated_at');
    return WeeklyReview(
      id: row.read<String>('id'),
      weekStart: _parseDate(row.read<String>('week_start')),
      neglectedAreas: decodeNeglectedAreas(row.read<String>('neglected_areas')),
      lesson: row.readNullable<String>('lesson'),
      updatedAt: DateTime.parse(row.read<String>('updated_at')).toUtc(),
      deletedAt: deletedAt == null ? null : DateTime.parse(deletedAt).toUtc(),
      serverUpdatedAt: serverUpdatedAt == null
          ? null
          : DateTime.parse(serverUpdatedAt).toUtc(),
      pendingSync: row.read<bool>('pending_sync'),
    );
  }

  static DateTime _normalizeDate(DateTime date) =>
      DateTime.utc(date.year, date.month, date.day);

  static String _formatDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static DateTime _parseDate(String value) {
    final parsed = DateTime.parse(value);
    return DateTime.utc(parsed.year, parsed.month, parsed.day);
  }
}
