// Dosyanın Amacı: Alınan yoklama verilerini (hangi gün, hangi sınıf, kimler geldi/gelmedi)
// internet yokken cihazda saklayabilmek için veritabanı şablonudur.

import 'package:isar/isar.dart';

part 'attendance_record.g.dart';

@collection
class AttendanceRecord {
  Id id = Isar.autoIncrement;

  // Hangi sınıfın veya dersin yoklaması (Örn: "12-A")
  String? className;

  // Yoklamanın alındığı tarih ve saat
  DateTime? date;

  // Öğrencilerin durumlarını "OgrenciID:Durum" formatında bir liste olarak tutacağız
  // Örn: ["1:present", "2:absent", "3:excused"]
  List<String> studentStatuses = [];
}