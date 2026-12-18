import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';

class CoachingRepository {
  final ApiClient _apiClient;

  CoachingRepository(this._apiClient);

  /// GET /api/Coaching/mentor/{teacherId}
  Future<List<Map<String, dynamic>>> getMentorStudents(int teacherId) async {
    try {
      final response = await _apiClient.get('/Coaching/mentor/$teacherId');
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is List) return List<Map<String, dynamic>>.from(data);
      }
      return [];
    } on DioException catch (e) {
      debugPrint('Mentör Öğrenci Listesi Hatası: ${e.message}');
      return [];
    }
  }

  /// GET /api/Coaching/student/{studentId}
  Future<List<Map<String, dynamic>>> getStudentNotes(int studentId) async {
    try {
      final response = await _apiClient.get('/Coaching/student/$studentId');
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is List) return List<Map<String, dynamic>>.from(data);
      }
      return [];
    } on DioException catch (e) {
      debugPrint('Koçluk Notları Çekme Hatası: ${e.message}');
      return [];
    }
  }

  /// POST /api/Coaching/notes
  Future<bool> addCoachingNote({
    required int studentId,
    required int teacherId,
    required String riskStatus,
    required String note,
    required String nextGoal,
  }) async {
    try {
      final response = await _apiClient.post(
        '/Coaching/notes',
        data: {
          'studentId': studentId,
          'teacherId': teacherId,
          'riskStatus': riskStatus,
          'note': note,
          'nextGoal': nextGoal,
        },
      );
      return ApiClient.isResponseSuccess(response);
    } on DioException catch (e) {
      debugPrint('Koçluk Notu Kaydetme Hatası: ${e.message}');
      return false;
    }
  }
}

final coachingRepositoryProvider = Provider<CoachingRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return CoachingRepository(apiClient);
});
