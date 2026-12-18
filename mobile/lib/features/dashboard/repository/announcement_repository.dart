import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';

class AnnouncementRepository {
  final ApiClient _apiClient;

  AnnouncementRepository(this._apiClient);

  /// GET /api/Announcements
  Future<List<Map<String, dynamic>>> getAnnouncements() async {
    try {
      final response = await _apiClient.get('/Announcements');
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is List) {
          return List<Map<String, dynamic>>.from(data);
        }
      }
      return [];
    } on DioException catch (e) {
      debugPrint('Duyuru Çekme Hatası: ${e.message}');
      return [];
    }
  }

  /// POST /api/Announcements
  Future<bool> createAnnouncement(Map<String, dynamic> announcementData) async {
    try {
      final response = await _apiClient.post('/Announcements', data: announcementData);
      return ApiClient.isResponseSuccess(response);
    } on DioException catch (e) {
      debugPrint('Duyuru Ekleme Hatası: ${e.message}');
      return false;
    }
  }

  /// DELETE /api/Announcements/{id}
  Future<bool> deleteAnnouncement(int id) async {
    try {
      final response = await _apiClient.delete('/Announcements/$id');
      return ApiClient.isResponseSuccess(response);
    } on DioException catch (e) {
      debugPrint('Duyuru Silme Hatası: ${e.message}');
      return false;
    }
  }
}

final announcementRepositoryProvider = Provider<AnnouncementRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return AnnouncementRepository(apiClient);
});
