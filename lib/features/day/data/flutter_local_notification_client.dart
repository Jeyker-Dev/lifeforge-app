import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
// ignore: depend_on_referenced_packages
import 'package:timezone/timezone.dart' as tz;

import '../domain/block_notification_scheduler.dart';

/// [LocalNotificationClient] backed by `flutter_local_notifications`.
class FlutterLocalNotificationClient implements LocalNotificationClient {
  FlutterLocalNotificationClient([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static bool get _isFlutterTest =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  static const _blockDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'block_start',
      'Inicio de bloques',
      channelDescription: 'Avisos locales al empezar un bloque planificado.',
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  static const _habitDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'habit_reminder',
      'Recordatorios de hábitos',
      channelDescription: 'Avisos locales para hábitos diarios sin registro.',
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  final FlutterLocalNotificationsPlugin _plugin;

  @override
  Future<void> initialize() async {
    if (_isFlutterTest) return;
    try {
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      );
      await _plugin.initialize(settings: settings);
      if (defaultTargetPlatform == TargetPlatform.android) {
        final android = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        await android?.requestNotificationsPermission();
      }
    } on MissingPluginException {
      // No native notification host in VM/headless tests.
    } on PlatformException {
      // Permission denial or unsupported host must not block offline writes.
    }
  }

  @override
  Future<void> schedule(ScheduledBlockNotification notification) =>
      _zonedSchedule(
        id: notification.id,
        title: notification.title,
        body: notification.body,
        scheduledAt: notification.scheduledAt,
        details: _blockDetails,
        payload: notification.blockId,
      );

  @override
  Future<void> scheduleHabit(
    ScheduledHabitNotification notification,
  ) => _zonedSchedule(
    id: notification.id,
    title: notification.title,
    body: notification.body,
    scheduledAt: notification.scheduledAt,
    details: _habitDetails,
    payload:
        '$habitNotificationPayloadPrefix${notification.habitId}:${notification.date}',
  );

  Future<void> _zonedSchedule({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledAt,
    required NotificationDetails details,
    required String payload,
  }) async {
    if (_isFlutterTest) return;
    final scheduledDate = tz.TZDateTime.from(scheduledAt.toUtc(), tz.UTC);
    try {
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: scheduledDate,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        payload: payload,
      );
    } on PlatformException {
      try {
        await _plugin.zonedSchedule(
          id: id,
          title: title,
          body: body,
          scheduledDate: scheduledDate,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: payload,
        );
      } on PlatformException {
        // Ignore if OS rejects scheduling without permission.
      } on MissingPluginException {
        // Ignore in headless tests.
      }
    } on MissingPluginException {
      // Ignore in headless tests.
    }
  }

  @override
  Future<List<PendingLocalNotification>> pendingNotifications() async {
    if (_isFlutterTest) return const [];
    try {
      final pending = await _plugin.pendingNotificationRequests();
      return [for (final req in pending) (id: req.id, payload: req.payload)];
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  @override
  Future<void> cancel(int id) async {
    if (_isFlutterTest) return;
    try {
      await _plugin.cancel(id: id);
    } on MissingPluginException {
      // Ignore in headless tests.
    } on PlatformException {
      // Ignore OS errors.
    }
  }

  @override
  Future<void> cancelAll() async {
    if (_isFlutterTest) return;
    try {
      await _plugin.cancelAll();
    } on MissingPluginException {
      // Ignore in headless tests.
    } on PlatformException {
      // Ignore OS errors.
    }
  }
}
