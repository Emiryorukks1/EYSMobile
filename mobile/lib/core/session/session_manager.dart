// Dosyanın Amacı: Oturumun (token, kullanıcı ID'si, rol) tek bir merkezden yönetilmesi.
// Login, Splash, Logout ve 401 (yetkisiz) durumları bu sınıfı kullanır; böylece
// Isar (kalıcı) ve RAM (anlık) oturum her zaman senkron kalır.

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:isar/isar.dart';

import '../database/entities/user_session.dart';
import '../database/isar_manager.dart';

class SessionManager {
  SessionManager(this._ref);

  final Ref _ref;

  IsarManager get _isar => _ref.read(isarProvider);

  /// Uygulamanın her yerinde kullanılan aktif oturum (RAM).
  UserSession? get current => _ref.read(ramSessionProvider);

  /// Yeni oturumu hem RAM'e hem de (varsa) Isar'a yazar.
  Future<void> save(UserSession session) async {
    session.isLoggedIn = true;
    if (_isar.isReady) {
      try {
        await _isar.db.writeTxn(() async {
          await _isar.db.userSessions.clear();
          await _isar.db.userSessions.put(session);
        });
      } catch (e) {
        debugPrint('Oturum Isar\'a yazılamadı, sadece RAM kullanılacak -> $e');
      }
    }
    _ref.read(ramSessionProvider.notifier).state = session;
  }

  /// Uygulama açılışında kayıtlı oturumu Isar'dan okuyup RAM'e yükler.
  Future<UserSession?> restore() async {
    UserSession? session = current;
    if (session == null && _isar.isReady) {
      try {
        session = await _isar.db.userSessions.where().findFirst();
      } catch (e) {
        debugPrint('Kayıtlı oturum okunamadı -> $e');
      }
    }
    if (session != null) {
      _ref.read(ramSessionProvider.notifier).state = session;
    }
    return session;
  }

  /// Oturumu her yerden siler (Logout veya 401 durumunda).
  Future<void> clear() async {
    if (_isar.isReady) {
      try {
        await _isar.db.writeTxn(() async => _isar.db.userSessions.clear());
      } catch (e) {
        debugPrint('Oturum Isar\'dan silinemedi -> $e');
      }
    }
    _ref.read(ramSessionProvider.notifier).state = null;
  }
}

final sessionManagerProvider = Provider<SessionManager>((ref) => SessionManager(ref));
