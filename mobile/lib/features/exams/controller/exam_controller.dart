// Dosyanın Amacı: Sınav listesini yöneten yapıdır. İleride backend bağlandığında
// sınav verileri bu dosya üzerinden çekilecektir.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../model/exam.dart';

class ExamController extends Notifier<List<Exam>> {
  @override
  List<Exam> build() {
    // Arayüzü test etmek için 3 farklı senaryo oluşturuyoruz:
    // 1. Başarılı sınav, 2. Başarısız sınav, 3. Henüz olmamış (yaklaşan) sınav
    return [
      Exam(
        id: '1',
        courseName: 'Matematik',
        topic: 'Trigonometri',
        date: DateTime.now().subtract(const Duration(days: 5)),
        score: 85, // 50 üstü geçti
      ),
      Exam(
        id: '2',
        courseName: 'Fizik',
        topic: 'Dinamik',
        date: DateTime.now().subtract(const Duration(days: 2)),
        score: 40, // 50 altı kaldı
      ),
      Exam(
        id: '3',
        courseName: 'Tarih',
        topic: 'İnkılap Tarihi',
        date: DateTime.now().add(const Duration(days: 4)),
        score: null, // Sınav henüz yapılmadı
      ),
    ];
  }
}

final examControllerProvider = NotifierProvider<ExamController, List<Exam>>(() {
  return ExamController();
});