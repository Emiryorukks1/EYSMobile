import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';

class AiCoachRepository {
  final ApiClient _apiClient;

  AiCoachRepository(this._apiClient);

  /// POST /api/QuestionBank/ask-ai
  Future<Map<String, dynamic>?> askAiQuestion({
    required String lessonName,
    required String topicName,
    String difficulty = 'Orta',
  }) async {
    try {
      final response = await _apiClient.post(
        '/QuestionBank/ask-ai',
        data: {
          'lessonName': lessonName,
          'topicName': topicName,
          'difficulty': difficulty,
        },
      );
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is Map<String, dynamic>) return data;
      }
      return null;
    } on DioException catch (e) {
      debugPrint('AI Soru Üretme Hatası: ${e.message}');
      return null;
    }
  }

  /// GET /api/QuestionBank
  Future<List<Map<String, dynamic>>> getQuestionBank({int? lessonId, String? difficulty}) async {
    try {
      final qp = <String, dynamic>{};
      if (lessonId != null) qp['lessonId'] = lessonId;
      if (difficulty != null && difficulty.isNotEmpty) qp['difficulty'] = difficulty;
      final response = await _apiClient.get(
        '/QuestionBank',
        queryParameters: qp.isEmpty ? null : qp,
      );
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is List) return List<Map<String, dynamic>>.from(data);
      }
      return [];
    } on DioException catch (e) {
      debugPrint('Soru Bankası Çekme Hatası: ${e.message}');
      return [];
    }
  }

  /// POST /api/QuestionBank
  Future<bool> createQuestion({
    required String questionText,
    required String optionA,
    required String optionB,
    required String optionC,
    required String optionD,
    required String correctOption,
    required int lessonId,
    int? topicId,
    String difficulty = 'Orta',
  }) async {
    try {
      final response = await _apiClient.post(
        '/QuestionBank',
        data: {
          'questionText': questionText,
          'optionA': optionA,
          'optionB': optionB,
          'optionC': optionC,
          'optionD': optionD,
          'correctOption': correctOption,
          'lessonId': lessonId,
          'topicId': topicId,
          'difficulty': difficulty,
        },
      );
      return ApiClient.isResponseSuccess(response);
    } on DioException catch (e) {
      debugPrint('Soru Bankasına Ekleme Hatası: ${e.message}');
      return false;
    }
  }

  /// DELETE /api/QuestionBank/{id}
  Future<bool> deleteQuestion(int id) async {
    try {
      final response = await _apiClient.delete('/QuestionBank/$id');
      return ApiClient.isResponseSuccess(response);
    } on DioException catch (e) {
      debugPrint('Soru Silme Hatası: ${e.message}');
      return false;
    }
  }

  // ===========================================================================
  // SANAL KÜTÜPHANE & POMODORO (FocusSessions)
  // ===========================================================================

  /// GET /api/FocusSessions/rooms
  Future<List<Map<String, dynamic>>> getFocusRooms() async {
    try {
      final response = await _apiClient.get('/FocusSessions/rooms');
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is List) return List<Map<String, dynamic>>.from(data);
      }
      return [];
    } on DioException catch (e) {
      debugPrint('Çalışma Odaları Çekme Hatası: ${e.message}');
      return [];
    }
  }

  /// GET /api/FocusSessions/student/{studentId}
  Future<Map<String, dynamic>?> getStudentFocusStats(int studentId) async {
    try {
      final response = await _apiClient.get('/FocusSessions/student/$studentId');
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is Map<String, dynamic>) return data;
      }
      return null;
    } on DioException catch (e) {
      debugPrint('Odak İstatistikleri Hatası: ${e.message}');
      return null;
    }
  }

  /// POST /api/FocusSessions
  Future<bool> saveFocusSession({
    required int studentId,
    required String lessonName,
    required String roomName,
    required int durationMinutes,
    bool isCompleted = true,
  }) async {
    try {
      final response = await _apiClient.post(
        '/FocusSessions',
        data: {
          'studentId': studentId,
          'lessonName': lessonName,
          'roomName': roomName,
          'durationMinutes': durationMinutes,
          'isCompleted': isCompleted,
        },
      );
      return ApiClient.isResponseSuccess(response);
    } on DioException catch (e) {
      debugPrint('Odak Seansı Kaydetme Hatası: ${e.message}');
      return false;
    }
  }

  // ===========================================================================
  // HAFTALIK YOL HARİTASI (StudentTasks)
  // ===========================================================================

  /// GET /api/StudentTasks/student/{studentId}
  Future<List<Map<String, dynamic>>> getStudentTasks(int studentId) async {
    try {
      final response = await _apiClient.get('/StudentTasks/student/$studentId');
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is List) return List<Map<String, dynamic>>.from(data);
      }
      return [];
    } on DioException catch (e) {
      debugPrint('Yol Haritası Görevleri Çekme Hatası: ${e.message}');
      return [];
    }
  }

  /// POST /api/StudentTasks
  Future<Map<String, dynamic>?> createStudentTask({
    required int studentId,
    required String dayOfWeek,
    required String title,
    required String lessonName,
    required int targetQuestions,
  }) async {
    try {
      final response = await _apiClient.post(
        '/StudentTasks',
        data: {
          'studentId': studentId,
          'dayOfWeek': dayOfWeek,
          'title': title,
          'lessonName': lessonName,
          'targetQuestions': targetQuestions,
        },
      );
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is Map<String, dynamic>) return data;
      }
      return null;
    } on DioException catch (e) {
      debugPrint('Yol Haritası Görevi Ekleme Hatası: ${e.message}');
      return null;
    }
  }

  /// PUT /api/StudentTasks/{id}/complete
  Future<Map<String, dynamic>?> completeStudentTask({
    required int taskId,
    required int correctCount,
    required int incorrectCount,
  }) async {
    try {
      final response = await _apiClient.put(
        '/StudentTasks/$taskId/complete',
        data: {
          'correctCount': correctCount,
          'incorrectCount': incorrectCount,
        },
      );
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is Map<String, dynamic>) return data;
        // Başarılı ama gövdesiz yanıt (örn. 204): başarıyı null'dan ayırmak için boş harita döner.
        return <String, dynamic>{};
      }
      return null;
    } on DioException catch (e) {
      debugPrint('Yol Haritası Görevi Tamamlama Hatası: ${e.message}');
      return null;
    }
  }

  /// DELETE /api/StudentTasks/{id}
  Future<bool> deleteStudentTask(int taskId) async {
    try {
      final response = await _apiClient.delete('/StudentTasks/$taskId');
      return ApiClient.isResponseSuccess(response);
    } on DioException catch (e) {
      debugPrint('Yol Haritası Görevi Silme Hatası: ${e.message}');
      return false;
    }
  }
}

final aiCoachRepositoryProvider = Provider<AiCoachRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return AiCoachRepository(apiClient);
});
