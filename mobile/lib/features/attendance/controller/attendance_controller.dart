// Dosyanın Amacı: Yoklama listesinin mevcut durumunu tutar ve kullanıcı arayüzünden (View) gelen
// 'durum değiştirme' ile 'kaydetme' isteklerini işleyerek listeyi günceller veya veritabanına iletir.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../model/student_attendance.dart';
import '../repository/attendance_repository.dart';

class AttendanceController extends Notifier<List<StudentAttendance>> {
  @override
  List<StudentAttendance> build() {
    return [];
  }

  // Ekranda butona basıldıkça öğrenci durumunu günceller
  void updateStudentStatus(String id, AttendanceStatus newStatus) {
    state = state.map((student) {
      if (student.id == id) {
        return student.copyWith(status: newStatus);
      }
      return student;
    }).toList();
  }

  // Mevcut yoklama listesini veritabanına kaydeder.
  // Gönderim başarısız olursa false döner (artık hatalar gizlenmiyor).
  Future<bool> saveToDatabase(int classroomId) async {
    final repository = ref.read(attendanceRepositoryProvider);
    return await repository.submitAttendance(classroomId: classroomId, students: state);
  }
}

final attendanceControllerProvider = NotifierProvider<AttendanceController, List<StudentAttendance>>(() {
  return AttendanceController();
});