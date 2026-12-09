import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeforge/core/sync/sync_exceptions.dart';
import 'package:lifeforge/features/habits/data/habit_checks_remote.dart';
import 'package:lifeforge/features/habits/data/habits_remote.dart';

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this._handler);

  final ({int statusCode, Map<String, dynamic> body}) Function(
    RequestOptions options,
  )
  _handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final res = _handler(options);
    return ResponseBody.fromString(
      jsonEncode(res.body),
      res.statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test(
    'HttpHabitsRemote pushes and pulls using exact API wire contract',
    () async {
      RequestOptions? lastPut;
      RequestOptions? lastGet;
      final dio = Dio(BaseOptions(baseUrl: 'http://test'))
        ..httpClientAdapter = _StubAdapter((options) {
          if (options.method == 'PUT') {
            lastPut = options;
            return (
              statusCode: 200,
              body: {
                'id': 'h-1',
                'goal_id': 'g-1',
                'title': 'Meditar',
                'frequency_per_week': 5,
                'reminder_time': '08:00',
                'status': 'active',
                'updated_at': '2026-12-09T08:00:00Z',
                'deleted_at': null,
                'server_updated_at': '2026-12-09T08:01:00Z',
              },
            );
          }
          lastGet = options;
          return (
            statusCode: 200,
            body: {
              'habits': [
                {
                  'id': 'h-1',
                  'goal_id': 'g-1',
                  'title': 'Meditar',
                  'frequency_per_week': 5,
                  'reminder_time': '08:00',
                  'status': 'active',
                  'updated_at': '2026-12-09T08:00:00Z',
                  'deleted_at': null,
                  'server_updated_at': '2026-12-09T08:01:00Z',
                },
              ],
              'cursor': '2026-12-09T08:01:00Z',
            },
          );
        });

      final remote = HttpHabitsRemote(dio);
      final pushed = await remote.putHabit(
        const HabitPushPayload(
          id: 'h-1',
          goalId: 'g-1',
          title: 'Meditar',
          frequencyPerWeek: 5,
          reminderTime: '08:00',
          status: 'active',
          updatedAt: '2026-12-09T08:00:00.000Z',
        ),
      );
      expect(lastPut?.path, '/habits/h-1');
      final sent = lastPut?.data as Map<String, dynamic>;
      expect(sent['goal_id'], 'g-1');
      expect(sent['frequency_per_week'], 5);
      expect(sent['reminder_time'], '08:00');
      expect(pushed.frequencyPerWeek, 5);
      expect(pushed.serverUpdatedAt, '2026-12-09T08:01:00Z');

      final pulled = await remote.pullHabits(since: 'c-0');
      expect(lastGet?.path, '/habits');
      expect(lastGet?.queryParameters, {'since': 'c-0'});
      expect(pulled.habits.single.title, 'Meditar');
      expect(pulled.cursor, '2026-12-09T08:01:00Z');
    },
  );

  test(
    'HttpHabitChecksRemote pushes, pulls, and maps 4xx/5xx errors',
    () async {
      var status = 200;
      RequestOptions? lastPut;
      final dio = Dio(BaseOptions(baseUrl: 'http://test'))
        ..httpClientAdapter = _StubAdapter((options) {
          if (status != 200) {
            return (statusCode: status, body: {'detail': 'err'});
          }
          if (options.method == 'PUT') {
            lastPut = options;
            return (
              statusCode: 200,
              body: {
                'id': 'c-1',
                'habit_id': 'h-1',
                'date': '2026-12-09',
                'updated_at': '2026-12-09T09:00:00Z',
                'deleted_at': null,
                'server_updated_at': '2026-12-09T09:01:00Z',
              },
            );
          }
          return (
            statusCode: 200,
            body: {'habit_checks': <Map<String, dynamic>>[], 'cursor': 'c-1'},
          );
        });

      final remote = HttpHabitChecksRemote(dio);
      final pushed = await remote.putHabitCheck(
        const HabitCheckPushPayload(
          id: 'c-1',
          habitId: 'h-1',
          date: '2026-12-09',
          updatedAt: '2026-12-09T09:00:00.000Z',
        ),
      );
      expect(lastPut?.path, '/habit-checks/c-1');
      expect((lastPut?.data as Map<String, dynamic>)['habit_id'], 'h-1');
      expect(pushed.date, '2026-12-09');

      final pulled = await remote.pullHabitChecks();
      expect(pulled.habitChecks, isEmpty);
      expect(pulled.cursor, 'c-1');

      status = 409;
      await expectLater(
        remote.pullHabitChecks(),
        throwsA(
          isA<SyncClientException>().having((e) => e.statusCode, 'code', 409),
        ),
      );

      status = 503;
      await expectLater(
        remote.pullHabitChecks(),
        throwsA(isA<SyncNetworkException>()),
      );
    },
  );
}
