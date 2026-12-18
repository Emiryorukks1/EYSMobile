// Dosyanın Amacı: Bir ödevin (başlık, ders adı, son teslim tarihi ve tamamlanma durumu)
// veri yapısını temsil eden şablondur.

class Assignment {
  final String id;
  final String title;
  final String courseName;
  final DateTime dueDate;
  final bool isCompleted;

  Assignment({
    required this.id,
    required this.title,
    required this.courseName,
    required this.dueDate,
    this.isCompleted = false, // Yeni eklenen ödevler varsayılan olarak yapılmadı kabul edilir
  });

  // Ödevin durumunu değiştirdiğimizde yeni bir kopyasını oluşturmak için gerekli (Riverpod için)
  Assignment copyWith({
    String? id,
    String? title,
    String? courseName,
    DateTime? dueDate,
    bool? isCompleted,
  }) {
    return Assignment(
      id: id ?? this.id,
      title: title ?? this.title,
      courseName: courseName ?? this.courseName,
      dueDate: dueDate ?? this.dueDate,
      isCompleted: isCompleted ?? this.isCompleted,
    );
  }
}