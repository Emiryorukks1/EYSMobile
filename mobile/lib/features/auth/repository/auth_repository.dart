import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import '../../../core/network/api_client.dart';
import '../../../core/validation/email_validator.dart';

/// Başarılı giriş sonrası canlı API (/api/Auth/login) tarafından dönen bilgiler.
class LoginResult {
  final String? token;
  final int? userId; // Öğrenci ise studentId, Öğretmen ise teacherId (AppUser.id İLE KARIŞTIRILMAZ)
  final int? appUserId; // AppUsers tablosundaki id
  final int? studentId; // Students tablosundaki gerçek id
  final int? teacherId; // Teachers tablosundaki gerçek id
  final int? classroomId;
  final String? role;
  final String? fullName;

  const LoginResult({
    this.token,
    this.userId,
    this.appUserId,
    this.studentId,
    this.teacherId,
    this.classroomId,
    this.role,
    this.fullName,
  });

  factory LoginResult.fromJson(Map<String, dynamic> rawJson) {
    final unwrapped = ApiClient.unwrapData(rawJson);
    final json = unwrapped is Map<String, dynamic> ? unwrapped : rawJson;

    final map = {for (final e in json.entries) e.key.toLowerCase(): e.value};
    dynamic pick(Map<String, dynamic> source, List<String> keys) {
      for (final k in keys) {
        if (source[k] != null) return source[k];
      }
      return null;
    }

    int? toInt(dynamic val) => val is int ? val : int.tryParse(val?.toString() ?? '');

    final rawUser = map['user'];
    final userMap = rawUser is Map<String, dynamic>
        ? {for (final e in rawUser.entries) e.key.toLowerCase(): e.value}
        : map;

    final appUserId = toInt(pick(userMap, ['id', 'appuserid']));
    final studentId = toInt(pick(userMap, ['studentid', 'relatedstudentid']));
    final teacherId = toInt(pick(userMap, ['teacherid', 'relatedteacherid']));

    // ÖNEMLİ: Eğer studentId veya teacherId null ise ASLA appUserId'yi studentId yerine
    // koymuyoruz; aksi halde AppUser.id = 2 olan kullanıcı Students/2 ("Buse Karaca") kaydını çeker!
    final effectiveUserId = studentId ?? teacherId;

    final firstName = pick(userMap, ['firstname', 'first_name'])?.toString() ?? '';
    final lastName = pick(userMap, ['lastname', 'last_name'])?.toString() ?? '';
    final combinedName = '$firstName $lastName'.trim();
    final rawFullName = pick(userMap, ['fullname', 'full_name', 'name', 'namesurname'])?.toString().trim();
    final resolvedFullName = (rawFullName != null && rawFullName.isNotEmpty && !rawFullName.contains('@'))
        ? rawFullName
        : (combinedName.isNotEmpty ? combinedName : null);

    return LoginResult(
      token: pick(map, ['token', 'accesstoken', 'access_token'])?.toString(),
      userId: effectiveUserId,
      appUserId: appUserId,
      studentId: studentId,
      teacherId: teacherId,
      classroomId: toInt(pick(userMap, ['classroomid'])),
      role: pick(userMap, ['role'])?.toString().toLowerCase(),
      fullName: resolvedFullName,
    );
  }
}

class RegisterOutcome {
  final bool success;
  final String message;
  final int? createdEntityId;

  const RegisterOutcome({
    required this.success,
    required this.message,
    this.createdEntityId,
  });
}

class AuthRepository {
  final ApiClient _apiClient;

  /// Kullanıcı kayıt olduğunda veya profilini güncellediğinde girdiği Ad Soyad'ı
  /// hem RAM'de hem de cihazda kalıcı JSON dosyasında tutarız.
  static final Map<String, String> _registeredNamesByUsername = {};
  static final Map<String, int> _registeredEntityIdsByUsername = {};
  static bool _diskNamesLoaded = false;

  AuthRepository(this._apiClient);

  static Future<File?> _profileNamesFile() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      return File('${dir.path}${Platform.pathSeparator}eys_profile_names.json');
    } catch (_) {
      return null;
    }
  }

  static Future<void> _ensureDiskNamesLoaded() async {
    if (_diskNamesLoaded) return;
    _diskNamesLoaded = true;
    try {
      final file = await _profileNamesFile();
      if (file == null || !await file.exists()) return;
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        decoded.forEach((key, value) {
          final k = key.toString().trim().toLowerCase();
          final v = value?.toString().trim() ?? '';
          if (k.isNotEmpty && v.isNotEmpty && !v.contains('@')) {
            _registeredNamesByUsername.putIfAbsent(k, () => v);
          }
        });
      }
    } catch (_) {}
  }

  static Future<void> saveLocalFullName(String? username, String? fullName) async {
    if (username == null || fullName == null) return;
    final cleanKey = username.trim().toLowerCase();
    final cleanName = fullName.trim();
    if (cleanKey.isEmpty || cleanName.isEmpty || cleanName.contains('@')) return;

    await _ensureDiskNamesLoaded();
    _registeredNamesByUsername[cleanKey] = cleanName;
    try {
      final file = await _profileNamesFile();
      if (file != null) {
        await file.writeAsString(jsonEncode(_registeredNamesByUsername));
      }
    } catch (_) {}
  }

  static Future<String?> loadCachedFullName(String? username) async {
    if (username == null) return null;
    await _ensureDiskNamesLoaded();
    return _registeredNamesByUsername[username.trim().toLowerCase()];
  }

  static String? getCachedFullName(String? username) {
    if (username == null) return null;
    return _registeredNamesByUsername[username.trim().toLowerCase()];
  }

  static int? getCachedEntityId(String? username) {
    if (username == null) return null;
    return _registeredEntityIdsByUsername[username.trim().toLowerCase()];
  }

  /// POST /api/Auth/login
  Future<LoginResult?> login(String emailOrUsername, String password) async {
    final cleanUser = emailOrUsername.trim();
    final cleanPass = password.trim();
    if (cleanUser.isEmpty || cleanPass.isEmpty) return null;

    try {
      final response = await _apiClient.post('/Auth/login', data: {
        'username': cleanUser,
        'password': cleanPass,
      });
      if (!ApiClient.isResponseSuccess(response)) return null;
      final data = response.data;
      if (data is Map<String, dynamic>) {
        final parsed = LoginResult.fromJson(data);
        // Gerçek JWT token dönmediyse asla başarılı giriş sayılmaz.
        if (parsed.token == null || parsed.token!.trim().isEmpty) {
          return null;
        }
        final cachedName = await loadCachedFullName(cleanUser);
        final cachedId = getCachedEntityId(cleanUser);
        if (parsed.fullName != null && parsed.fullName!.trim().isNotEmpty) {
          await saveLocalFullName(cleanUser, parsed.fullName);
        }
        return LoginResult(
          token: parsed.token,
          userId: parsed.userId ?? cachedId,
          appUserId: parsed.appUserId,
          studentId: parsed.studentId ?? (parsed.role == 'student' ? cachedId : null),
          teacherId: parsed.teacherId ?? (parsed.role == 'teacher' ? cachedId : null),
          classroomId: parsed.classroomId,
          role: parsed.role,
          fullName: parsed.fullName ?? cachedName,
        );
      }
      if (data is String) {
        final trimmed = data.trim();
        if (trimmed.length > 20 && trimmed.contains('.')) {
          return LoginResult(token: trimmed);
        }
      }
      return null;
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      if (code == 400 || code == 401 || code == 403 || code == 404) return null;
      rethrow;
    }
  }

  /// Gerçek Kayıt İşlemi:
  /// POST /api/Auth/register uç noktası token gerektirmez; doğrudan çağrılır.
  /// (Not: /api/Teachers ve /api/Students [Authorize] korumalı olduğu için kayıt
  /// anında değil, token alındıktan sonra veya doğrudan Auth/register ile bağlanır).
  Future<RegisterOutcome> registerWithDetails({
    required String fullName,
    required String usernameOrEmail,
    required String password,
    required String role,
    String? branch,
    bool skipDnsCheck = false,
  }) async {
    final cleanName = fullName.trim();
    final cleanUsername = usernameOrEmail.trim();
    final isTeacher = role.toLowerCase() == 'teacher';
    final apiRole = isTeacher ? 'Teacher' : 'Student';

    final nameCheck = EmailValidator.validateFullName(cleanName);
    if (!nameCheck.isValid) {
      return RegisterOutcome(
        success: false,
        message: nameCheck.errorMessage ?? 'Geçersiz Ad Soyad.',
      );
    }

    final emailCheck = skipDnsCheck
        ? EmailValidator.validateFormat(cleanUsername)
        : await EmailValidator.validateFullWithDns(cleanUsername);
    if (!emailCheck.isValid) {
      return RegisterOutcome(
        success: false,
        message: emailCheck.errorMessage ?? 'Geçersiz e-posta adresi.',
      );
    }

    if (password.contains(' ')) {
      return const RegisterOutcome(
        success: false,
        message: 'Şifre boşluk karakteri içeremez.',
      );
    }

    if (password.length < 6) {
      return const RegisterOutcome(
        success: false,
        message: 'Şifre en az 6 karakter olmalıdır.',
      );
    }

    try {
      final response = await _apiClient.post('/Auth/register', data: {
        'username': cleanUsername,
        'password': password,
        'role': apiRole,
        'relatedStudentId': null,
        'relatedTeacherId': null,
        'relatedParentId': null,
      });

      if (ApiClient.isResponseSuccess(response)) {
        await saveLocalFullName(cleanUsername, cleanName);
        return RegisterOutcome(
          success: true,
          message: '${isTeacher ? "Akademisyen" : "Öğrenci"} hesabınız "$cleanName" adına oluşturuldu! Şimdi giriş yapabilirsiniz.',
        );
      }

      final errMsg = _extractApiErrorMessage(response.data) ?? 'Kayıt işlemi başarısız oldu.';
      return RegisterOutcome(success: false, message: errMsg);
    } on DioException catch (e) {
      final errMsg = _extractApiErrorMessage(e.response?.data) ??
          'Kayıt hatası (${e.response?.statusCode ?? "Sunucu"}): Bu kullanıcı adı/e-posta zaten kayıtlı olabilir veya şifre kurallara uymuyor.';
      return RegisterOutcome(success: false, message: errMsg);
    } catch (e) {
      return RegisterOutcome(
        success: false,
        message: 'Beklenmeyen kayıt hatası: $e',
      );
    }
  }

  String? _extractApiErrorMessage(dynamic data) {
    if (data is Map<String, dynamic>) {
      final msg = data['message']?.toString();
      final errors = data['errors'];
      if (errors is List && errors.isNotEmpty) {
        return errors.first.toString();
      }
      if (errors is Map && errors.isNotEmpty) {
        final firstVal = errors.values.first;
        if (firstVal is List && firstVal.isNotEmpty) return firstVal.first.toString();
        return firstVal.toString();
      }
      if (msg != null && msg.isNotEmpty) return msg;
    }
    return null;
  }

  /// Eski imza ile uyumluluk için sarmalayıcı
  Future<bool> register(String name, String email, String password, String role) async {
    final res = await registerWithDetails(
      fullName: name,
      usernameOrEmail: email,
      password: password,
      role: role,
    );
    return res.success;
  }

  /// GET /api/Auth/me
  Future<Map<String, dynamic>?> getMe() async {
    try {
      final response = await _apiClient.get('/Auth/me');
      if (!ApiClient.isResponseSuccess(response)) return null;
      final unwrapped = ApiClient.unwrapData(response.data);
      if (unwrapped is Map<String, dynamic>) return unwrapped;
      return null;
    } on DioException {
      return null;
    }
  }

  Future<bool> forgotPassword(String email) async {
    final check = await EmailValidator.validateFullWithDns(email);
    return check.isValid;
  }

  Future<void> logout() async {}
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return AuthRepository(apiClient);
});
