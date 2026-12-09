import 'package:dio/dio.dart';

import '../../../core/sync/sync_exceptions.dart';

/// Payload sent on `PUT /habit-checks/{id}`.
class HabitCheckPushPayload {
  const HabitCheckPushPayload({
    required this.id,
    required this.habitId,
    required this.date,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String habitId;
  final String date;
  final String updatedAt;
  final String? deletedAt;

  Map<String, dynamic> toJson() => {
    'habit_id': habitId,
    'date': date,
    'updated_at': updatedAt,
    'deleted_at': deletedAt,
  };
}

/// Canonical habit check-in record returned by the API.
class RemoteHabitCheck {
  const RemoteHabitCheck({
    required this.id,
    required this.habitId,
    required this.date,
    required this.updatedAt,
    required this.deletedAt,
    required this.serverUpdatedAt,
  });

  factory RemoteHabitCheck.fromJson(Map<String, dynamic> json) =>
      RemoteHabitCheck(
        id: json['id'] as String,
        habitId: json['habit_id'] as String,
        date: json['date'] as String,
        updatedAt: json['updated_at'] as String,
        deletedAt: json['deleted_at'] as String?,
        serverUpdatedAt: json['server_updated_at'] as String,
      );

  final String id;
  final String habitId;
  final String date;
  final String updatedAt;
  final String? deletedAt;
  final String serverUpdatedAt;
}

/// Response of `GET /habit-checks`.
class HabitChecksPullResponse {
  const HabitChecksPullResponse({
    required this.habitChecks,
    required this.cursor,
  });

  factory HabitChecksPullResponse.fromJson(Map<String, dynamic> json) =>
      HabitChecksPullResponse(
        habitChecks: (json['habit_checks'] as List<dynamic>)
            .map(
              (item) => RemoteHabitCheck.fromJson(item as Map<String, dynamic>),
            )
            .toList(),
        cursor: json['cursor'] as String?,
      );

  final List<RemoteHabitCheck> habitChecks;
  final String? cursor;
}

/// Gateway to the `/habit-checks` endpoints on the LifeForge API.
abstract interface class HabitChecksRemote {
  Future<RemoteHabitCheck> putHabitCheck(HabitCheckPushPayload payload);

  Future<HabitChecksPullResponse> pullHabitChecks({String? since});
}

/// [HabitChecksRemote] backed by an authenticated [Dio] client.
class HttpHabitChecksRemote implements HabitChecksRemote {
  HttpHabitChecksRemote(this._dio);

  final Dio _dio;

  @override
  Future<RemoteHabitCheck> putHabitCheck(HabitCheckPushPayload payload) async {
    try {
      final response = await _dio.put<Map<String, dynamic>>(
        '/habit-checks/${payload.id}',
        data: payload.toJson(),
      );
      return RemoteHabitCheck.fromJson(response.data!);
    } on DioException catch (error) {
      throwMappedDioSyncError(error);
    }
  }

  @override
  Future<HabitChecksPullResponse> pullHabitChecks({String? since}) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/habit-checks',
        queryParameters: since == null ? null : {'since': since},
      );
      return HabitChecksPullResponse.fromJson(response.data!);
    } on DioException catch (error) {
      throwMappedDioSyncError(error);
    }
  }
}
