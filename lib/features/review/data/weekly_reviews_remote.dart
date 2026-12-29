import 'package:dio/dio.dart';

import '../../../core/sync/sync_exceptions.dart';
import '../domain/weekly_review.dart';

/// Payload sent on `PUT /weekly-reviews/{id}`.
class WeeklyReviewPushPayload {
  const WeeklyReviewPushPayload({
    required this.id,
    required this.weekStart,
    required this.neglectedAreas,
    required this.updatedAt,
    this.lesson,
    this.deletedAt,
  });

  final String id;
  final String weekStart;
  final List<NeglectedArea> neglectedAreas;
  final String? lesson;
  final String updatedAt;
  final String? deletedAt;

  Map<String, dynamic> toJson() => {
    'week_start': weekStart,
    'neglected_areas': neglectedAreas.map((n) => n.toJson()).toList(),
    'lesson': lesson,
    'updated_at': updatedAt,
    'deleted_at': deletedAt,
  };
}

/// Canonical weekly review record returned by the API.
class RemoteWeeklyReview {
  const RemoteWeeklyReview({
    required this.id,
    required this.weekStart,
    required this.neglectedAreas,
    required this.lesson,
    required this.updatedAt,
    required this.deletedAt,
    required this.serverUpdatedAt,
  });

  factory RemoteWeeklyReview.fromJson(Map<String, dynamic> json) =>
      RemoteWeeklyReview(
        id: json['id'] as String,
        weekStart: json['week_start'] as String,
        neglectedAreas: (json['neglected_areas'] as List<dynamic>)
            .map((item) => NeglectedArea.fromJson(item as Map<String, dynamic>))
            .toList(),
        lesson: json['lesson'] as String?,
        updatedAt: json['updated_at'] as String,
        deletedAt: json['deleted_at'] as String?,
        serverUpdatedAt: json['server_updated_at'] as String,
      );

  final String id;
  final String weekStart;
  final List<NeglectedArea> neglectedAreas;
  final String? lesson;
  final String updatedAt;
  final String? deletedAt;
  final String serverUpdatedAt;
}

/// Response of `GET /weekly-reviews`.
class WeeklyReviewsPullResponse {
  const WeeklyReviewsPullResponse({
    required this.weeklyReviews,
    required this.cursor,
  });

  factory WeeklyReviewsPullResponse.fromJson(Map<String, dynamic> json) =>
      WeeklyReviewsPullResponse(
        weeklyReviews: (json['weekly_reviews'] as List<dynamic>)
            .map(
              (item) =>
                  RemoteWeeklyReview.fromJson(item as Map<String, dynamic>),
            )
            .toList(),
        cursor: json['cursor'] as String?,
      );

  final List<RemoteWeeklyReview> weeklyReviews;
  final String? cursor;
}

/// Gateway to the `/weekly-reviews` endpoints on the LifeForge API.
abstract interface class WeeklyReviewsRemote {
  Future<RemoteWeeklyReview> putWeeklyReview(WeeklyReviewPushPayload payload);

  Future<WeeklyReviewsPullResponse> pullWeeklyReviews({String? since});
}

/// [WeeklyReviewsRemote] backed by an authenticated [Dio] client.
class HttpWeeklyReviewsRemote implements WeeklyReviewsRemote {
  HttpWeeklyReviewsRemote(this._dio);

  final Dio _dio;

  @override
  Future<RemoteWeeklyReview> putWeeklyReview(
    WeeklyReviewPushPayload payload,
  ) async {
    try {
      final response = await _dio.put<Map<String, dynamic>>(
        '/weekly-reviews/${payload.id}',
        data: payload.toJson(),
      );
      return RemoteWeeklyReview.fromJson(response.data!);
    } on DioException catch (error) {
      throwMappedDioSyncError(error);
    }
  }

  @override
  Future<WeeklyReviewsPullResponse> pullWeeklyReviews({String? since}) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/weekly-reviews',
        queryParameters: since == null ? null : {'since': since},
      );
      return WeeklyReviewsPullResponse.fromJson(response.data!);
    } on DioException catch (error) {
      throwMappedDioSyncError(error);
    }
  }
}
