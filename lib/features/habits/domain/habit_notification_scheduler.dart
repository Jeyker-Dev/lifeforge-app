import 'package:drift/drift.dart';

import '../../../core/db/app_database.dart';
import '../../day/domain/block_notification_scheduler.dart';
import '../../week/domain/weekly_summary.dart';
import 'habit.dart';

/// Rolling day horizon scheduled ahead for habit reminders.
const habitReminderWindowDays = 7;

/// Maximum habit reminder notifications scheduled at once.
const maxScheduledHabitNotifications = 64;

/// Computes a deterministic positive notification ID for a `(habitId, date)`
/// pair with bit 30 set so it never collides with block notification IDs.
int notificationIdForHabitDay(String habitId, String date) {
  var hash = 0x811c9dc5;
  for (final codeUnit in '$habitId:$date'.codeUnits) {
    hash ^= codeUnit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return (hash & 0x3fffffff) | 0x40000000;
}

/// Coordinates device-local habit reminder notifications from Drift state (S5).
class HabitNotificationScheduler {
  HabitNotificationScheduler(
    this._db,
    this._client, {
    DateTime Function()? clock,
    LocalTimeConverter? toLocal,
  }) : _clock = clock ?? _utcNow,
       _toLocal = toLocal;

  final AppDatabase _db;
  final LocalNotificationClient _client;
  final DateTime Function() _clock;
  final LocalTimeConverter? _toLocal;
  bool _initialized = false;
  Future<void> _pending = Future<void>.value();

  static DateTime _utcNow() => DateTime.now().toUtc();

  /// Cancels stale habit reminders and schedules upcoming reminders on days
  /// without a check-in. Concurrent calls are serialized.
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
    final localNow = _toLocal != null ? _toLocal(nowUtc) : nowUtc.toLocal();
    final customOffset = _toLocal == null
        ? null
        : localNow.difference(
            DateTime.utc(
              nowUtc.year,
              nowUtc.month,
              nowUtc.day,
              nowUtc.hour,
              nowUtc.minute,
              nowUtc.second,
              nowUtc.millisecond,
              nowUtc.microsecond,
            ),
          );

    final habitRows = await _db
        .customSelect(
          '''
      SELECT h.id,
             h.title,
             h.frequency_per_week,
             h.reminder_time
      FROM habits h
      LEFT JOIN goals g ON g.id = h.goal_id
      WHERE h.deleted_at IS NULL
        AND h.status = ?
        AND h.reminder_time IS NOT NULL
        AND (g.id IS NULL OR g.deleted_at IS NULL)
      ORDER BY h.id ASC
      ''',
          variables: [Variable.withString(HabitStatus.active.value)],
          readsFrom: {_db.habits, _db.goals},
        )
        .get();

    final windowDates = [
      for (var offset = 0; offset < habitReminderWindowDays; offset++)
        DateTime(localNow.year, localNow.month, localNow.day + offset),
    ];
    final windowDateStrs = windowDates.map(_formatDate).toList();

    final checkedPairs = <(String, String)>{};
    if (habitRows.isNotEmpty) {
      final habitIds = habitRows.map((r) => r.read<String>('id')).toList();
      final checkRows =
          await (_db.select(_db.habitChecks)..where(
                (t) =>
                    t.habitId.isIn(habitIds) &
                    t.date.isIn(windowDateStrs) &
                    t.deletedAt.isNull(),
              ))
              .get();
      for (final row in checkRows) {
        checkedPairs.add((row.habitId, row.date));
      }
    }

    final upcoming = <ScheduledHabitNotification>[];
    for (final row in habitRows) {
      final habitId = row.read<String>('id');
      final title = row.read<String>('title');
      final frequency = row.read<int>('frequency_per_week');
      final reminderTime = row.read<String>('reminder_time');
      final parsed = _parseHourMinute(reminderTime);
      if (parsed == null) continue;

      for (var i = 0; i < windowDates.length; i++) {
        final day = windowDates[i];
        final dateStr = windowDateStrs[i];
        if (checkedPairs.contains((habitId, dateStr))) continue;

        final scheduledUtc = customOffset == null
            ? DateTime(
                day.year,
                day.month,
                day.day,
                parsed.hour,
                parsed.minute,
              ).toUtc()
            : DateTime.utc(
                day.year,
                day.month,
                day.day,
                parsed.hour,
                parsed.minute,
              ).subtract(customOffset);
        if (!scheduledUtc.isAfter(nowUtc)) continue;

        upcoming.add(
          ScheduledHabitNotification(
            id: notificationIdForHabitDay(habitId, dateStr),
            habitId: habitId,
            date: dateStr,
            title: title,
            body: _reminderBody(frequency),
            scheduledAt: scheduledUtc,
          ),
        );
      }
    }

    upcoming.sort((a, b) {
      final timeCmp = a.scheduledAt.compareTo(b.scheduledAt);
      return timeCmp != 0 ? timeCmp : a.id.compareTo(b.id);
    });
    final capped = upcoming.take(maxScheduledHabitNotifications);

    final pending = await _client.pendingNotifications();
    for (final entry in pending) {
      if (entry.payload != null &&
          entry.payload!.startsWith(habitNotificationPayloadPrefix)) {
        await _client.cancel(entry.id);
      }
    }
    for (final item in capped) {
      await _client.scheduleHabit(item);
    }
  }

  static ({int hour, int minute})? _parseHourMinute(String value) {
    if (!habitReminderTimePattern.hasMatch(value)) return null;
    final parts = value.split(':');
    return (hour: int.parse(parts[0]), minute: int.parse(parts[1]));
  }

  static String _reminderBody(int frequencyPerWeek) => frequencyPerWeek == 1
      ? 'Hábito · 1 vez por semana'
      : 'Hábito · $frequencyPerWeek veces por semana';

  static String _formatDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}
