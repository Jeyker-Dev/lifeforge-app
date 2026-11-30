import 'package:dio/dio.dart';

import '../../../core/sync/sync_exceptions.dart';

/// Payload sent on `PUT /time-entries/{id}`.
class TimeEntryPushPayload {
  const TimeEntryPushPayload({
    required this.id,
    required this.startedAt,
    required this.endedAt,
    this.goalId,
    this.blockId,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String startedAt;
  final String endedAt;
  final String? goalId;
  final String? blockId;
  final String updatedAt;
  final String? deletedAt;

  Map<String, dynamic> toJson() => {
    'started_at': startedAt,
    'ended_at': endedAt,
    'goal_id': goalId,
    'block_id': blockId,
    'updated_at': updatedAt,
    'deleted_at': deletedAt,
  };
}

/// Canonical time entry record returned by the API.
class RemoteTimeEntry {
  const RemoteTimeEntry({
    required this.id,
    required this.startedAt,
    required this.endedAt,
    required this.goalId,
    required this.blockId,
    required this.updatedAt,
    required this.deletedAt,
    required this.serverUpdatedAt,
  });

  factory RemoteTimeEntry.fromJson(Map<String, dynamic> json) =>
      RemoteTimeEntry(
        id: json['id'] as String,
        startedAt: json['started_at'] as String,
        endedAt: json['ended_at'] as String,
        goalId: json['goal_id'] as String?,
        blockId: json['block_id'] as String?,
        updatedAt: json['updated_at'] as String,
        deletedAt: json['deleted_at'] as String?,
        serverUpdatedAt: json['server_updated_at'] as String,
      );

  final String id;
  final String startedAt;
  final String endedAt;
  final String? goalId;
  final String? blockId;
  final String updatedAt;
  final String? deletedAt;
  final String serverUpdatedAt;
}

/// Response of `GET /time-entries`.
class TimeEntriesPullResponse {
  const TimeEntriesPullResponse({
    required this.timeEntries,
    required this.cursor,
  });

  factory TimeEntriesPullResponse.fromJson(Map<String, dynamic> json) =>
      TimeEntriesPullResponse(
        timeEntries: (json['time_entries'] as List<dynamic>)
            .map(
              (item) => RemoteTimeEntry.fromJson(item as Map<String, dynamic>),
            )
            .toList(),
        cursor: json['cursor'] as String?,
      );

  final List<RemoteTimeEntry> timeEntries;
  final String? cursor;
}

/// Gateway to the `/time-entries` endpoints on the LifeForge API.
abstract interface class TimeEntriesRemote {
  Future<RemoteTimeEntry> putTimeEntry(TimeEntryPushPayload payload);

  Future<TimeEntriesPullResponse> pullTimeEntries({String? since});
}

/// [TimeEntriesRemote] backed by an authenticated [Dio] client.
class HttpTimeEntriesRemote implements TimeEntriesRemote {
  HttpTimeEntriesRemote(this._dio);

  final Dio _dio;

  @override
  Future<RemoteTimeEntry> putTimeEntry(TimeEntryPushPayload payload) async {
    try {
      final response = await _dio.put<Map<String, dynamic>>(
        '/time-entries/${payload.id}',
        data: payload.toJson(),
      );
      return RemoteTimeEntry.fromJson(response.data!);
    } on DioException catch (error) {
      throwMappedDioSyncError(error);
    }
  }

  @override
  Future<TimeEntriesPullResponse> pullTimeEntries({String? since}) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/time-entries',
        queryParameters: since == null ? null : {'since': since},
      );
      return TimeEntriesPullResponse.fromJson(response.data!);
    } on DioException catch (error) {
      throwMappedDioSyncError(error);
    }
  }
}
