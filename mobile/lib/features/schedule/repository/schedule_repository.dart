import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';

class ScheduleRepository {
  final ApiClient _apiClient;

  ScheduleRepository(this._apiClient);

  /// GET /api/WeeklySchedules veya /api/WeeklySchedules/classroom/{classroomId}
  Future<List<Map<String, dynamic>>> getSchedules({int? classroomId, int? teacherId}) async {
    try {
      final path = classroomId != null
          ? '/WeeklySchedules/classroom/$classroomId'
          : '/WeeklySchedules';
      final response = await _apiClient.get(
        path,
        queryParameters: teacherId != null ? {'teacherId': teacherId} : null,
      );
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is List) {
          return List<Map<String, dynamic>>.from(data);
        }
      }
      return [];
    } on DioException catch (e) {
      debugPrint('Ders Programı Çekme Hatası: ${e.message}');
      return [];
    }
  }

  /// POST /api/WeeklySchedules
  Future<bool> createSchedule({
    required int classroomId,
    required int dayOfWeek,
    required String startTime,
    required String endTime,
    required int lessonId,
    required int teacherId,
  }) async {
    try {
      final response = await _apiClient.post('/WeeklySchedules', data: {
        'classroomId': classroomId,
        'dayOfWeek': dayOfWeek,
        'startTime': startTime,
        'endTime': endTime,
        'lessonId': lessonId,
        'teacherId': teacherId,
      });
      return ApiClient.isResponseSuccess(response);
    } on DioException catch (e) {
      debugPrint('Ders Programı Ekleme Hatası: ${e.message}');
      return false;
    }
  }

  /// DELETE /api/WeeklySchedules/{id}
  Future<bool> deleteSchedule(int id) async {
    try {
      final response = await _apiClient.delete('/WeeklySchedules/$id');
      return ApiClient.isResponseSuccess(response);
    } on DioException catch (e) {
      debugPrint('Ders Programı Silme Hatası: ${e.message}');
      return false;
    }
  }

  /// POST /api/PrivateLessons
  Future<bool> createPrivateLesson({
    required int teacherId,
    required int studentId,
    required int lessonId,
    required DateTime lessonDate,
    int durationMinutes = 45,
    String? description,
  }) async {
    try {
      final response = await _apiClient.post('/PrivateLessons', data: {
        'teacherId': teacherId,
        'studentId': studentId,
        'lessonId': lessonId,
        'lessonDate': lessonDate.toIso8601String(),
        'durationMinutes': durationMinutes,
        'description': description ?? 'Birebir Özel Ders / Etüt',
      });
      return ApiClient.isResponseSuccess(response);
    } on DioException catch (e) {
      debugPrint('Özel Ders Oluşturma Hatası: ${e.message}');
      return false;
    }
  }

  /// PUT /api/PrivateLessons/complete/{id}
  Future<bool> completePrivateLesson(int id) async {
    try {
      final response = await _apiClient.put('/PrivateLessons/complete/$id');
      return ApiClient.isResponseSuccess(response);
    } on DioException catch (e) {
      debugPrint('Özel Ders Tamamlama Hatası: ${e.message}');
      return false;
    }
  }

  /// DELETE /api/PrivateLessons/{id}
  Future<bool> deletePrivateLesson(int id) async {
    try {
      final response = await _apiClient.delete('/PrivateLessons/$id');
      return ApiClient.isResponseSuccess(response);
    } on DioException catch (e) {
      debugPrint('Özel Ders Silme Hatası: ${e.message}');
      return false;
    }
  }

  /// GET /api/LessonLogs veya /api/LessonLogs/classroom/{classroomId}
  Future<List<Map<String, dynamic>>> getLessonLogs({int? classroomId}) async {
    try {
      final path = classroomId != null ? '/LessonLogs/classroom/$classroomId' : '/LessonLogs';
      final response = await _apiClient.get(path);
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is List) {
          return List<Map<String, dynamic>>.from(data);
        }
      }
      return [];
    } on DioException catch (e) {
      debugPrint('Ders Defteri Çekme Hatası: ${e.message}');
      return [];
    }
  }

  /// POST /api/LessonLogs
  Future<bool> createLessonLog(Map<String, dynamic> logData) async {
    try {
      final response = await _apiClient.post('/LessonLogs', data: logData);
      return ApiClient.isResponseSuccess(response);
    } on DioException catch (e) {
      debugPrint('Ders Defteri Ekleme Hatası: ${e.message}');
      return false;
    }
  }

  /// GET /api/PrivateLessons/teacher/{teacherId}
  Future<List<Map<String, dynamic>>> getTeacherPrivateLessons(int teacherId) async {
    try {
      final response = await _apiClient.get('/PrivateLessons/teacher/$teacherId');
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is List) {
          return List<Map<String, dynamic>>.from(data);
        }
      }
      return [];
    } on DioException catch (e) {
      debugPrint('Özel Ders Çekme Hatası: ${e.message}');
      return [];
    }
  }

  /// GET /api/PrivateLessons/student/{studentId}
  Future<List<Map<String, dynamic>>> getStudentPrivateLessons(int studentId) async {
    try {
      final response = await _apiClient.get('/PrivateLessons/student/$studentId');
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is List) {
          return List<Map<String, dynamic>>.from(data);
        }
      }
      return [];
    } on DioException catch (e) {
      debugPrint('Öğrenci Özel Ders Çekme Hatası: ${e.message}');
      return [];
    }
  }
}

final scheduleRepositoryProvider = Provider<ScheduleRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return ScheduleRepository(apiClient);
});
