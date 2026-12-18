// Dosyanın Amacı: Öğrencinin dershane veznesine (elden veya havale ile) yaptığı
// ödemelerin yönetici tarafından onaylandığında hangi ayın ödendiğini, kalan
// taksitlerini ve muhasebe tahsilat makbuzlarını takip ettiği bilgilendirme ekranı.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/isar_manager.dart';
import '../../../core/theme/app_theme.dart';
import '../../../ui/theme/app_colors.dart';
import '../repository/payment_repository.dart';

class PaymentsView extends ConsumerStatefulWidget {
  const PaymentsView({super.key});

  @override
  ConsumerState<PaymentsView> createState() => _PaymentsViewState();
}

class _PaymentsViewState extends ConsumerState<PaymentsView> {
  List<Map<String, dynamic>> _payments = [];
  bool _isLoading = true;
  int _selectedFilter = 0; // 0: Tüm Taksitler, 1: Vezne Onaylı (Ödenen), 2: Bekleyen Taksitler

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadPayments());
  }

  Future<void> _loadPayments() async {
    setState(() => _isLoading = true);
    final user = ref.read(ramSessionProvider);
    final repo = ref.read(paymentRepositoryProvider);
    final role = (user?.role ?? '').toLowerCase();
    final studentId = user?.userId;

    List<Map<String, dynamic>> list = [];
    if (role == 'student') {
      // Öğrenci kesinlikle sadece kendi studentId'sine ait taksitleri görebilir;
      // studentId atanmamışsa ASLA tüm kurum ödemelerine (getAllPayments) düşmez.
      if (studentId != null) {
        final raw = await repo.getUserPayments(studentId);
        list = raw.where((item) {
          final itemStudentId = int.tryParse(item['studentId']?.toString() ?? '');
          return itemStudentId == null || itemStudentId == studentId;
        }).toList();
      }
    } else if (role == 'admin') {
      list = await repo.getAllPayments();
    }

    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _payments = list;
    });
  }

  double _toDouble(dynamic val) {
    final cleaned = (val?.toString() ?? '0').replaceAll('.', '').replaceAll(',', '.');
    return double.tryParse(cleaned) ?? double.tryParse(val?.toString() ?? '0') ?? 0;
  }

  void _showInstallmentDetailSheet(BuildContext context, Map<String, dynamic> p) {
    final isPaid = p['isPaid'] == true;
    final title = p['title']?.toString() ?? p['paymentType']?.toString() ?? 'Dönem Taksiti';
    final amountText = '₺${p['amount'] ?? '0,00'}';
    final dueDateStr = p['dueDate']?.toString().split('T').first ?? '15. Gün';
    final paidDateStr = p['paidDate']?.toString().split('T').first ?? 'Yönetici Onaylı';

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.card(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (sheetCtx) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: AppColors.border(sheetCtx), borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: (isPaid ? AppColors.statusSuccess : AppColors.statusWarning).withAlpha(24),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    isPaid ? Icons.verified_rounded : Icons.schedule_rounded,
                    color: isPaid ? AppColors.statusSuccess : AppColors.statusWarning,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.text(sheetCtx))),
                      const SizedBox(height: 2),
                      Text(
                        isPaid ? 'Kurum Muhasebesi Tarafından Onaylandı' : 'Vezne Ödemesi Bekleniyor',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: isPaid ? AppColors.statusSuccess : AppColors.statusWarning,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.subtle(sheetCtx),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border(sheetCtx)),
              ),
              child: Column(
                children: [
                  _buildReceiptRow(sheetCtx, 'Taksit Tutarı', amountText),
                  Divider(height: 20, color: AppColors.border(sheetCtx)),
                  _buildReceiptRow(sheetCtx, 'Ödeme Yöntemi', 'Kurum Veznesi (Elden / Havale)'),
                  Divider(height: 20, color: AppColors.border(sheetCtx)),
                  _buildReceiptRow(
                    sheetCtx,
                    isPaid ? 'Muhasebe Onay Tarihi' : 'Son Ödeme Tarihi',
                    isPaid ? paidDateStr : dueDateStr,
                  ),
                  Divider(height: 20, color: AppColors.border(sheetCtx)),
                  _buildReceiptRow(
                    sheetCtx,
                    'Durum Bildirimi',
                    isPaid ? '✓ Ödendi Olarak İşlendi' : '⏳ Vezne Onayı Bekleniyor',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.interactiveBlue.withAlpha(18),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline_rounded, size: 18, color: AppColors.interactiveBlue),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      isPaid
                          ? 'Bu taksit ödemeniz dershane yönetimi tarafından sisteme işlenmiştir. Dijital bilgi fişiniz arşivlenmiştir.'
                          : 'Ödemenizi dershane muhasebesine elden teslim ettiğinizde yönetici sistemden onaylayacak ve tarafınıza bildirim düşecektir.',
                      style: TextStyle(fontSize: 12, color: AppColors.text(sheetCtx), height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(sheetCtx),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.interactiveBlue,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: const Text('Tamam', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReceiptRow(BuildContext context, String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(fontSize: 12, color: AppColors.subtext(context))),
        Text(value, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.text(context))),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final paidList = _payments.where((p) => p['isPaid'] == true).toList();
    final pendingList = _payments.where((p) => p['isPaid'] != true).toList();

    final totalCollected = paidList.fold<double>(0, (sum, p) => sum + _toDouble(p['amount']));
    final totalPending = pendingList.fold<double>(0, (sum, p) => sum + _toDouble(p['amount']));
    final grandTotal = totalCollected + totalPending;
    final ratePercent = grandTotal > 0 ? (totalCollected / grandTotal * 100) : 0.0;

    final filteredPayments = _selectedFilter == 1
        ? paidList
        : _selectedFilter == 2
            ? pendingList
            : _payments;

    final latestPaid = paidList.isNotEmpty ? paidList.last : null;
    final today = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    final overdueList = pendingList.where((p) {
      final dt = DateTime.tryParse(p['dueDate']?.toString() ?? '');
      if (dt == null) return false;
      return DateTime(dt.year, dt.month, dt.day).isBefore(today);
    }).toList();
    final totalOverdue = overdueList.fold<double>(0, (sum, p) => sum + _toDouble(p['amount']));

    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('KURUM VEZNE & MUHASEBE BİLGİLENDİRME', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.interactiveBlue)),
            Text('Harç & Taksit Takibi', style: TextStyle(color: AppColors.text(context), fontWeight: FontWeight.bold, fontSize: 17)),
          ],
        ),
        backgroundColor: AppColors.card(context),
        elevation: 0,
        iconTheme: IconThemeData(color: AppColors.text(context)),
        actions: [
          IconButton(
            tooltip: isDark ? 'Açık Temaya Geç' : 'Koyu Temaya Geç',
            icon: Icon(
              isDark ? Icons.light_mode_rounded : Icons.dark_mode_outlined,
              color: isDark ? Colors.amber : AppColors.subtext(context),
              size: 21,
            ),
            onPressed: () {
              ref.read(themeModeProvider.notifier).state =
                  isDark ? ThemeMode.light : ThemeMode.dark;
            },
          ),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadPayments),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_isLoading)
              const LinearProgressIndicator(color: AppColors.primary, minHeight: 2),

            // 0. CANLI ÖDEME DURUMU UYARI BANDI (Gecikmiş Taksit veya Son Onaylanan Ödeme)
            if (!_isLoading && overdueList.isNotEmpty)
              Container(
                margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.statusError.withAlpha(isDark ? 35 : 20),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.statusError.withAlpha(110)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(color: AppColors.statusError.withAlpha(32), shape: BoxShape.circle),
                      child: const Icon(Icons.warning_amber_rounded, color: AppColors.statusError, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Gecikmiş Ödeme Uyarısı (${overdueList.length} Taksit)',
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.statusError),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Vadesi geçmiş toplam ₺${totalOverdue.toStringAsFixed(0)} ödemeniz bulunuyor. Vezneye ödeme yaptığınızda durum güncellenir.',
                            style: TextStyle(fontSize: 12, color: AppColors.text(context), height: 1.35),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              )
            else if (!_isLoading && latestPaid != null)
              Container(
                margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.statusSuccess.withAlpha(isDark ? 35 : 20),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.statusSuccess.withAlpha(100)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(color: AppColors.statusSuccess.withAlpha(32), shape: BoxShape.circle),
                      child: const Icon(Icons.verified_rounded, color: AppColors.statusSuccess, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Son Ödemeniz Yönetici Tarafından Onaylandı',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.statusSuccess),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${latestPaid['title'] ?? 'Taksit'} (₺${latestPaid['amount'] ?? '0'}) • ${latestPaid['subtitle'] ?? 'Ödendi'}',
                            style: TextStyle(fontSize: 12, color: AppColors.text(context), height: 1.35),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

            // 1. KURUM VEZNE İŞLEYİŞ BİLGİLENDİRME BANDI
            Container(
              margin: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.interactiveBlue.withAlpha(isDark ? 30 : 18),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.interactiveBlue.withAlpha(70)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(color: AppColors.interactiveBlue.withAlpha(30), shape: BoxShape.circle),
                    child: const Icon(Icons.account_balance_rounded, color: AppColors.interactiveBlue, size: 18),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Elden / Vezne Ödeme Bildirim Sistemi',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.text(context)),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Ödemeler kurum veznesine elden yapılır. Yönetici ödemenizi sisteme işlediğinde burada "Ödendi" bildirimi olarak görünür.',
                          style: TextStyle(fontSize: 11, color: AppColors.subtext(context), height: 1.3),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // 2. ANA TAKSİT ÖZET KARTI (Hero)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: AppColors.primaryGradient,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [BoxShadow(color: AppColors.primary.withAlpha(50), blurRadius: 15, offset: const Offset(0, 8))],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.verified_outlined, color: Colors.greenAccent, size: 16),
                          const SizedBox(width: 8),
                          Text('Vezne Onaylı Ödenen Toplam', style: TextStyle(color: Colors.white.withAlpha(210), fontSize: 12)),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(color: Colors.white.withAlpha(25), borderRadius: BorderRadius.circular(12)),
                        child: Text(
                          '${paidList.length} / ${_payments.length} Taksit Ödendi',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text('₺${totalCollected.toStringAsFixed(2)}', style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: (ratePercent / 100.0).clamp(0.0, 1.0),
                      minHeight: 7,
                      backgroundColor: Colors.white24,
                      color: Colors.greenAccent,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const CircleAvatar(radius: 4, backgroundColor: Colors.amber),
                          const SizedBox(width: 8),
                          Text('Kalan Dönem Borcu: ', style: TextStyle(color: Colors.white.withAlpha(200), fontSize: 12)),
                          Text('₺${totalPending.toStringAsFixed(2)}', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
                        ],
                      ),
                      Text('%${ratePercent.toStringAsFixed(0)} Tamamlandı', style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ],
              ),
            ),

            // 3. SON YÖNETİCİ ONAY BİLDİRİMİ KARTI (Hangi ayın ödendiğini haber veren kart)
            if (latestPaid != null) ...[
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.statusSuccess.withAlpha(isDark ? 28 : 18),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.statusSuccess.withAlpha(90)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.notifications_active_rounded, color: AppColors.statusSuccess, size: 22),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Son Muhasebe Bildirimi: ${latestPaid['title'] ?? 'Taksit'} Ödendi',
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.text(context)),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '₺${latestPaid['amount'] ?? '0,00'} tutarındaki ödemeniz yönetici tarafından onaylanmıştır.',
                              style: TextStyle(fontSize: 11, color: AppColors.subtext(context)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],

            const SizedBox(height: 18),

            // 4. FİLTRE HAPLARI (Tümü / Ödenen / Bekleyen)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  _buildFilterPill(context, 0, 'Tüm Taksitler (${_payments.length})'),
                  const SizedBox(width: 8),
                  _buildFilterPill(context, 1, 'Ödenen Aylar (${paidList.length})'),
                  const SizedBox(width: 8),
                  _buildFilterPill(context, 2, 'Kalan Taksitler (${pendingList.length})'),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 5. AY AY TAKSİT LİSTESİ (Salt Okunur Bilgilendirme & Makbuz Görüntüleme)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Aylık Taksit Çizelgesi', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                  Text('Bilgi fişi için dokunun', style: TextStyle(fontSize: 11, color: AppColors.subtext(context))),
                ],
              ),
            ),
            const SizedBox(height: 10),

            if (filteredPayments.isEmpty && !_isLoading)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: AppColors.card(context),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.border(context)),
                  ),
                  child: Text(
                    'Bu kategoride taksit kaydı bulunmuyor.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.subtext(context)),
                  ),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: Column(
                  children: filteredPayments.map((p) {
                    final isPaid = p['isPaid'] == true;
                    final title = p['title']?.toString() ?? p['studentName']?.toString() ?? 'Aylık Taksit';
                    final subtitle = p['subtitle']?.toString() ??
                        (isPaid ? 'Vezne Onaylı • Ödendi' : 'Dershane Veznesine Ödenecek');
                    final statusColor = isPaid ? AppColors.statusSuccess : AppColors.statusWarning;

                    return GestureDetector(
                      onTap: () => _showInstallmentDetailSheet(context, p),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.card(context),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: statusColor.withAlpha(isDark ? 70 : 50)),
                        ),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(11),
                                  decoration: BoxDecoration(
                                    color: statusColor.withAlpha(24),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    isPaid ? Icons.check_circle_rounded : Icons.event_repeat_rounded,
                                    color: statusColor,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        title,
                                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.text(context)),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        subtitle,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: isPaid ? AppColors.subtext(context) : AppColors.statusWarning,
                                          fontWeight: isPaid ? FontWeight.normal : FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      '₺${p['amount'] ?? '0,00'}',
                                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.text(context)),
                                    ),
                                    const SizedBox(height: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: statusColor.withAlpha(22),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        isPaid ? '✓ Ödendi' : 'Vezne Bekliyor',
                                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: statusColor),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Divider(height: 1, color: AppColors.border(context)),
                            const SizedBox(height: 10),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  isPaid
                                      ? 'Yönetici tarafından sisteme ödendi olarak işlendi'
                                      : 'Elden ödemeniz sonrası yönetici onayıyla güncellenir',
                                  style: TextStyle(fontSize: 11, color: AppColors.subtext(context)),
                                ),
                                Row(
                                  children: [
                                    Icon(
                                      isPaid ? Icons.receipt_long_rounded : Icons.info_outline_rounded,
                                      size: 14,
                                      color: AppColors.interactiveBlue,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      isPaid ? 'Bilgi Fişi' : 'Detay',
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.interactiveBlue),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterPill(BuildContext context, int index, String label) {
    final isSelected = _selectedFilter == index;
    return GestureDetector(
      onTap: () => setState(() => _selectedFilter = index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.interactiveBlue : AppColors.card(context),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: isSelected ? AppColors.interactiveBlue : AppColors.border(context)),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: isSelected ? Colors.white : AppColors.subtext(context),
          ),
        ),
      ),
    );
  }
}
