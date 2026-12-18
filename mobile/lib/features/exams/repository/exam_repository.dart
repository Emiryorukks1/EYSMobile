import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';

class ExamRepository {
  final ApiClient _apiClient;

  ExamRepository(this._apiClient);

  /// GET /api/Exams
  Future<List<Map<String, dynamic>>> getExams() async {
    try {
      final response = await _apiClient.get('/Exams');
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is List) {
          return List<Map<String, dynamic>>.from(data);
        }
      }
      return [];
    } on DioException catch (e) {
      debugPrint('Sınavları Çekme Hatası: ${e.message}');
      return [];
    }
  }

  /// POST /api/Exams
  Future<bool> createExam({
    required String name,
    required DateTime examDate,
    required String examType,
    double price = 0,
    int seasonId = 1,
    int examTemplateId = 1,
  }) async {
    try {
      final response = await _apiClient.post('/Exams', data: {
        'name': name,
        'examDate': examDate.toIso8601String(),
        'examType': examType,
        'price': price,
        'seasonId': seasonId,
        'examTemplateId': examTemplateId,
      });
      return ApiClient.isResponseSuccess(response);
    } on DioException catch (e) {
      debugPrint('Sınav Oluşturma Hatası: ${e.message}');
      return false;
    }
  }

  /// POST /api/Exams/register
  Future<bool> registerStudentToExam({required int studentId, required int examId}) async {
    try {
      final response = await _apiClient.post('/Exams/register', data: {
        'studentId': studentId,
        'examId': examId,
      });
      return ApiClient.isResponseSuccess(response);
    } on DioException catch (e) {
      debugPrint('Sınava Kayıt Hatası: ${e.message}');
      return false;
    }
  }

  /// GET /api/Analytics/dashboard/{studentId}
  Future<Map<String, dynamic>?> getStudentDashboard(int studentId) async {
    try {
      final response = await _apiClient.get('/Analytics/dashboard/$studentId');
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is Map<String, dynamic>) return data;
      }
      return null;
    } on DioException catch (e) {
      debugPrint('Öğrenci Analiz Özeti Hatası: ${e.message}');
      return null;
    }
  }

  /// GET /api/Analytics/history/{studentId}
  Future<List<Map<String, dynamic>>> getStudentScoreHistory(int studentId) async {
    try {
      final response = await _apiClient.get('/Analytics/history/$studentId');
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is List) {
          return List<Map<String, dynamic>>.from(data);
        }
      }
      return [];
    } on DioException catch (e) {
      debugPrint('Sınav Geçmişi Hatası: ${e.message}');
      return [];
    }
  }

  /// GET /api/Analytics/subjects/{studentId}
  Future<List<Map<String, dynamic>>> getSubjectAnalysis(int studentId) async {
    try {
      final response = await _apiClient.get('/Analytics/subjects/$studentId');
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is List) {
          return List<Map<String, dynamic>>.from(data);
        }
      }
      return [];
    } on DioException catch (e) {
      debugPrint('Ders Analizi Hatası: ${e.message}');
      return [];
    }
  }

  /// GET /api/Analytics/classroom/{classroomId}/exam/{examId}
  Future<Map<String, dynamic>?> getClassroomExamAnalytics(int classroomId, int examId) async {
    try {
      final response = await _apiClient.get('/Analytics/classroom/$classroomId/exam/$examId');
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is Map<String, dynamic>) return data;
      }
      return null;
    } on DioException catch (e) {
      debugPrint('Sınıf Sınav Analizi Hatası: ${e.message}');
      return null;
    }
  }

  /// GET /api/Analytics/classroom/{classroomId}
  Future<List<Map<String, dynamic>>> getClassroomTrend(int classroomId) async {
    try {
      final response = await _apiClient.get('/Analytics/classroom/$classroomId');
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is List) {
          return List<Map<String, dynamic>>.from(data);
        }
      }
      return [];
    } on DioException catch (e) {
      debugPrint('Sınıf Trend Analizi Hatası: ${e.message}');
      return [];
    }
  }

  /// GET /api/ExamResults/{examId}/student/{studentId}
  Future<Map<String, dynamic>?> getStudentExamDetail(int examId, int studentId) async {
    try {
      final response = await _apiClient.get('/ExamResults/$examId/student/$studentId');
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is Map<String, dynamic>) return data;
      }
      return null;
    } on DioException catch (e) {
      debugPrint('Sınav Detayı Hatası: ${e.message}');
      return null;
    }
  }

  /// GET /api/Classrooms
  Future<List<Map<String, dynamic>>> getClassrooms() async {
    try {
      final response = await _apiClient.get('/Classrooms');
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is List) {
          return List<Map<String, dynamic>>.from(data);
        }
      }
      return [];
    } on DioException catch (e) {
      debugPrint('Sınıfları Çekme Hatası: ${e.message}');
      return [];
    }
  }
}

final examRepositoryProvider = Provider<ExamRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return ExamRepository(apiClient);
});
