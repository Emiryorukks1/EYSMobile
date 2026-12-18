import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';

class PaymentRepository {
  final ApiClient _apiClient;

  PaymentRepository(this._apiClient);

  /// GET /api/Payments/student/{studentId}
  Future<List<Map<String, dynamic>>> getUserPayments(int studentId) async {
    try {
      final response = await _apiClient.get('/Payments/student/$studentId');
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is List) {
          final rawList = List<Map<String, dynamic>>.from(data);
          return rawList.map((item) {
            final isPaid = item['isPaid'] == true;
            final dueDateStr = item['dueDate']?.toString().split('T').first ?? '';
            final paidDateStr = item['paidDate']?.toString().split('T').first;
            return {
              ...item,
              'title': item['paymentType'] ?? item['title'] ?? 'Taksit / Ödeme',
              'subtitle': isPaid
                  ? (paidDateStr != null ? 'Ödendi ($paidDateStr)' : 'Ödendi')
                  : 'Son Ödeme: $dueDateStr',
            };
          }).toList();
        }
      }
      return [];
    } on DioException catch (e) {
      debugPrint('Ödeme Bilgileri Hatası: ${e.message}');
      return [];
    }
  }

  /// GET /api/Payments (Tüm ödemeler - Yönetici/Muhasebe)
  Future<List<Map<String, dynamic>>> getAllPayments() async {
    try {
      final response = await _apiClient.get('/Payments');
      if (ApiClient.isResponseSuccess(response)) {
        final data = ApiClient.unwrapData(response.data);
        if (data is List) {
          return List<Map<String, dynamic>>.from(data);
        }
      }
      return [];
    } on DioException catch (e) {
      debugPrint('Tüm Ödemeleri Çekme Hatası: ${e.message}');
      return [];
    }
  }

  /// POST /api/Payments/{paymentId}/pay
  Future<bool> makePayment(int paymentId) async {
    try {
      final response = await _apiClient.post('/Payments/$paymentId/pay');
      return ApiClient.isResponseSuccess(response);
    } on DioException catch (e) {
      debugPrint('Ödeme Yapma Hatası: ${e.message}');
      return false;
    }
  }
}

final paymentRepositoryProvider = Provider<PaymentRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return PaymentRepository(apiClient);
});
