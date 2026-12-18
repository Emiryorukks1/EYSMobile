// Dosyanın Amacı: Ödeme listesini tutar ve arayüzden gelen "Ödeme Yap"
// tetiklemelerini işleyerek listeyi günceller.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../model/payment.dart';

class PaymentController extends Notifier<List<Payment>> {
  @override
  List<Payment> build() {
    // Arayüzü test etmek için örnek taksit senaryoları
    return [
      Payment(
        id: '1',
        title: 'Eylül Ayı Taksidi',
        amount: 2500.0,
        dueDate: DateTime.now().subtract(const Duration(days: 15)),
        isPaid: true, // Ödenmiş
      ),
      Payment(
        id: '2',
        title: 'Ekim Ayı Taksidi',
        amount: 2500.0,
        dueDate: DateTime.now().add(const Duration(days: 5)),
        isPaid: false, // Yaklaşan ödeme
      ),
      Payment(
        id: '3',
        title: 'Kitap ve Materyal Ücreti',
        amount: 1200.0,
        dueDate: DateTime.now().subtract(const Duration(days: 2)),
        isPaid: false, // Gecikmiş ödeme
      ),
    ];
  }

  // Ödemeyi yapıldı olarak işaretleyen fonksiyon (İleride burada sanal pos entegrasyonu olacak)
  void makePayment(String id) {
    state = state.map((payment) {
      if (payment.id == id) {
        return payment.copyWith(isPaid: true);
      }
      return payment;
    }).toList();
  }
}

final paymentControllerProvider = NotifierProvider<PaymentController, List<Payment>>(() {
  return PaymentController();
});