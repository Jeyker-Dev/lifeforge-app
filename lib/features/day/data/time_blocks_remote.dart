import 'package:dio/dio.dart';

import '../../../core/sync/sync_exceptions.dart';

/// Payload sent on `PUT /time-blocks/{id}`.
class TimeBlockPushPayload {
  const TimeBlockPushPayload({
    required this.id,
    required this.date,
    required this.startAt,
    required this.endAt,
    required this.kind,
    this.goalId,
    this.goalActionId,
    this.protectedKind,
    required this.title,
    this.note,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String date;
  final String startAt;
  final String endAt;
  final String kind;
  final String? goalId;
  final String? goalActionId;
  final String? protectedKind;
  final String title;
  final String? note;
  final String updatedAt;
  final String? deletedAt;

  Map<String, dynamic> toJson() => {
    'date': date,
    'start_at': startAt,
    'end_at': endAt,
    'kind': kind,
    'goal_id': goalId,
    'goal_action_id': goalActionId,
    'protected_kind': protectedKind,
    'title': title,
    'note': note,
    'updated_at': updatedAt,
    'deleted_at': deletedAt,
  };
}

/// Canonical time block record returned by the API.
class RemoteTimeBlock {
  const RemoteTimeBlock({
    required this.id,
    required this.date,
    required this.startAt,
    required this.endAt,
    required this.kind,
    required this.goalId,
    required this.goalActionId,
    required this.protectedKind,
    required this.title,
    required this.note,
    required this.updatedAt,
    required this.deletedAt,
    required this.serverUpdatedAt,
  });

  factory RemoteTimeBlock.fromJson(Map<String, dynamic> json) =>
      RemoteTimeBlock(
        id: json['id'] as String,
        date: json['date'] as String,
        startAt: json['start_at'] as String,
        endAt: json['end_at'] as String,
        kind: json['kind'] as String,
        goalId: json['goal_id'] as String?,
        goalActionId: json['goal_action_id'] as String?,
        protectedKind: json['protected_kind'] as String?,
        title: json['title'] as String,
        note: json['note'] as String?,
        updatedAt: json['updated_at'] as String,
        deletedAt: json['deleted_at'] as String?,
        serverUpdatedAt: json['server_updated_at'] as String,
      );

  final String id;
  final String date;
  final String startAt;
  final String endAt;
  final String kind;
  final String? goalId;
  final String? goalActionId;
  final String? protectedKind;
  final String title;
  final String? note;
  final String updatedAt;
  final String? deletedAt;
  final String serverUpdatedAt;
}

/// Response of `GET /time-blocks`.
class TimeBlocksPullResponse {
  const TimeBlocksPullResponse({
    required this.timeBlocks,
    required this.cursor,
  });

  factory TimeBlocksPullResponse.fromJson(Map<String, dynamic> json) =>
      TimeBlocksPullResponse(
        timeBlocks: (json['time_blocks'] as List<dynamic>)
            .map(
              (item) => RemoteTimeBlock.fromJson(item as Map<String, dynamic>),
            )
            .toList(),
        cursor: json['cursor'] as String?,
      );

  final List<RemoteTimeBlock> timeBlocks;
  final String? cursor;
}

/// Gateway to the `/time-blocks` endpoints on the LifeForge API.
abstract interface class TimeBlocksRemote {
  Future<RemoteTimeBlock> putTimeBlock(TimeBlockPushPayload payload);

  Future<TimeBlocksPullResponse> pullTimeBlocks({String? since});
}

/// [TimeBlocksRemote] backed by an authenticated [Dio] client.
class HttpTimeBlocksRemote implements TimeBlocksRemote {
  HttpTimeBlocksRemote(this._dio);

  final Dio _dio;

  @override
  Future<RemoteTimeBlock> putTimeBlock(TimeBlockPushPayload payload) async {
    try {
      final response = await _dio.put<Map<String, dynamic>>(
        '/time-blocks/${payload.id}',
        data: payload.toJson(),
      );
      return RemoteTimeBlock.fromJson(response.data!);
    } on DioException catch (error) {
      throwMappedDioSyncError(error);
    }
  }

  @override
  Future<TimeBlocksPullResponse> pullTimeBlocks({String? since}) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/time-blocks',
        queryParameters: since == null ? null : {'since': since},
      );
      return TimeBlocksPullResponse.fromJson(response.data!);
    } on DioException catch (error) {
      throwMappedDioSyncError(error);
    }
  }
}
