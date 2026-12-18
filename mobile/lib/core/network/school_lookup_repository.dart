import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'api_client.dart';

/// Sınıflar, öğrenciler, dersler ve dönemler gibi ortak yönetim listelerini
/// canlı EYS API'sinden (/api/Classrooms, /api/Students, /api/Lessons, /api/Seasons) çeker.
class SchoolLookupRepository {
  final ApiClient _apiClient;

  SchoolLookupRepository(this._apiClient);

  /// GET /api/Classrooms
  Future<List<Map<String, dynamic>>> getClassrooms() async {
    try {
      final response = await _apiClient.get('/Classrooms');
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is List) return List<Map<String, dynamic>>.from(data);
      }
      return [];
    } on DioException catch (e) {
      debugPrint('Sınıflar Çekme Hatası: ${e.message}');
      return [];
    }
  }

  /// GET /api/Students
  Future<List<Map<String, dynamic>>> getAllStudents() async {
    try {
      final response = await _apiClient.get('/Students');
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is List) return List<Map<String, dynamic>>.from(data);
      }
      return [];
    } on DioException catch (e) {
      debugPrint('Öğrenciler Çekme Hatası: ${e.message}');
      return [];
    }
  }

  /// GET /api/Students/classroom/{classroomId}
  Future<List<Map<String, dynamic>>> getStudentsByClassroom(int classroomId) async {
    try {
      final response = await _apiClient.get('/Students/classroom/$classroomId');
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is List) return List<Map<String, dynamic>>.from(data);
      }
      return [];
    } on DioException catch (e) {
      debugPrint('Sınıf Öğrencileri Çekme Hatası: ${e.message}');
      return [];
    }
  }

  /// GET /api/Teachers
  Future<List<Map<String, dynamic>>> getTeachers() async {
    try {
      final response = await _apiClient.get('/Teachers');
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is List) return List<Map<String, dynamic>>.from(data);
      }
      return [];
    } on DioException catch (e) {
      debugPrint('Öğretmenler Çekme Hatası: ${e.message}');
      return [];
    }
  }

  /// GET /api/Lessons
  Future<List<Map<String, dynamic>>> getLessons() async {
    try {
      final response = await _apiClient.get('/Lessons');
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is List) return List<Map<String, dynamic>>.from(data);
      }
      return [];
    } on DioException catch (e) {
      debugPrint('Dersler Çekme Hatası: ${e.message}');
      return [];
    }
  }

  /// GET /api/Dashboard/summary
  Future<Map<String, dynamic>?> getDashboardSummary() async {
    try {
      final response = await _apiClient.get('/Dashboard/summary');
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is Map<String, dynamic>) return data;
      }
      return null;
    } on DioException catch (e) {
      debugPrint('Dashboard Özeti Hatası: ${e.message}');
      return null;
    }
  }

  /// GET /api/Seasons
  Future<String?> getActiveSeasonName() async {
    try {
      final response = await _apiClient.get('/Seasons');
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is List && data.isNotEmpty) {
          final list = data.cast<Map<String, dynamic>>();
          final active = list.firstWhere(
            (s) => s['isActive'] == true,
            orElse: () => list.first,
          );
          return active['name']?.toString();
        }
      }
      return null;
    } on DioException catch (e) {
      debugPrint('Dönemler Çekme Hatası: ${e.message}');
      return null;
    }
  }
}

final schoolLookupRepositoryProvider = Provider<SchoolLookupRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return SchoolLookupRepository(apiClient);
});
