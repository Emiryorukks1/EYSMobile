import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../repository/auth_repository.dart';

// Arayüz ile Servis arasındaki köprü. Asla hata vermeyen StateNotifier yapısı.
class AuthController extends StateNotifier<bool> {
  final Ref ref;

  AuthController(this.ref) : super(false); // Başlangıç loading durumu: false

  // Giriş İşlemi
  Future<LoginResult?> login(String email, String password) async {
    state = true; // Butonu yükleniyor (loading) durumuna geçir

    try {
      final repository = ref.read(authRepositoryProvider);
      return await repository.login(email, password);
    } finally {
      state = false; // Yükleme bitti, butonu normale döndür
    }
  }

  // Çıkış İşlemi
  Future<void> logout() async {
    final repository = ref.read(authRepositoryProvider);
    await repository.logout();
  }
}

// Tüm projede bu kontrolcüyü kullanabilmek için Provider tanımı
final authControllerProvider = StateNotifierProvider<AuthController, bool>((ref) {
  return AuthController(ref);
});