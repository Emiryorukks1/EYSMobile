// Dosyanın Amacı: Bir sınavın (ders adı, konu, tarih ve alınan not) verilerini tutan şablondur.

class Exam {
  final String id;
  final String courseName;
  final String topic;
  final DateTime date;
  final int? score; // Sınav henüz olmadıysa veya okunmadıysa notu "null" olabilir

  Exam({
    required this.id,
    required this.courseName,
    required this.topic,
    required this.date,
    this.score,
  });
}