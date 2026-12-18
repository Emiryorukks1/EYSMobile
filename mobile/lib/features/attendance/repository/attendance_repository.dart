import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';
import '../model/student_attendance.dart';

class AttendanceRepository {
  final ApiClient _apiClient;

  AttendanceRepository(this._apiClient);

  /// POST /api/Attendances/batch
  /// Canlı API gövdesi: { classroomId, lessonId, date, records: [{ studentId, isPresent, note }] }
  Future<bool> submitAttendance({
    required int classroomId,
    required List<StudentAttendance> students,
    int lessonId = 1,
    DateTime? date,
  }) async {
    final lessonDate = (date ?? DateTime.now()).toIso8601String();
    final records = <Map<String, dynamic>>[];

    for (final student in students) {
      final studentId = int.tryParse(student.id);
      if (studentId == null) {
        debugPrint('Geçersiz öğrenci ID\'si: ${student.id}');
        return false;
      }

      final isPresent = student.status == AttendanceStatus.present ||
          student.status == AttendanceStatus.late;

      String? note = student.note?.trim().isNotEmpty == true ? student.note!.trim() : null;
      if (note == null) {
        if (student.status == AttendanceStatus.late) {
          note = 'Geç kaldı';
        } else if (student.status == AttendanceStatus.excused) {
          note = 'İzinli / Raporlu';
        }
      }

      records.add({
        'studentId': studentId,
        'isPresent': isPresent,
        'note': note,
      });
    }

    try {
      final response = await _apiClient.post(
        '/Attendances/batch',
        data: {
          'classroomId': classroomId,
          'lessonId': lessonId,
          'date': lessonDate,
          'studentStatuses': records,
        },
      );
      return ApiClient.isResponseSuccess(response);
    } on DioException catch (e) {
      debugPrint('Toplu Yoklama Kaydetme Hatası: ${e.message}');
      return false;
    }
  }

  /// GET /api/Attendances/student/{studentId}
  Future<List<Map<String, dynamic>>> getStudentHistory(int studentId) async {
    try {
      final response = await _apiClient.get('/Attendances/student/$studentId');
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is List) {
          return List<Map<String, dynamic>>.from(data);
        }
      }
      return [];
    } on DioException catch (e) {
      debugPrint('Öğrenci Yoklama Geçmişi Hatası: ${e.message}');
      return [];
    }
  }

  /// GET /api/Attendances/classroom/{classroomId}
  Future<List<Map<String, dynamic>>> getClassroomDaily(int classroomId, DateTime date) async {
    try {
      final response = await _apiClient.get(
        '/Attendances/classroom/$classroomId',
        queryParameters: {'date': date.toIso8601String()},
      );
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is List) {
          return List<Map<String, dynamic>>.from(data);
        }
      }
      return [];
    } on DioException catch (e) {
      debugPrint('Sınıf Yoklama Çekme Hatası: ${e.message}');
      return [];
    }
  }
}

final attendanceRepositoryProvider = Provider<AttendanceRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return AttendanceRepository(apiClient);
});
