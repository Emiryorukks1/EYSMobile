import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/isar_manager.dart';
import '../router/app_router.dart';
import '../session/session_manager.dart';

// Canlı API adresi (varsayılan: https://api.eys.sametcakmak.net/api).
// Yerel geliştirme için derleme sırasında değiştirilebilir:
//   flutter run --dart-define=API_BASE_URL=http://10.0.2.2:5289/api
const String baseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://api.eys.sametcakmak.net/api',
);

// Token gerektirmeyen (oturum açılmadan çağrılan) uç noktalar.
const List<String> _publicPaths = ['/Auth/login', '/Auth/register', '/Auth/forgot-password'];

class ApiClient {
  late final Dio _dio;

  /// Her istekte güncel token'ı okumak için kullanılır.
  final String? Function() _readToken;

  /// Sunucu 401 (yetkisiz) döndüğünde çağrılır (oturum düşürülür).
  final Future<void> Function() _onUnauthorized;

  ApiClient({
    required String? Function() readToken,
    required Future<void> Function() onUnauthorized,
  })  : _readToken = readToken,
        _onUnauthorized = onUnauthorized {
    _dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 15),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );

    // Kimlik doğrulama: Her isteğe "Authorization: Bearer <token>" ekler,
    // 401 gelirse oturumu kapatır.
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final token = _readToken();
          if (token != null && token.isNotEmpty && !_isPublic(options.path)) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        onError: (error, handler) async {
          final isUnauthorized = error.response?.statusCode == 401;
          if (isUnauthorized && !_isPublic(error.requestOptions.path)) {
            await _onUnauthorized();
          }
          handler.next(error);
        },
      ),
    );

    // İstekleri ve yanıtları SADECE debug modda logla.
    // Header'lar loglanmaz; aksi halde token terminale/loglara düşer.
    if (kDebugMode) {
      _dio.interceptors.add(LogInterceptor(
        request: true,
        requestHeader: false,
        requestBody: true,
        responseHeader: false,
        responseBody: true,
        error: true,
      ));
    }
  }

  static bool _isPublic(String path) =>
      _publicPaths.any((p) => path.toLowerCase().startsWith(p.toLowerCase()));

  /// Canlı API'nin standart `ApiResponse<T>` zarfını (`{ success, message, data, errors }`)
  /// açarak doğrudan `data` içeriğini döndürür.
  static dynamic unwrapData(dynamic body) {
    if (body is Map<String, dynamic> && body.containsKey('data')) {
      if (body['success'] == false) {
        return null;
      }
      return body['data'];
    }
    return body;
  }

  /// HTTP yanıtının hem status kodu hem de `ApiResponse.success` açısından başarılı olup olmadığını kontrol eder.
  static bool isResponseSuccess(Response response) {
    final code = response.statusCode ?? 0;
    if (code < 200 || code >= 300) return false;
    final body = response.data;
    if (body is Map<String, dynamic> && body.containsKey('success')) {
      return body['success'] == true;
    }
    return true;
  }

  // HTTP GET İsteği
  Future<Response> get(String path, {Map<String, dynamic>? queryParameters}) async {
    return await _dio.get(path, queryParameters: queryParameters);
  }

  // HTTP POST İsteği
  Future<Response> post(String path, {dynamic data}) async {
    return await _dio.post(path, data: data);
  }

  // HTTP PUT İsteği
  Future<Response> put(String path, {dynamic data}) async {
    return await _dio.put(path, data: data);
  }

  // HTTP DELETE İsteği
  Future<Response> delete(String path) async {
    return await _dio.delete(path);
  }
}

// Tüm projede bu köprüyü kullanabilmek için Provider tanımı
final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(
    readToken: () => ref.read(ramSessionProvider)?.token,
    onUnauthorized: () async {
      // Oturum zaten yoksa tekrar tekrar yönlendirme yapma.
      if (ref.read(ramSessionProvider) == null) return;
      await ref.read(sessionManagerProvider).clear();
      ref.read(routerProvider).go('/login');
    },
  );
});
