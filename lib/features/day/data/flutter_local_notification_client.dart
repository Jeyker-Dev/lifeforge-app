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

  static const _channelId = 'block_start';
  static const _channelName = 'Inicio de bloques';
  static const _channelDescription =
      'Avisos locales al empezar un bloque planificado.';

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDescription,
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
  Future<void> schedule(ScheduledBlockNotification notification) async {
    if (_isFlutterTest) return;
    final scheduledDate = tz.TZDateTime.from(
      notification.scheduledAt.toUtc(),
      tz.UTC,
    );
    try {
      await _plugin.zonedSchedule(
        id: notification.id,
        title: notification.title,
        body: notification.body,
        scheduledDate: scheduledDate,
        notificationDetails: _details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        payload: notification.blockId,
      );
    } on PlatformException {
      try {
        await _plugin.zonedSchedule(
          id: notification.id,
          title: notification.title,
          body: notification.body,
          scheduledDate: scheduledDate,
          notificationDetails: _details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: notification.blockId,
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
