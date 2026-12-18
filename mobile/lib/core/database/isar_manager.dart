import 'package:isar/isar.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'entities/user_session.dart';
import 'entities/attendance_record.dart';

// Veritabanı çökerse (emülatörde) kullanılacak geçici hafıza (RAM)
final ramSessionProvider = StateProvider<UserSession?>((ref) => null);

class IsarManager {
  // Gerçek değişken gizli ve Nullable (Çökmeyi engeller)
  Isar? _db;

  // Diğer dosyalar bunu görecek. Ünlem (!) sayesinde hiçbir sayfa hata vermeyecek!
  Isar get db => _db!;
  bool get isReady => _db != null; // Veritabanı aktif mi?

  Future<void> init() async {
    try {
      if (Isar.instanceNames.isNotEmpty) {
        _db = Isar.getInstance();
        return;
      }
      final dir = await getApplicationDocumentsDirectory();
      _db = await Isar.open(
        [UserSessionSchema, AttendanceRecordSchema],
        directory: dir.path,
        inspector: false, // Emülatör donmalarını engeller
      );
    } catch (e) {
      debugPrint("Isar başlatılamadı, RAM kullanılacak -> $e");
      _db = null; // Hata verirse sessizce RAM moduna geçer
    }
  }
}

final isarProvider = Provider<IsarManager>((ref) {
  throw UnimplementedError('IsarManager başlatılamadı');
});