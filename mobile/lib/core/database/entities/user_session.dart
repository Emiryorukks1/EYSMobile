import 'package:isar/isar.dart';

part 'user_session.g.dart';

@collection
class UserSession {
  // DİKKAT: Bu sadece cihazdaki yerel Isar kaydının ID'sidir.
  // Sunucuya (API) kullanıcı ID'si olarak ASLA gönderilmemelidir -> [userId] kullanın.
  Id id = Isar.autoIncrement; // Otomatik artan ID

  // Sunucudaki (SQL Server) gerçek kullanıcı ID'si. Login yanıtından gelir.
  int? userId;

  String? email;

  String? fullName;

  String? token; // API isteklerinde kullanılacak güvenlik anahtarı

  bool isLoggedIn = false;

  // YENİ EKLENEN ALAN: Kullanıcının rolü
  // Örn: 'student', 'teacher', 'admin'
  String role = 'student'; // Varsayılan olarak öğrenci kabul ediyoruz
}