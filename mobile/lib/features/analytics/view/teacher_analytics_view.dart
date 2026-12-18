// Dosyanın Amacı: 8. görseldeki "Sınav Takvimi & Salon Denetimi / Analitik"
// tasarımıyla akademisyenlerin sınıf bazlı deneme sıralamalarını gördüğü ve
// yeni sınav planlayabildiği ekran (/api/Classrooms, /api/Exams, /api/Analytics).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/school_lookup_repository.dart';
import '../../../core/theme/app_theme.dart';
import '../../../ui/theme/app_colors.dart';
import '../../exams/repository/exam_repository.dart';

class TeacherAnalyticsView extends ConsumerStatefulWidget {
  const TeacherAnalyticsView({super.key});

  @override
  ConsumerState<TeacherAnalyticsView> createState() => _TeacherAnalyticsViewState();
}

class _TeacherAnalyticsViewState extends ConsumerState<TeacherAnalyticsView> {
  bool _isLoading = true;
  int _selectedTab = 0; // 0: Yaklaşan Sınavlar, 1: Sınıf Sıralaması
  String? _selectedClass;
  String? _selectedExam;
  int _selectedClassId = 1;
  int _selectedExamId = 1;

  List<Map<String, dynamic>> _classroomItems = [];
  List<Map<String, dynamic>> _examItems = [];

  String _classAverageText = '-';
  String _participationText = '-';

  List<Map<String, dynamic>> _studentRankings = [];
  List<Map<String, dynamic>> _weakTopics = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _initFiltersAndLoad());
  }

  Future<void> _initFiltersAndLoad() async {
    setState(() => _isLoading = true);
    final repo = ref.read(examRepositoryProvider);
    final classrooms = await repo.getClassrooms();
    final exams = await repo.getExams();

    if (!mounted) return;
    setState(() {
      _classroomItems = classrooms;
      _examItems = exams;
      if (classrooms.isNotEmpty) {
        _selectedClassId = int.tryParse(classrooms.first['id']?.toString() ?? '1') ?? 1;
        _selectedClass = classrooms.first['name']?.toString();
      }
      if (exams.isNotEmpty) {
        _selectedExamId = int.tryParse(exams.first['id']?.toString() ?? '1') ?? 1;
        _selectedExam = exams.first['name']?.toString();
      }
    });

    await _loadClassroomAnalytics();
  }

  Future<void> _loadClassroomAnalytics() async {
    final data = await ref
        .read(examRepositoryProvider)
        .getClassroomExamAnalytics(_selectedClassId, _selectedExamId);

    if (!mounted) return;
    setState(() {
      _isLoading = false;
      if (data != null) {
        if (data['averageScore'] != null) {
          _classAverageText = '${data['averageScore']} Puan';
        }
        final rankings = data['rankings'] ?? data['students'];
        if (rankings is List) {
          _studentRankings = rankings.asMap().entries.map((entry) {
            final idx = entry.key;
            final item = entry.value as Map<String, dynamic>;
            final trendVal = item['trend'] is int ? item['trend'] as int : 1;
            return {
              'rank': item['rank'] ?? (idx + 1),
              'name': item['studentName'] ?? item['fullName'] ?? 'Öğrenci',
              'net': item['netCount'] ?? item['score'] ?? 0,
              'trend': trendVal,
              'change': item['change']?.toString() ?? '${item['score'] ?? ''}',
            };
          }).toList();
          _participationText = '${_studentRankings.length} Öğrenci';
        }
        final weak = data['weakTopics'];
        if (weak is List) {
          _weakTopics = List<Map<String, dynamic>>.from(weak);
        }
      }
    });
  }

  void _showCreateExamSheet() {
    final nameController = TextEditingController();
    String examType = 'TYT';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(sheetContext).viewInsets.bottom, left: 24, right: 24, top: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Yeni Deneme Sınavı Planla', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.text(context))),
              const SizedBox(height: 14),
              TextField(
                controller: nameController,
                decoration: const InputDecoration(labelText: 'Sınav Adı (Örn: Türkiye Geneli TYT Deneme #5)', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              Row(
                children: ['TYT', 'AYT', 'LGS'].map((t) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(t),
                      selected: examType == t,
                      onSelected: (_) => setSheetState(() => examType = t),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () async {
                    if (nameController.text.trim().isEmpty) return;
                    final ok = await ref.read(examRepositoryProvider).createExam(
                          name: nameController.text.trim(),
                          examDate: DateTime.now().add(const Duration(days: 5)),
                          examType: examType,
                        );
                    if (!mounted || !sheetContext.mounted) return;
                    Navigator.pop(sheetContext);
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(ok ? 'Yeni sınav takvime eklendi!' : 'Sınav oluşturulamadı.'),
                      backgroundColor: ok ? AppColors.statusSuccess : AppColors.statusError,
                    ));
                    if (ok) _initFiltersAndLoad();
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, padding: const EdgeInsets.symmetric(vertical: 14)),
                  child: const Text('Sınavı Takvime Ekle', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: AppBar(
        backgroundColor: AppColors.card(context),
        elevation: 0,
        centerTitle: true,
        iconTheme: IconThemeData(color: AppColors.text(context)),
        title: Text('Yönetim Paneli', style: TextStyle(color: AppColors.text(context), fontWeight: FontWeight.bold, fontSize: 17)),
        actions: [
          IconButton(
            tooltip: AppColors.isDark(context) ? 'Açık Temaya Geç' : 'Koyu Temaya Geç',
            icon: Icon(
              AppColors.isDark(context) ? Icons.light_mode_rounded : Icons.dark_mode_outlined,
              color: AppColors.isDark(context) ? Colors.amber : AppColors.subtext(context),
              size: 21,
            ),
            onPressed: () {
              final isDark = AppColors.isDark(context);
              ref.read(themeModeProvider.notifier).state =
                  isDark ? ThemeMode.light : ThemeMode.dark;
            },
          ),
          IconButton(icon: const Icon(Icons.add_circle_outline), tooltip: 'Yeni Sınav Ekle', onPressed: _showCreateExamSheet),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _initFiltersAndLoad),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: LinearProgressIndicator(color: AppColors.primary, minHeight: 2),
              ),

            // 1. LACİVERT HERO KARTI (8. Görseldeki Tasarım)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: AppColors.primaryGradient,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [BoxShadow(color: AppColors.primary.withAlpha(45), blurRadius: 18, offset: const Offset(0, 8))],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(color: Colors.white.withAlpha(25), borderRadius: BorderRadius.circular(14)),
                        child: const Text('• Kurumsal Deneme & Analitik', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                      ),
                      const Icon(Icons.verified_user_outlined, color: Colors.white, size: 26),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text('Sınav Takvimi &\nSalon Denetimi', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold, height: 1.2)),
                  const SizedBox(height: 6),
                  const Text('Otomatik Salon Lojistiği ve Sınıf Performans Analizi', style: TextStyle(color: Colors.white70, fontSize: 12)),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.statusError,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.notifications_active, color: Colors.white, size: 16),
                            const SizedBox(width: 8),
                            Text('${_examItems.length} Deneme Sınavı Aktif', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                          ],
                        ),
                        GestureDetector(
                          onTap: _showCreateExamSheet,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                            child: const Text('Sınav Planla', style: TextStyle(color: AppColors.statusError, fontSize: 11, fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 2. 2x2 METRİK KUTULARI (8. Görseldeki Tasarım)
            Row(
              children: [
                _buildGridMetric(context, 'Planlanan Sınavlar', '${_examItems.length}', 'Aktif', Icons.calendar_today_outlined, AppColors.primary),
                const SizedBox(width: 12),
                _buildGridMetric(context, 'Tahsis Edilen Sınıf', '${_classroomItems.length}', 'Derslik', Icons.meeting_room_outlined, AppColors.subtext(context)),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _buildGridMetric(context, 'Sınıf Ortalaması', _classAverageText, 'Puan', Icons.analytics_outlined, AppColors.interactiveBlue),
                const SizedBox(width: 12),
                _buildGridMetric(context, 'Sınav Katılımı', _participationText, '✓', Icons.event_seat_outlined, AppColors.statusSuccess),
              ],
            ),
            const SizedBox(height: 18),

            // 3. SEKME HAPLARI
            Row(
              children: [
                _buildTabPill(context, 0, 'Yaklaşan Sınavlar'),
                const SizedBox(width: 10),
                _buildTabPill(context, 1, 'Sınıf Sıralaması & Analiz'),
              ],
            ),
            const SizedBox(height: 16),

            if (_selectedTab == 0) ...[
              // YAKLAŞAN SINAV KARTLARI (8. ve 3. Görseldeki Tasarım)
              if (_examItems.isEmpty && !_isLoading)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(color: AppColors.card(context), borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.border(context))),
                  child: Text('Kayıtlı deneme sınavı bulunamadı.', textAlign: TextAlign.center, style: TextStyle(color: AppColors.subtext(context))),
                )
              else
                ..._examItems.map((e) => _buildExamScheduleCard(context, e)),

              // 3. GÖRSELDEKİ GÜVENLİK VE MEVZUAT MERKEZİ KARTI
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppColors.card(context),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.border(context)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.gavel_rounded, color: AppColors.statusError, size: 20),
                        const SizedBox(width: 8),
                        Text('Güvenlik ve Mevzuat Merkezi', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Sıfır tolerans kuralı uygulanmaktadır. Salon gözetmenlik ve sınıf kapasite dağılımı EYS algoritması tarafından otomatik denetlenir.',
                      style: TextStyle(fontSize: 12, color: AppColors.subtext(context), height: 1.4),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Icon(Icons.verified_user_outlined, color: AppColors.interactiveBlue, size: 16),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Yapay Zeka Oturma Entropisi: %99.4 Kopya Önleme Dağılımı',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.text(context)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ] else ...[
              // SINIF VE SINAV SEÇİCİ + ÖĞRENCİ SIRALAMASI
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(color: AppColors.card(context), borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.border(context))),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          isExpanded: true,
                          value: _selectedClass,
                          hint: const Text('Sınıf Seç'),
                          items: _classroomItems
                              .map((c) => DropdownMenuItem(value: c['name']?.toString(), child: Text(c['name']?.toString() ?? 'Sınıf', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold))))
                              .toList(),
                          onChanged: (val) {
                            if (val == null) return;
                            final found = _classroomItems.firstWhere((c) => c['name']?.toString() == val);
                            setState(() {
                              _selectedClass = val;
                              _selectedClassId = int.tryParse(found['id'].toString()) ?? 1;
                              _isLoading = true;
                            });
                            _loadClassroomAnalytics();
                          },
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(color: AppColors.card(context), borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.border(context))),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          isExpanded: true,
                          value: _selectedExam,
                          hint: const Text('Sınav Seç'),
                          items: _examItems
                              .map((e) => DropdownMenuItem(value: e['name']?.toString(), child: Text(e['name']?.toString() ?? 'Sınav', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold), maxLines: 1, overflow: TextOverflow.ellipsis)))
                              .toList(),
                          onChanged: (val) {
                            if (val == null) return;
                            final found = _examItems.firstWhere((e) => e['name']?.toString() == val);
                            setState(() {
                              _selectedExam = val;
                              _selectedExamId = int.tryParse(found['id'].toString()) ?? 1;
                              _isLoading = true;
                            });
                            _loadClassroomAnalytics();
                          },
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              if (_weakTopics.isNotEmpty) ...[
                Text('Kritik Eksikler (Sınıf Geneli)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: AppColors.statusError.withAlpha(20), borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.statusError.withAlpha(60))),
                  child: Column(
                    children: _weakTopics
                        .map((t) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                children: [
                                  Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: AppColors.statusError, borderRadius: BorderRadius.circular(8)), child: Text(t['lessonName']?.toString() ?? 'Ders', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold))),
                                  const SizedBox(width: 12),
                                  Expanded(child: Text(t['topicName']?.toString() ?? 'Konu', style: const TextStyle(color: AppColors.statusError, fontWeight: FontWeight.bold, fontSize: 14))),
                                  Text(t['errorRate']?.toString() ?? '-', style: const TextStyle(color: AppColors.statusError, fontWeight: FontWeight.bold, fontSize: 12)),
                                ],
                              ),
                            ))
                        .toList(),
                  ),
                ),
                const SizedBox(height: 18),
              ],

              Text('Öğrenci Sıralaması', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.text(context))),
              const SizedBox(height: 10),
              if (_studentRankings.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(color: AppColors.card(context), borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border(context))),
                  child: Text('Bu sınıf ve sınav için henüz sonuç kaydı bulunmuyor.', textAlign: TextAlign.center, style: TextStyle(color: AppColors.subtext(context))),
                )
              else
                ..._studentRankings.map((student) => _buildStudentRankCard(context, student)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildGridMetric(BuildContext context, String title, String value, String badge, IconData icon, Color badgeColor) {
    return Expanded(
      child: Container(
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
                Expanded(child: Text(title, style: TextStyle(fontSize: 12, color: AppColors.subtext(context)), maxLines: 1, overflow: TextOverflow.ellipsis)),
                Icon(icon, size: 18, color: AppColors.primary),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Flexible(child: Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppColors.text(context)), overflow: TextOverflow.ellipsis)),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: badgeColor.withAlpha(24), borderRadius: BorderRadius.circular(8)),
                  child: Text(badge, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: badgeColor)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabPill(BuildContext context, int idx, String label) {
    final isSelected = _selectedTab == idx;
    return GestureDetector(
      onTap: () => setState(() => _selectedTab = idx),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.card(context) : Colors.transparent,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: isSelected ? AppColors.primary : AppColors.border(context), width: isSelected ? 1.5 : 1),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: isSelected ? AppColors.primary : AppColors.subtext(context),
          ),
        ),
      ),
    );
  }

  Widget _buildExamScheduleCard(BuildContext context, Map<String, dynamic> e) {
    final dateStr = e['examDate']?.toString().split('T').first ?? '';
    final examType = e['examType']?.toString() ?? 'TYT';
    final seasonName = e['seasonName']?.toString() ?? '2025-2026';

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: AppColors.card(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border(context)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 5, color: AppColors.primary),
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
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(color: AppColors.subtle(context), borderRadius: BorderRadius.circular(8)),
                                child: Text(examType, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                              ),
                              const SizedBox(width: 8),
                              Text(seasonName, style: TextStyle(fontSize: 12, color: AppColors.subtext(context))),
                            ],
                          ),
                          const Icon(Icons.science_outlined, color: AppColors.primary, size: 18),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(e['name']?.toString() ?? 'Deneme Sınavı', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Icon(Icons.calendar_today_outlined, size: 14, color: AppColors.subtext(context)),
                          const SizedBox(width: 6),
                          Text('$dateStr • 10:00 (120 dk)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.text(context))),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(Icons.location_on_outlined, size: 14, color: AppColors.subtext(context)),
                          const SizedBox(width: 6),
                          Text('Kurum Merkez Derslikleri • ${e['templateName'] ?? 'Standart Optik'}', style: TextStyle(fontSize: 12, color: AppColors.subtext(context))),
                        ],
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: () {
                            setState(() {
                              _selectedExam = e['name']?.toString();
                              _selectedExamId = int.tryParse(e['id']?.toString() ?? '1') ?? 1;
                              _selectedTab = 1;
                              _isLoading = true;
                            });
                            _loadClassroomAnalytics();
                          },
                          icon: const Icon(Icons.leaderboard_outlined, size: 16, color: Colors.white),
                          label: const Text('Sınıf Sıralaması & Analizi Gör', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.interactiveBlue,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            elevation: 0,
                          ),
                        ),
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

  Widget _buildStudentRankCard(BuildContext context, Map<String, dynamic> student) {
    final int trend = (student['trend'] is int) ? student['trend'] as int : 0;
    final Color trendColor = trend > 0 ? AppColors.statusSuccess : (trend < 0 ? AppColors.statusError : AppColors.subtext(context));
    final IconData trendIcon = trend > 0 ? Icons.trending_up : (trend < 0 ? Icons.trending_down : Icons.trending_flat);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppColors.card(context), borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border(context))),
      child: Row(
        children: [
          Container(width: 34, height: 34, alignment: Alignment.center, decoration: BoxDecoration(color: AppColors.subtle(context), shape: BoxShape.circle), child: Text('#${student['rank']}', style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.text(context), fontSize: 12))),
          const SizedBox(width: 12),
          Expanded(child: Text(student['name'].toString(), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.text(context)))),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('${student['net']} Net', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.text(context))),
              const SizedBox(height: 2),
              Row(
                children: [
                  Icon(trendIcon, size: 14, color: trendColor),
                  const SizedBox(width: 4),
                  Text(student['change'].toString(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: trendColor)),
                ],
              )
            ],
          )
        ],
      ),
    );
  }
}
