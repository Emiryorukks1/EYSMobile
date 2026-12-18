// Dosyanın Amacı: Ödev listesinin mevcut durumunu tutar. Ekranda bir ödev
// yapıldı/yapılmadı olarak işaretlendiğinde listeyi anında günceller.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../model/assignment.dart';

class AssignmentController extends Notifier<List<Assignment>> {
  @override
  List<Assignment> build() {
    // Tasarımı test edebilmek için sahte (mock) ödev listesi ekliyoruz
    return [
      Assignment(
        id: '1',
        title: 'Türev ve İntegral Çalışma Soruları',
        courseName: 'Matematik',
        dueDate: DateTime.now().add(const Duration(days: 2)), // 2 gün sonra
      ),
      Assignment(
        id: '2',
        title: 'Hücre Bölünmesi Sunumu',
        courseName: 'Biyoloji',
        dueDate: DateTime.now().add(const Duration(days: 5)), // 5 gün sonra
        isCompleted: true, // Bu ödev daha önceden yapılmış olsun
      ),
      Assignment(
        id: '3',
        title: 'Divan Edebiyatı Şiir Çözümlemesi',
        courseName: 'Edebiyat',
        dueDate: DateTime.now().subtract(const Duration(days: 1)), // Tarihi geçmiş (Dün)
      ),
    ];
  }

  // Ödevin tamamlanma durumunu tersine çeviren (işaretleme) fonksiyon
  void toggleAssignmentStatus(String id) {
    state = state.map((assignment) {
      if (assignment.id == id) {
        return assignment.copyWith(isCompleted: !assignment.isCompleted);
      }
      return assignment;
    }).toList();
  }
}

// UI tarafından bu listeyi dinlemek için Provider
final assignmentControllerProvider = NotifierProvider<AssignmentController, List<Assignment>>(() {
  return AssignmentController();
});