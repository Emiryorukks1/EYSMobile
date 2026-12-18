import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';

class AssignmentRepository {
  final ApiClient _apiClient;

  AssignmentRepository(this._apiClient);

  /// GET /api/Homeworks
  Future<List<Map<String, dynamic>>> getAllHomeworks() async {
    try {
      final response = await _apiClient.get('/Homeworks');
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is List) {
          return List<Map<String, dynamic>>.from(data);
        }
      }
      return [];
    } on DioException catch (e) {
      debugPrint('Tüm Ödevleri Çekme Hatası: ${e.message}');
      return [];
    }
  }

  /// GET /api/Homeworks/classroom/{classroomId}
  Future<List<Map<String, dynamic>>> getClassroomHomeworks(int classroomId) async {
    try {
      final response = await _apiClient.get('/Homeworks/classroom/$classroomId');
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is List) {
          return List<Map<String, dynamic>>.from(data);
        }
      }
      return [];
    } on DioException catch (e) {
      debugPrint('Ödevleri Çekme Hatası: ${e.message}');
      return [];
    }
  }

  /// POST /api/Homeworks (multipart/form-data)
  Future<bool> createHomework({
    required String title,
    required String description,
    required DateTime dueDate,
    required int classroomId,
    required int teacherId,
    required int lessonId,
  }) async {
    try {
      final formData = FormData.fromMap({
        'Title': title,
        'Description': description,
        'DueDate': dueDate.toIso8601String(),
        'ClassroomId': classroomId,
        'TeacherId': teacherId,
        'LessonId': lessonId,
      });
      final response = await _apiClient.post('/Homeworks', data: formData);
      return ApiClient.isResponseSuccess(response);
    } on DioException catch (e) {
      debugPrint('Ödev Ekleme Hatası: ${e.message}');
      return false;
    }
  }

  /// DELETE /api/Homeworks/{id}
  Future<bool> deleteHomework(int id) async {
    try {
      final response = await _apiClient.delete('/Homeworks/$id');
      return ApiClient.isResponseSuccess(response);
    } on DioException catch (e) {
      debugPrint('Ödev Silme Hatası: ${e.message}');
      return false;
    }
  }
}

final assignmentRepositoryProvider = Provider<AssignmentRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return AssignmentRepository(apiClient);
});
