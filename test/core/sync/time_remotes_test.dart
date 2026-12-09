import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeforge/core/sync/sync_exceptions.dart';
import 'package:lifeforge/features/day/data/time_blocks_remote.dart';
import 'package:lifeforge/features/tracking/data/time_entries_remote.dart';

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
    'HttpTimeBlocksRemote pushes and pulls using exact API wire contract',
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
                'id': 'b-1',
                'date': '2026-11-28',
                'start_at': '2026-11-28T09:00:00Z',
                'end_at': '2026-11-28T10:00:00Z',
                'kind': 'goal',
                'goal_id': 'g-1',
                'goal_action_id': 'a-1',
                'protected_kind': null,
                'title': 'Deep work',
                'note': 'Focus',
                'updated_at': '2026-11-28T08:00:00Z',
                'deleted_at': null,
                'server_updated_at': '2026-11-28T08:01:00Z',
              },
            );
          }
          lastGet = options;
          return (
            statusCode: 200,
            body: {
              'time_blocks': [
                {
                  'id': 'b-1',
                  'date': '2026-11-28',
                  'start_at': '2026-11-28T09:00:00Z',
                  'end_at': '2026-11-28T10:00:00Z',
                  'kind': 'protected',
                  'goal_id': null,
                  'goal_action_id': null,
                  'protected_kind': 'rest',
                  'title': 'Break',
                  'note': null,
                  'updated_at': '2026-11-28T08:00:00Z',
                  'deleted_at': null,
                  'server_updated_at': '2026-11-28T08:01:00Z',
                },
              ],
              'cursor': '2026-11-28T08:01:00Z',
            },
          );
        });

      final remote = HttpTimeBlocksRemote(dio);
      final pushed = await remote.putTimeBlock(
        const TimeBlockPushPayload(
          id: 'b-1',
          date: '2026-11-28',
          startAt: '2026-11-28T09:00:00.000Z',
          endAt: '2026-11-28T10:00:00.000Z',
          kind: 'goal',
          goalId: 'g-1',
          goalActionId: 'a-1',
          protectedKind: null,
          title: 'Deep work',
          note: 'Focus',
          updatedAt: '2026-11-28T08:00:00.000Z',
          deletedAt: null,
        ),
      );
      expect(lastPut?.path, '/time-blocks/b-1');
      expect(
        (lastPut?.data as Map<String, dynamic>)['start_at'],
        '2026-11-28T09:00:00.000Z',
      );
      expect(pushed.goalActionId, 'a-1');
      expect(pushed.serverUpdatedAt, '2026-11-28T08:01:00Z');

      final pulled = await remote.pullTimeBlocks(since: 'c-0');
      expect(lastGet?.path, '/time-blocks');
      expect(lastGet?.queryParameters, {'since': 'c-0'});
      expect(pulled.timeBlocks.single.protectedKind, 'rest');
      expect(pulled.cursor, '2026-11-28T08:01:00Z');
    },
  );

  test(
    'HttpTimeEntriesRemote pushes, pulls, and maps 4xx/5xx errors',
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
                'id': 'e-1',
                'started_at': '2026-11-28T09:00:00Z',
                'ended_at': '2026-11-28T09:45:00Z',
                'goal_id': 'g-1',
                'block_id': 'b-1',
                'updated_at': '2026-11-28T09:45:00Z',
                'deleted_at': null,
                'server_updated_at': '2026-11-28T09:46:00Z',
              },
            );
          }
          return (
            statusCode: 200,
            body: {'time_entries': <Map<String, dynamic>>[], 'cursor': 'c-1'},
          );
        });

      final remote = HttpTimeEntriesRemote(dio);
      final pushed = await remote.putTimeEntry(
        const TimeEntryPushPayload(
          id: 'e-1',
          startedAt: '2026-11-28T09:00:00.000Z',
          endedAt: '2026-11-28T09:45:00.000Z',
          goalId: 'g-1',
          blockId: 'b-1',
          updatedAt: '2026-11-28T09:45:00.000Z',
          deletedAt: null,
        ),
      );
      expect(lastPut?.path, '/time-entries/e-1');
      expect(pushed.blockId, 'b-1');

      final pulled = await remote.pullTimeEntries();
      expect(pulled.timeEntries, isEmpty);
      expect(pulled.cursor, 'c-1');

      status = 409;
      await expectLater(
        remote.pullTimeEntries(),
        throwsA(
          isA<SyncClientException>().having((e) => e.statusCode, 'code', 409),
        ),
      );

      status = 503;
      await expectLater(
        remote.pullTimeEntries(),
        throwsA(isA<SyncNetworkException>()),
      );
    },
  );
}
