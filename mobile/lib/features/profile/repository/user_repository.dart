import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';

class UserRepository {
  final ApiClient _apiClient;

  UserRepository(this._apiClient);

  /// PUT /api/Auth/change-password/{userId} (EYS.WebAPI AuthController)
  Future<bool> updateProfile(int userId, Map<String, dynamic> updateData) async {
    try {
      final response = await _apiClient.put(
        '/Auth/change-password/$userId',
        data: {
          'password': updateData['Password'] ?? updateData['password'] ?? '',
        },
      );
      return response.statusCode == 200 || response.statusCode == 204;
    } on DioException catch (e) {
      debugPrint('Şifre Güncelleme Hatası: ${e.message}');
      return false;
    }
  }
}

final userRepositoryProvider = Provider<UserRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return UserRepository(apiClient);
});
