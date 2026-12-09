import 'package:dio/dio.dart';

import '../../../core/sync/sync_exceptions.dart';

/// Payload sent on `PUT /habits/{id}`.
class HabitPushPayload {
  const HabitPushPayload({
    required this.id,
    required this.goalId,
    required this.title,
    required this.frequencyPerWeek,
    this.reminderTime,
    required this.status,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String goalId;
  final String title;
  final int frequencyPerWeek;
  final String? reminderTime;
  final String status;
  final String updatedAt;
  final String? deletedAt;

  Map<String, dynamic> toJson() => {
    'goal_id': goalId,
    'title': title,
    'frequency_per_week': frequencyPerWeek,
    'reminder_time': reminderTime,
    'status': status,
    'updated_at': updatedAt,
    'deleted_at': deletedAt,
  };
}

/// Canonical habit record returned by the API.
class RemoteHabit {
  const RemoteHabit({
    required this.id,
    required this.goalId,
    required this.title,
    required this.frequencyPerWeek,
    required this.reminderTime,
    required this.status,
    required this.updatedAt,
    required this.deletedAt,
    required this.serverUpdatedAt,
  });

  factory RemoteHabit.fromJson(Map<String, dynamic> json) => RemoteHabit(
    id: json['id'] as String,
    goalId: json['goal_id'] as String,
    title: json['title'] as String,
    frequencyPerWeek: (json['frequency_per_week'] as num).toInt(),
    reminderTime: json['reminder_time'] as String?,
    status: json['status'] as String,
    updatedAt: json['updated_at'] as String,
    deletedAt: json['deleted_at'] as String?,
    serverUpdatedAt: json['server_updated_at'] as String,
  );

  final String id;
  final String goalId;
  final String title;
  final int frequencyPerWeek;
  final String? reminderTime;
  final String status;
  final String updatedAt;
  final String? deletedAt;
  final String serverUpdatedAt;
}

/// Response of `GET /habits`.
class HabitsPullResponse {
  const HabitsPullResponse({required this.habits, required this.cursor});

  factory HabitsPullResponse.fromJson(Map<String, dynamic> json) =>
      HabitsPullResponse(
        habits: (json['habits'] as List<dynamic>)
            .map((item) => RemoteHabit.fromJson(item as Map<String, dynamic>))
            .toList(),
        cursor: json['cursor'] as String?,
      );

  final List<RemoteHabit> habits;
  final String? cursor;
}

/// Gateway to the `/habits` endpoints on the LifeForge API.
abstract interface class HabitsRemote {
  Future<RemoteHabit> putHabit(HabitPushPayload payload);

  Future<HabitsPullResponse> pullHabits({String? since});
}

/// [HabitsRemote] backed by an authenticated [Dio] client.
class HttpHabitsRemote implements HabitsRemote {
  HttpHabitsRemote(this._dio);

  final Dio _dio;

  @override
  Future<RemoteHabit> putHabit(HabitPushPayload payload) async {
    try {
      final response = await _dio.put<Map<String, dynamic>>(
        '/habits/${payload.id}',
        data: payload.toJson(),
      );
      return RemoteHabit.fromJson(response.data!);
    } on DioException catch (error) {
      throwMappedDioSyncError(error);
    }
  }

  @override
  Future<HabitsPullResponse> pullHabits({String? since}) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/habits',
        queryParameters: since == null ? null : {'since': since},
      );
      return HabitsPullResponse.fromJson(response.data!);
    } on DioException catch (error) {
      throwMappedDioSyncError(error);
    }
  }
}
