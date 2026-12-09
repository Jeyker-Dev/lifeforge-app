import 'package:drift/drift.dart';

import '../../../core/db/app_database.dart';
import '../presentation/day_formatting.dart';
import 'time_block.dart';

/// Maximum upcoming block notifications scheduled at once.
const maxScheduledBlockNotifications = 64;

/// Payload prefix distinguishing habit reminder notifications from blocks.
const habitNotificationPayloadPrefix = 'habit:';

/// Lightweight descriptor returned by [LocalNotificationClient.pendingNotifications].
typedef PendingLocalNotification = ({int id, String? payload});

/// Payload describing a scheduled local notification for a [TimeBlock].
class ScheduledBlockNotification {
  const ScheduledBlockNotification({
    required this.id,
    required this.blockId,
    required this.title,
    required this.body,
    required this.scheduledAt,
  });

  final int id;
  final String blockId;
  final String title;
  final String body;
  final DateTime scheduledAt;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ScheduledBlockNotification &&
          id == other.id &&
          blockId == other.blockId &&
          title == other.title &&
          body == other.body &&
          scheduledAt == other.scheduledAt;

  @override
  int get hashCode => Object.hash(id, blockId, title, body, scheduledAt);
}

/// Payload describing a scheduled local reminder notification for a habit.
class ScheduledHabitNotification {
  const ScheduledHabitNotification({
    required this.id,
    required this.habitId,
    required this.date,
    required this.title,
    required this.body,
    required this.scheduledAt,
  });

  final int id;
  final String habitId;
  final String date;
  final String title;
  final String body;
  final DateTime scheduledAt;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ScheduledHabitNotification &&
          id == other.id &&
          habitId == other.habitId &&
          date == other.date &&
          title == other.title &&
          body == other.body &&
          scheduledAt == other.scheduledAt;

  @override
  int get hashCode => Object.hash(id, habitId, date, title, body, scheduledAt);
}

/// Platform abstraction for scheduling and cancelling local OS notifications.
abstract interface class LocalNotificationClient {
  /// Prepares the notification channel/settings before scheduling.
  Future<void> initialize();

  /// Schedules [notification] to fire at [ScheduledBlockNotification.scheduledAt].
  Future<void> schedule(ScheduledBlockNotification notification);

  /// Schedules a habit reminder [notification].
  Future<void> scheduleHabit(ScheduledHabitNotification notification);

  /// Lists currently pending notifications known to the OS/client.
  Future<List<PendingLocalNotification>> pendingNotifications();

  /// Cancels a single scheduled notification by [id].
  Future<void> cancel(int id);

  /// Cancels all previously scheduled notifications for this app.
  Future<void> cancelAll();
}

/// Computes a deterministic 30-bit positive notification ID from a block UUID
/// (disjoint from habit notification IDs which set bit 30).
int notificationIdForBlock(String blockId) {
  var hash = 0x811c9dc5;
  for (final codeUnit in blockId.codeUnits) {
    hash ^= codeUnit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash & 0x3fffffff;
}

/// Coordinates device-local block-start notifications from Drift state (S5).
class BlockNotificationScheduler {
  BlockNotificationScheduler(
    this._db,
    this._client, {
    DateTime Function()? clock,
  }) : _clock = clock ?? _utcNow;

  final AppDatabase _db;
  final LocalNotificationClient _client;
  final DateTime Function() _clock;
  bool _initialized = false;
  Future<void> _pending = Future<void>.value();

  static DateTime _utcNow() => DateTime.now().toUtc();

  /// Cancels stale notifications and schedules all active future time blocks.
  ///
  /// Concurrent calls are serialized so the latest database state always wins.
  Future<void> rescheduleAll() {
    final next = _pending.then((_) => _runReschedule());
    _pending = next.catchError((_) {});
    return next;
  }

  Future<void> _runReschedule() async {
    if (!_initialized) {
      await _client.initialize();
      _initialized = true;
    }

    final nowUtc = _clock().toUtc();
    final rows =
        await (_db.select(_db.timeBlocks)
              ..where((t) => t.deletedAt.isNull())
              ..orderBy([
                (t) => OrderingTerm.asc(t.startAt),
                (t) => OrderingTerm.asc(t.id),
              ]))
            .get();

    final upcoming = <ScheduledBlockNotification>[];
    for (final row in rows) {
      final startAt = DateTime.parse(row.startAt).toUtc();
      if (!startAt.isAfter(nowUtc)) continue;

      final endAt = DateTime.parse(row.endAt).toUtc();
      final kind = TimeBlockKind.fromValue(row.kind);
      final protectedKind = row.protectedKind == null
          ? null
          : ProtectedBlockKind.fromValue(row.protectedKind!);
      final label = kind == TimeBlockKind.protected && protectedKind != null
          ? protectedBlockKindLabel(protectedKind)
          : 'Bloque planificado';

      upcoming.add(
        ScheduledBlockNotification(
          id: notificationIdForBlock(row.id),
          blockId: row.id,
          title: row.title,
          body: '${formatBlockTimeRange(startAt, endAt)} · $label',
          scheduledAt: startAt,
        ),
      );
      if (upcoming.length >= maxScheduledBlockNotifications) break;
    }

    final pending = await _client.pendingNotifications();
    for (final entry in pending) {
      if (entry.payload == null ||
          !entry.payload!.startsWith(habitNotificationPayloadPrefix)) {
        await _client.cancel(entry.id);
      }
    }
    for (final item in upcoming) {
      await _client.schedule(item);
    }
  }
}
