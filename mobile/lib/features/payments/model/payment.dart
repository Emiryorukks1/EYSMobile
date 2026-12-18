// Dosyanın Amacı: Bir ödeme kaleminin (başlık, miktar, son ödeme tarihi ve ödendi bilgisi)
// verilerini tutan şablondur.

class Payment {
  final String id;
  final String title;
  final double amount;
  final DateTime dueDate;
  final bool isPaid;

  Payment({
    required this.id,
    required this.title,
    required this.amount,
    required this.dueDate,
    this.isPaid = false,
  });

  Payment copyWith({
    String? id,
    String? title,
    double? amount,
    DateTime? dueDate,
    bool? isPaid,
  }) {
    return Payment(
      id: id ?? this.id,
      title: title ?? this.title,
      amount: amount ?? this.amount,
      dueDate: dueDate ?? this.dueDate,
      isPaid: isPaid ?? this.isPaid,
    );
  }
}