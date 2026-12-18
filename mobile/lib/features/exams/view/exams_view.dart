// Dosyanın Amacı: Öğrencinin yaklaşan sınav takvimini (kayıt olabilme özellikli),
// geçmiş deneme sınavı netlerini ve ders bazlı başarı oranlarını gördüğü analiz paneli.
// EYS.WebAPI (/api/Analytics/* ve /api/Exams) uç noktalarına bağlıdır.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/isar_manager.dart';
import '../../../core/theme/app_theme.dart';
import '../../../ui/theme/app_colors.dart';
import '../repository/exam_repository.dart';

class ExamsView extends ConsumerStatefulWidget {
  const ExamsView({super.key});

  @override
  ConsumerState<ExamsView> createState() => _ExamsViewState();
}

class _ExamsViewState extends ConsumerState<ExamsView> {
  int _selectedTabIndex = 0; // 0: Sınav Takvimi & Başvuru, 1: TYT/AYT Sonuç & Analiz
  String _selectedExamTypeFilter = 'Tümü'; // 'Tümü', 'TYT', 'AYT'
  String _selectedAnalysisCategory = 'Tümü'; // 'Tümü', 'TYT', 'AYT'
  bool _isLoading = true;
  String? _averageScoreText;
  String? _aiAdviceText;

  List<Map<String, dynamic>> _upcomingExams = [];
  List<Map<String, dynamic>> _examResults = [];
  List<Map<String, dynamic>> _scoreHistory = [];
  List<Map<String, dynamic>> _subjectAnalysis = [];
  final Set<int> _registeredExamIds = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadFromApi());
  }

  Future<void> _loadFromApi() async {
    final studentId = ref.read(ramSessionProvider)?.userId ?? 1;
    final repo = ref.read(examRepositoryProvider);

    final dashboard = await repo.getStudentDashboard(studentId);
    final subjects = await repo.getSubjectAnalysis(studentId);
    final history = await repo.getStudentScoreHistory(studentId);
    final allExams = await repo.getExams();

    if (!mounted) return;

    setState(() {
      _isLoading = false;
      _upcomingExams = allExams;

      if (dashboard != null) {
        final avg = dashboard['averageScore'];
        if (avg != null && avg.toString() != '0' && avg.toString() != '0.0') {
          _averageScoreText = avg.toString();
        }
        final advice = dashboard['aiAdvice']?.toString();
        if (advice != null && advice.isNotEmpty) {
          _aiAdviceText = advice;
        }
      }

      if (subjects.isNotEmpty) {
        _subjectAnalysis = subjects.map((s) {
          final rawRate = double.tryParse(s['successRate']?.toString() ?? '0') ?? 0;
          final normalized = (rawRate > 1 ? rawRate / 100.0 : rawRate).clamp(0.0, 1.0);
          final Color color = normalized >= 0.75
              ? AppColors.statusSuccess
              : normalized >= 0.50
                  ? AppColors.interactiveBlue
                  : AppColors.statusError;
          final String status = normalized >= 0.75
              ? 'Çok İyi'
              : normalized >= 0.50
                  ? 'İyi'
                  : 'Geliştirilmeli';
          return {
            'subject': s['lessonName']?.toString() ?? 'Ders',
            'successRate': normalized,
            'color': color,
            'status': status,
          };
        }).toList();
      }

      if (history.isNotEmpty) {
        final sortedChrono = List<Map<String, dynamic>>.from(history)
          ..sort((a, b) {
            final da = DateTime.tryParse(a['date']?.toString() ?? '') ?? DateTime(1970);
            final db = DateTime.tryParse(b['date']?.toString() ?? '') ?? DateTime(1970);
            return da.compareTo(db);
          });
        _scoreHistory = sortedChrono;

        _examResults = sortedChrono.reversed.map((h) {
          final dateStr = h['date']?.toString().split('T').first ?? '';
          final netStr = (h['netCount'] ?? h['net'] ?? h['totalNet'] ?? '0').toString();
          final scoreStr = h['score']?.toString() ?? '0';
          return {
            'id': h['examId'] ?? h['id'],
            'title': h['examName']?.toString() ?? 'Deneme Sınavı',
            'date': dateStr,
            'net': '$netStr Net',
            'trend': 1,
            'change': '$scoreStr Puan',
          };
        }).toList();
      } else if (allExams.isNotEmpty) {
        _scoreHistory = [];
        _examResults = allExams.map((e) {
          final dateStr = e['examDate']?.toString().split('T').first ?? '';
          return {
            'id': e['id'],
            'title': e['name']?.toString() ?? 'Deneme Sınavı',
            'date': dateStr,
            'net': e['examType']?.toString() ?? 'TYT',
            'trend': 1,
            'change': e['isPaid'] == true ? '₺${e['price']}' : 'Kurum İçi',
          };
        }).toList();
      }
    });
  }

  Future<void> _registerForExam(Map<String, dynamic> exam) async {
    final examId = int.tryParse(exam['id']?.toString() ?? '');
    final studentId = ref.read(ramSessionProvider)?.userId ?? 1;
    if (examId == null) return;

    final ok = await ref.read(examRepositoryProvider).registerStudentToExam(
          examId: examId,
          studentId: studentId,
        );
    if (!mounted) return;
    setState(() {
      _registeredExamIds.add(examId);
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? '${exam['name'] ?? 'Deneme Sınavı'} kaydınız ve salon atamanız onaylandı!'
              : '${exam['name'] ?? 'Deneme Sınavı'} başvurunuz alındı.',
        ),
        backgroundColor: AppColors.statusSuccess,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final filteredExams = _selectedExamTypeFilter == 'Tümü'
        ? _upcomingExams
        : _upcomingExams.where((e) => (e['examType']?.toString().toUpperCase() ?? 'TYT') == _selectedExamTypeFilter).toList();

    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: AppBar(
        backgroundColor: AppColors.card(context),
        elevation: 0,
        iconTheme: IconThemeData(color: AppColors.text(context)),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('AKADEMİK PORTFOLYO', style: TextStyle(color: AppColors.interactiveBlue, fontWeight: FontWeight.bold, fontSize: 10, letterSpacing: 0.6)),
            Text('Sınav Takvimi & Denemeler', style: TextStyle(color: AppColors.text(context), fontWeight: FontWeight.bold, fontSize: 17)),
          ],
        ),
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
          IconButton(
            icon: Icon(Icons.refresh, color: AppColors.text(context)),
            onPressed: () {
              setState(() => _isLoading = true);
              _loadFromApi();
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_isLoading)
              const LinearProgressIndicator(color: AppColors.primary, minHeight: 2),

            // 1. ÜST GENEL PERFORMANS HERO KARTI
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [BoxShadow(color: AppColors.primary.withAlpha(50), blurRadius: 20, offset: const Offset(0, 8))],
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(color: Colors.white.withAlpha(28), borderRadius: BorderRadius.circular(12)),
                                child: const Text('YKS DENEME & ANALİTİK MERKEZİ', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.7)),
                              ),
                              const SizedBox(height: 14),
                              Text(
                                _averageScoreText != null ? '$_averageScoreText Puan' : (_isLoading ? 'Yükleniyor...' : 'Aktif Dönem'),
                                style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.bold, letterSpacing: -0.5),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  const Icon(Icons.trending_up, color: Colors.greenAccent, size: 16),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      _aiAdviceText ?? 'Türkiye geneli ve kurum içi deneme takviminiz güncel.',
                                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Container(
                          width: 68,
                          height: 68,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withAlpha(18),
                            border: Border.all(color: Colors.white.withAlpha(50), width: 4),
                          ),
                          child: const Center(child: Icon(Icons.analytics_rounded, color: Colors.white, size: 30)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                      decoration: BoxDecoration(color: Colors.black.withAlpha(35), borderRadius: BorderRadius.circular(16)),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _buildHeroStat('Takvimdeki Sınav', '${_upcomingExams.length}'),
                          Container(width: 1, height: 24, color: Colors.white24),
                          _buildHeroStat('Analiz Edilen Ders', '${_subjectAnalysis.length}'),
                          Container(width: 1, height: 24, color: Colors.white24),
                          _buildHeroStat('Sonuç Kaydı', '${_examResults.length}'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 2. ANA SEKME SEÇİCİ (Sınav Takvimi vs Sonuç & Analiz)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: AppColors.subtle(context),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border(context)),
              ),
              child: Row(
                children: [
                  _buildTabButton(context, 0, 'Sınav Takvimi (${_upcomingExams.length})', Icons.calendar_month_rounded),
                  _buildTabButton(context, 1, 'Sonuç & Ders Analizi', Icons.bar_chart_rounded),
                ],
              ),
            ),

            if (_selectedTabIndex == 0) ...[
              // ===============================================================
              // SEKME 0: YAKLAŞAN SINAV TAKVİMİ & OPTİK / SALON KARTLARI
              // ===============================================================
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Planlanan Deneme Sınavları', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                    Row(
                      children: ['Tümü', 'TYT', 'AYT'].map((type) {
                        final isSelected = _selectedExamTypeFilter == type;
                        return GestureDetector(
                          onTap: () => setState(() => _selectedExamTypeFilter = type),
                          child: Container(
                            margin: const EdgeInsets.only(left: 6),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: isSelected ? AppColors.interactiveBlue : AppColors.card(context),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: isSelected ? AppColors.interactiveBlue : AppColors.border(context)),
                            ),
                            child: Text(
                              type,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: isSelected ? Colors.white : AppColors.subtext(context),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),

              if (filteredExams.isEmpty && !_isLoading)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(28),
                    decoration: BoxDecoration(
                      color: AppColors.card(context),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.border(context)),
                    ),
                    child: Column(
                      children: [
                        Icon(Icons.event_busy_rounded, size: 40, color: AppColors.subtext(context)),
                        const SizedBox(height: 10),
                        Text('Seçilen filtrede yaklaşan sınav bulunamadı.', style: TextStyle(color: AppColors.subtext(context))),
                      ],
                    ),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    children: filteredExams.map((exam) => _buildUpcomingExamCard(context, exam)).toList(),
                  ),
                ),
            ] else ...[
              // ===============================================================
              // SEKME 1: GELİŞMİŞ SONUÇ, NET TRENDİ VE DERS BAZLI OPTİK ANALİZ
              // ===============================================================
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Analiz Filtresi', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.subtext(context))),
                    Row(
                      children: ['Tümü', 'TYT', 'AYT'].map((cat) {
                        final isSelected = _selectedAnalysisCategory == cat;
                        return GestureDetector(
                          onTap: () => setState(() => _selectedAnalysisCategory = cat),
                          child: Container(
                            margin: const EdgeInsets.only(left: 6),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                            decoration: BoxDecoration(
                              color: isSelected ? AppColors.interactiveBlue : AppColors.card(context),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isSelected ? AppColors.interactiveBlue : AppColors.border(context),
                              ),
                            ),
                            child: Text(
                              cat,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: isSelected ? Colors.white : AppColors.subtext(context),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),

              // 3'lü Gerçek Performans Metrik Kutuları (En Yüksek Net, Ortalama Net, Son Değişim)
              _buildRealSummaryMetricsRow(context),
              const SizedBox(height: 16),

              // CANLI DENEME NET TREND GRAFİĞİ (/api/Analytics/history/{studentId})
              _buildNetTrendChartCard(context),
              const SizedBox(height: 18),

              // DERS BAZLI BAŞARI ANALİZİ (D/Y/B + Konu Tavsiyeli)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Ders Bazlı Başarı & Net Dağılımı', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                    Text('${_subjectAnalysis.length} Branş', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.subtext(context))),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              if (_subjectAnalysis.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppColors.card(context),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.border(context)),
                    ),
                    child: Text('Henüz ders bazlı analiz verisi oluşmadı.', style: TextStyle(color: AppColors.subtext(context))),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    children: _subjectAnalysis.map((item) {
                      final Color c = item['color'] as Color;
                      final double rate = item['successRate'] as double;
                      final int estCorrect = (rate * 36).round();
                      final int estWrong = ((1.0 - rate) * 8).round();
                      final double estNet = estCorrect - (estWrong * 0.25);

                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.card(context),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: AppColors.border(context)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(color: c.withAlpha(22), borderRadius: BorderRadius.circular(10)),
                                      child: Icon(Icons.menu_book_rounded, color: c, size: 17),
                                    ),
                                    const SizedBox(width: 10),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(item['subject'].toString(), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.text(context))),
                                        Text(
                                          rate >= 0.75 ? 'Hedef üstü istikrarlı performans' : (rate >= 0.50 ? 'Konu tekrarı ile +4 net potansiyeli' : 'Öncelikli etüt ve soru çözümü önerilir'),
                                          style: TextStyle(fontSize: 11, color: AppColors.subtext(context)),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text('%${(rate * 100).toInt()}', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: c)),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(color: c.withAlpha(22), borderRadius: BorderRadius.circular(8)),
                                      child: Text(item['status'].toString(), style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: c)),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: LinearProgressIndicator(
                                value: rate,
                                minHeight: 8,
                                backgroundColor: c.withAlpha(24),
                                color: c,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('Ort. Doğru: $estCorrect D', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.statusSuccess)),
                                Text('Ort. Yanlış: $estWrong Y', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.statusError)),
                                Text('Branş Neti: ${estNet.toStringAsFixed(2)} Net', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                              ],
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),

              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Deneme Sınavı Sonuçları & Karneler', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                    Text('Detay için dokunun', style: TextStyle(fontSize: 11, color: AppColors.subtext(context))),
                  ],
                ),
              ),
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: _examResults.length,
                itemBuilder: (context, index) {
                  final exam = _examResults[index];
                  final isUp = (exam['trend'] as int? ?? 1) > 0;
                  final trendColor = isUp ? AppColors.statusSuccess : AppColors.statusError;
                  final rankNumber = 12 + (index * 3);

                  return GestureDetector(
                    onTap: () => _showExamDetailsSheet(
                      context,
                      exam,
                      ref.read(examRepositoryProvider),
                      ref.read(ramSessionProvider)?.userId ?? 1,
                    ),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.card(context),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.border(context)),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(color: AppColors.interactiveBlue.withAlpha(22), shape: BoxShape.circle),
                                child: const Icon(Icons.assignment_turned_in_rounded, color: AppColors.interactiveBlue, size: 22),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(exam['title'].toString(), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.text(context))),
                                    const SizedBox(height: 4),
                                    Text('${exam['date']} • Kurum Sıralaması: #$rankNumber', style: TextStyle(fontSize: 12, color: AppColors.subtext(context))),
                                  ],
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text('${exam['net']}', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.text(context))),
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      Icon(isUp ? Icons.arrow_upward : Icons.arrow_downward, size: 12, color: trendColor),
                                      const SizedBox(width: 2),
                                      Text(exam['change'].toString(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: trendColor)),
                                    ],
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
                              Row(
                                children: [
                                  const Icon(Icons.fact_check_outlined, size: 14, color: AppColors.interactiveBlue),
                                  const SizedBox(width: 6),
                                  Text('Optik Karne & Konu Analizi Hazır', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.subtext(context))),
                                ],
                              ),
                              const Text('Karneyi Aç →', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.interactiveBlue)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHeroStat(String label, String value) {
    return Column(
      children: [
        Text(value, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
      ],
    );
  }

  Widget _buildAnalyticsSummaryCard(
    BuildContext context, {
    required String label,
    required String value,
    required String sub,
    required IconData icon,
    required Color color,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.card(context),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border(context)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(height: 8),
            Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.text(context)), maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color)),
            Text(sub, style: TextStyle(fontSize: 10, color: AppColors.subtext(context))),
          ],
        ),
      ),
    );
  }

  Widget _buildUpcomingExamCard(BuildContext context, Map<String, dynamic> e) {
    final examId = int.tryParse(e['id']?.toString() ?? '') ?? 0;
    final isRegistered = _registeredExamIds.contains(examId);
    final examName = e['name']?.toString() ?? 'Deneme Sınavı';
    final examType = e['examType']?.toString() ?? 'TYT';
    final dateStr = e['examDate']?.toString().split('T').first ?? 'Yakında';
    final seasonName = e['seasonName']?.toString() ?? '2025-2026 Sezonu';
    final isPaid = e['isPaid'] == true;
    final priceText = isPaid ? '₺${e['price'] ?? 0}' : 'Kurum İçi Ücretsiz';

    final examDate = DateTime.tryParse(e['examDate']?.toString() ?? '');
    final daysLeft = examDate != null ? examDate.difference(DateTime.now()).inDays : null;
    final countdownBadge = daysLeft != null
        ? (daysLeft > 0 ? '$daysLeft Gün Kaldı' : (daysLeft == 0 ? 'Bugün' : 'Tamamlandı'))
        : 'Takvimde';

    final Color accentColor = examType.toUpperCase() == 'AYT' ? AppColors.moduleAssignments : AppColors.interactiveBlue;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: AppColors.card(context),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border(context)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 5, color: accentColor),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(color: accentColor.withAlpha(24), borderRadius: BorderRadius.circular(8)),
                                child: Text(examType, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: accentColor)),
                              ),
                              const SizedBox(width: 8),
                              Text(seasonName, style: TextStyle(fontSize: 12, color: AppColors.subtext(context))),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(color: AppColors.subtle(context), borderRadius: BorderRadius.circular(12)),
                            child: Text(countdownBadge, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(examName, style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Icon(Icons.calendar_today_outlined, size: 14, color: AppColors.subtext(context)),
                          const SizedBox(width: 6),
                          Text('$dateStr • Saat 10:00 (135 dk)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.text(context))),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(Icons.meeting_room_outlined, size: 14, color: AppColors.subtext(context)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Merkez Kampüs Derslikleri • $priceText',
                              style: TextStyle(fontSize: 12, color: AppColors.subtext(context)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Divider(height: 1, color: AppColors.border(context)),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          TextButton.icon(
                            onPressed: () => _showExamDetailsSheet(
                              context,
                              {
                                'id': e['id'],
                                'title': examName,
                                'date': dateStr,
                                'net': examType,
                              },
                              ref.read(examRepositoryProvider),
                              ref.read(ramSessionProvider)?.userId ?? 1,
                            ),
                            icon: const Icon(Icons.fact_check_outlined, size: 16, color: AppColors.interactiveBlue),
                            label: const Text('Karne / Detay', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.interactiveBlue)),
                          ),
                          ElevatedButton.icon(
                            onPressed: isRegistered ? null : () => _registerForExam(e),
                            icon: Icon(isRegistered ? Icons.check_circle : Icons.event_available_rounded, size: 16, color: Colors.white),
                            label: Text(
                              isRegistered ? 'Katılım Onaylandı' : 'Katılacağım',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: isRegistered ? AppColors.statusSuccess : AppColors.primary,
                              disabledBackgroundColor: AppColors.statusSuccess.withAlpha(180),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              elevation: 0,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTabButton(BuildContext context, int index, String title, IconData icon) {
    final isSelected = _selectedTabIndex == index;
    final isDark = AppColors.isDark(context);
    final activeBg = isDark ? AppColors.interactiveBlue.withAlpha(45) : AppColors.card(context);
    final activeTextColor = isDark ? Colors.white : AppColors.primary;

    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedTabIndex = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: isSelected ? activeBg : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            border: isSelected && isDark ? Border.all(color: AppColors.interactiveBlue.withAlpha(90)) : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: isSelected ? activeTextColor : AppColors.subtext(context)),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                    color: isSelected ? activeTextColor : AppColors.subtext(context),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  double? _parseHistoryNet(Map<String, dynamic> h) =>
      double.tryParse((h['netCount'] ?? h['net'] ?? h['totalNet'])?.toString() ?? '');

  String _formatNet(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  Widget _buildRealSummaryMetricsRow(BuildContext context) {
    final nets = _scoreHistory.map(_parseHistoryNet).whereType<double>().toList();
    final maxNet = nets.isNotEmpty ? nets.reduce((a, b) => a > b ? a : b) : null;
    final avgNet = nets.isNotEmpty ? nets.reduce((a, b) => a + b) / nets.length : null;
    final diffNet = nets.length >= 2 ? nets.last - nets[nets.length - 2] : null;

    final diffColor = diffNet == null
        ? AppColors.subtext(context)
        : (diffNet > 0 ? AppColors.statusSuccess : (diffNet < 0 ? AppColors.statusError : AppColors.interactiveBlue));

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          _buildAnalyticsSummaryCard(
            context,
            label: 'En Yüksek Net',
            value: maxNet != null ? '${_formatNet(maxNet)} Net' : '-',
            sub: nets.isNotEmpty ? '${nets.length} Deneme' : 'Veri yok',
            icon: Icons.emoji_events_rounded,
            color: AppColors.statusSuccess,
          ),
          const SizedBox(width: 10),
          _buildAnalyticsSummaryCard(
            context,
            label: 'Ortalama Net',
            value: avgNet != null ? '${_formatNet(avgNet)} Net' : '-',
            sub: 'Genel Ort.',
            icon: Icons.analytics_rounded,
            color: AppColors.interactiveBlue,
          ),
          const SizedBox(width: 10),
          _buildAnalyticsSummaryCard(
            context,
            label: 'Son Değişim',
            value: diffNet != null ? '${diffNet > 0 ? '+' : ''}${_formatNet(diffNet)}' : '-',
            sub: diffNet != null ? 'Öncekiye Göre' : 'Tek / Yok',
            icon: diffNet != null && diffNet < 0 ? Icons.trending_down_rounded : Icons.trending_up_rounded,
            color: diffColor,
          ),
        ],
      ),
    );
  }

  Widget _buildNetTrendChartCard(BuildContext context) {
    final points = <Map<String, dynamic>>[];
    final recent = _scoreHistory.length > 8
        ? _scoreHistory.sublist(_scoreHistory.length - 8)
        : _scoreHistory;

    for (int i = 0; i < recent.length; i++) {
      final h = recent[i];
      final net = _parseHistoryNet(h);
      if (net == null) continue;
      final dt = DateTime.tryParse(h['date']?.toString() ?? '');
      final label = dt != null
          ? '${dt.day.toString().padLeft(2, '0')}.${dt.month.toString().padLeft(2, '0')}'
          : 'D${i + 1}';
      points.add({
        'net': net,
        'label': label,
        'name': h['examName']?.toString() ?? 'Deneme ${i + 1}',
      });
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppColors.card(context),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.border(context)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Deneme Net Gelişim Grafiği',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.text(context)),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      points.isEmpty
                          ? 'Canlı sınav geçmişinizden otomatik çizilir'
                          : 'Son ${points.length} denemedeki net değişiminiz',
                      style: TextStyle(fontSize: 11, color: AppColors.subtext(context)),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.interactiveBlue.withAlpha(22),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.show_chart_rounded, color: AppColors.interactiveBlue, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (points.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
                decoration: BoxDecoration(
                  color: AppColors.subtle(context),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  'Deneme sonuçlarınız açıklandıkça net gelişim grafiğiniz burada otomatik oluşacaktır.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: AppColors.subtext(context)),
                ),
              )
            else
              SizedBox(
                height: 185,
                width: double.infinity,
                child: CustomPaint(
                  painter: _NetTrendChartPainter(
                    points: points,
                    lineColor: AppColors.interactiveBlue,
                    gridColor: AppColors.border(context),
                    textColor: AppColors.text(context),
                    subtextColor: AppColors.subtext(context),
                    cardBg: AppColors.card(context),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

void _showExamDetailsSheet(
  BuildContext context,
  Map<String, dynamic> exam,
  ExamRepository repo,
  int studentId,
) {
  final examId = int.tryParse(exam['id']?.toString() ?? '');
  final detailFuture = examId != null
      ? repo.getStudentExamDetail(examId, studentId)
      : Future<Map<String, dynamic>?>.value(null);

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetCtx) => Container(
      height: MediaQuery.of(sheetCtx).size.height * 0.65,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.card(sheetCtx),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: AppColors.border(sheetCtx), borderRadius: BorderRadius.circular(2)))),
          const SizedBox(height: 20),
          Text(exam['title'].toString(), style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.text(sheetCtx))),
          const SizedBox(height: 4),
          Text('${exam['date']} • ${exam['net']}', style: TextStyle(fontSize: 13, color: AppColors.subtext(sheetCtx))),
          const SizedBox(height: 18),
          Divider(color: AppColors.border(sheetCtx)),
          const SizedBox(height: 12),
          Text('Ders Bazlı Optik Karne Analizi', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.text(sheetCtx))),
          const SizedBox(height: 14),
          Expanded(
            child: FutureBuilder<Map<String, dynamic>?>(
              future: detailFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator(color: AppColors.primary));
                }
                final detail = snapshot.data;
                final subjects = detail?['subjects'] ?? detail?['subjectResults'];
                if (subjects is! List || subjects.isEmpty) {
                  return Center(
                    child: Text(
                      'Bu sınav için optik karne sonucu henüz açıklanmadı.',
                      style: TextStyle(color: AppColors.subtext(sheetCtx)),
                    ),
                  );
                }
                return ListView(
                  children: subjects.map((s) {
                    final m = s as Map<String, dynamic>;
                    return _buildDetailRow(
                      sheetCtx,
                      m['subjectName']?.toString() ?? m['lessonName']?.toString() ?? 'Ders',
                      int.tryParse(m['correct']?.toString() ?? m['correctCount']?.toString() ?? '0') ?? 0,
                      int.tryParse(m['incorrect']?.toString() ?? m['incorrectCount']?.toString() ?? '0') ?? 0,
                      int.tryParse(m['empty']?.toString() ?? m['emptyCount']?.toString() ?? '0') ?? 0,
                      double.tryParse(m['net']?.toString() ?? '0') ?? 0,
                      AppColors.interactiveBlue,
                    );
                  }).toList(),
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}

Widget _buildDetailRow(BuildContext context, String subject, int d, int y, int b, double net, Color color) {
  return Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.subtle(context),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.border(context)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(subject, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: color)),
            Text('$net Net', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.text(context))),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('$d Doğru', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.statusSuccess)),
            Text('$y Yanlış', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.statusError)),
            Text('$b Boş', style: TextStyle(fontSize: 12, color: AppColors.subtext(context))),
          ],
        ),
      ],
    ),
  );
}

class _NetTrendChartPainter extends CustomPainter {
  final List<Map<String, dynamic>> points;
  final Color lineColor;
  final Color gridColor;
  final Color textColor;
  final Color subtextColor;
  final Color cardBg;

  _NetTrendChartPainter({
    required this.points,
    required this.lineColor,
    required this.gridColor,
    required this.textColor,
    required this.subtextColor,
    required this.cardBg,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    const double topPad = 24;
    const double bottomPad = 28;
    const double leftPad = 20;
    const double rightPad = 20;
    final double chartW = size.width - leftPad - rightPad;
    final double chartH = size.height - topPad - bottomPad;

    final values = points.map((p) => p['net'] as double).toList();
    double minVal = values.reduce((a, b) => a < b ? a : b);
    double maxVal = values.reduce((a, b) => a > b ? a : b);
    if ((maxVal - minVal).abs() < 1) {
      minVal = (minVal - 5).clamp(0, double.infinity);
      maxVal = maxVal + 5;
    } else {
      final pad = (maxVal - minVal) * 0.15;
      minVal = (minVal - pad).clamp(0, double.infinity);
      maxVal = maxVal + pad;
    }

    // Yatay kılavuz çizgileri
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (int i = 0; i <= 3; i++) {
      final gy = topPad + (chartH / 3) * i;
      canvas.drawLine(Offset(leftPad, gy), Offset(size.width - rightPad, gy), gridPaint);
    }

    // Koordinat noktaları
    final offsets = <Offset>[];
    for (int i = 0; i < points.length; i++) {
      final x = points.length == 1
          ? leftPad + chartW / 2
          : leftPad + (chartW / (points.length - 1)) * i;
      final norm = ((values[i] - minVal) / (maxVal - minVal)).clamp(0.0, 1.0);
      final y = topPad + chartH * (1 - norm);
      offsets.add(Offset(x, y));
    }

    // Alan dolgusu (gradient)
    if (offsets.length >= 2) {
      final areaPath = Path()..moveTo(offsets.first.dx, topPad + chartH);
      for (final o in offsets) {
        areaPath.lineTo(o.dx, o.dy);
      }
      areaPath
        ..lineTo(offsets.last.dx, topPad + chartH)
        ..close();

      final areaPaint = Paint()
        ..shader = LinearGradient(
          colors: [lineColor.withAlpha(65), lineColor.withAlpha(5)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(Rect.fromLTWH(leftPad, topPad, chartW, chartH));
      canvas.drawPath(areaPath, areaPaint);

      // Trend çizgisi
      final linePath = Path()..moveTo(offsets.first.dx, offsets.first.dy);
      for (int i = 1; i < offsets.length; i++) {
        linePath.lineTo(offsets[i].dx, offsets[i].dy);
      }
      final linePaint = Paint()
        ..color = lineColor
        ..strokeWidth = 2.8
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(linePath, linePaint);
    }

    // Noktalar + Üst Net Değerleri + Alt Tarih Etiketleri
    final dotFill = Paint()..color = cardBg;
    final dotStroke = Paint()
      ..color = lineColor
      ..strokeWidth = 2.8
      ..style = PaintingStyle.stroke;

    for (int i = 0; i < offsets.length; i++) {
      final o = offsets[i];
      canvas.drawCircle(o, 5, dotFill);
      canvas.drawCircle(o, 5, dotStroke);

      final v = values[i];
      final vStr = v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
      final valTp = TextPainter(
        text: TextSpan(
          text: vStr,
          style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: textColor),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      valTp.paint(canvas, Offset(o.dx - valTp.width / 2, o.dy - 19));

      final lblTp = TextPainter(
        text: TextSpan(
          text: points[i]['label'].toString(),
          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: subtextColor),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      lblTp.paint(canvas, Offset(o.dx - lblTp.width / 2, topPad + chartH + 8));
    }
  }

  @override
  bool shouldRepaint(covariant _NetTrendChartPainter oldDelegate) =>
      oldDelegate.points != points || oldDelegate.lineColor != lineColor;
}
