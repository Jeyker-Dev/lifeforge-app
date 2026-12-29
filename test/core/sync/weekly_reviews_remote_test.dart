import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeforge/core/sync/sync_exceptions.dart';
import 'package:lifeforge/features/review/data/weekly_reviews_remote.dart';
import 'package:lifeforge/features/review/domain/weekly_review.dart';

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
  test('HttpWeeklyReviewsRemote uses the API wire contract', () async {
    var status = 200;
    RequestOptions? lastPut;
    RequestOptions? lastGet;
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
              'id': 'r-1',
              'week_start': '2026-12-07',
              'neglected_areas': [
                {'area_id': 'a-1', 'reason': 'unrealistic_plan'},
              ],
              'lesson': 'Menos metas',
              'updated_at': '2026-12-13T20:00:00Z',
              'deleted_at': null,
              'server_updated_at': '2026-12-13T20:00:01Z',
            },
          );
        }
        lastGet = options;
        return (
          statusCode: 200,
          body: {
            'weekly_reviews': [
              {
                'id': 'r-1',
                'week_start': '2026-12-07',
                'neglected_areas': <Map<String, dynamic>>[],
                'lesson': null,
                'updated_at': '2026-12-13T20:00:00Z',
                'deleted_at': '2026-12-14T08:00:00Z',
                'server_updated_at': '2026-12-14T08:00:01Z',
              },
            ],
            'cursor': '2026-12-14T08:00:01Z',
          },
        );
      });

    final remote = HttpWeeklyReviewsRemote(dio);
    final pushed = await remote.putWeeklyReview(
      const WeeklyReviewPushPayload(
        id: 'r-1',
        weekStart: '2026-12-07',
        neglectedAreas: [
          NeglectedArea(areaId: 'a-1', reason: NeglectReason.unrealisticPlan),
        ],
        lesson: 'Menos metas',
        updatedAt: '2026-12-13T20:00:00Z',
      ),
    );
    expect(lastPut?.path, '/weekly-reviews/r-1');
    expect(lastPut?.data, {
      'week_start': '2026-12-07',
      'neglected_areas': [
        {'area_id': 'a-1', 'reason': 'unrealistic_plan'},
      ],
      'lesson': 'Menos metas',
      'updated_at': '2026-12-13T20:00:00Z',
      'deleted_at': null,
    });
    expect(pushed.neglectedAreas.single.reason, NeglectReason.unrealisticPlan);
    expect(pushed.serverUpdatedAt, '2026-12-13T20:00:01Z');

    final pulled = await remote.pullWeeklyReviews(since: 'c-0');
    expect(lastGet?.path, '/weekly-reviews');
    expect(lastGet?.queryParameters, {'since': 'c-0'});
    expect(pulled.weeklyReviews.single.deletedAt, '2026-12-14T08:00:00Z');
    expect(pulled.weeklyReviews.single.lesson, isNull);
    expect(pulled.cursor, '2026-12-14T08:00:01Z');

    final payload = const WeeklyReviewPushPayload(
      id: 'r-1',
      weekStart: '2026-12-07',
      neglectedAreas: [],
      updatedAt: '2026-12-13T20:00:00Z',
    );
    status = 409;
    await expectLater(
      remote.putWeeklyReview(payload),
      throwsA(
        isA<SyncClientException>().having((e) => e.statusCode, 'code', 409),
      ),
    );
    status = 503;
    await expectLater(
      remote.putWeeklyReview(payload),
      throwsA(isA<SyncNetworkException>()),
    );
  });
}
