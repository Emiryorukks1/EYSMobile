// Dosyanın Amacı: Öğretmenin rehberlik ettiği öğrencilerin durumunu,
// canlı deneme netlerini, ders bazlı başarılarını, geçmiş koçluk notlarını
// takip ettiği, doğrudan öğrencinin yol haritasına yeni görev atayabildiği
// (POST /api/StudentTasks) ve koçluk/risk notu kaydedebildiği (POST /api/Coaching/notes) panel.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/isar_manager.dart';
import '../../../core/network/school_lookup_repository.dart';
import '../../../core/theme/app_theme.dart';
import '../../../ui/theme/app_colors.dart';
import '../../ai_coach/repository/ai_coach_repository.dart';
import '../../exams/repository/exam_repository.dart';
import '../repository/coaching_repository.dart';

class CoachingView extends ConsumerStatefulWidget {
  const CoachingView({super.key});

  @override
  ConsumerState<CoachingView> createState() => _CoachingViewState();
}

class _CoachingViewState extends ConsumerState<CoachingView> {
  bool _isLoading = true;
  int _selectedFilter = 0; // 0: Tümü, 1: Riskli / Takip, 2: İyi Durumda
  String _searchQuery = '';
  List<Map<String, dynamic>> _mentees = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadMentees());
  }

  Future<void> _loadMentees() async {
    setState(() => _isLoading = true);
    final teacherId = ref.read(ramSessionProvider)?.userId ?? 1;
    var list = await ref.read(coachingRepositoryProvider).getMentorStudents(teacherId);

    // Eğer bu öğretmene özel mentor ataması henüz yapılmamışsa kurumun gerçek öğrenci listesini (/api/Students) çek
    if (list.isEmpty) {
      list = await ref.read(schoolLookupRepositoryProvider).getAllStudents();
    }

    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _mentees = list.map((m) {
        final fullName = m['fullName']?.toString() ??
            m['studentName']?.toString() ??
            '${m['firstName'] ?? ''} ${m['lastName'] ?? ''}'.trim();
        return {
          'id': int.tryParse((m['studentId'] ?? m['id'] ?? '1').toString()) ?? 1,
          'name': fullName.isNotEmpty ? fullName : 'Öğrenci',
          'class': m['classroomName']?.toString() ?? 'Kurum Öğrencisi',
          'number': m['studentNumber']?.toString() ?? '',
          'missingTasks': int.tryParse((m['missingTasks'] ?? '0').toString()) ?? 0,
          'status': m['riskStatus']?.toString() ?? m['status']?.toString() ?? 'İyi',
          'lastMeeting': m['lastMeeting']?.toString() ?? 'Kayıtlı',
          'gpa': (m['averageScore'] ?? m['gpa'] ?? '-').toString(),
        };
      }).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final totalMentees = _mentees.length;
    final riskList = _mentees.where((m) =>
        m['status'].toString().toLowerCase().contains('risk') ||
        (m['missingTasks'] as int? ?? 0) > 0).toList();
    final safeList = _mentees.where((m) => !riskList.contains(m)).toList();

    final baseList = _selectedFilter == 1
        ? riskList
        : _selectedFilter == 2
            ? safeList
            : _mentees;

    final filtered = baseList.where((m) {
      if (_searchQuery.trim().isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return m['name'].toString().toLowerCase().contains(q) ||
          m['class'].toString().toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: AppBar(
        backgroundColor: AppColors.card(context),
        elevation: 0,
        iconTheme: IconThemeData(color: AppColors.text(context)),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('REHBERLİK VE AKADEMİK DANIŞMANLIK', style: TextStyle(color: AppColors.statusSuccess, fontWeight: FontWeight.bold, fontSize: 10)),
            Text('Koçluk & Rehberlik Merkezi', style: TextStyle(color: AppColors.text(context), fontWeight: FontWeight.bold, fontSize: 17)),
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
            onPressed: _loadMentees,
          ),
        ],
      ),
      body: Column(
        children: [
          if (_isLoading)
            const LinearProgressIndicator(color: AppColors.statusSuccess, minHeight: 2),

          // 1. ÜST ÖZET KARTLARI VE ARAMA/FİLTRE
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            decoration: BoxDecoration(
              color: AppColors.card(context),
              border: Border(bottom: BorderSide(color: AppColors.border(context))),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    _buildStatCard('Danışman Öğrenci', totalMentees.toString(), Icons.groups_rounded, AppColors.interactiveBlue),
                    const SizedBox(width: 12),
                    _buildStatCard('Yakın Takip / Risk', riskList.length.toString(), Icons.warning_amber_rounded, AppColors.statusError),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  onChanged: (v) => setState(() => _searchQuery = v),
                  style: TextStyle(fontSize: 13, color: AppColors.text(context)),
                  decoration: InputDecoration(
                    hintText: 'Öğrenci adı veya sınıf ara...',
                    hintStyle: TextStyle(fontSize: 13, color: AppColors.subtext(context)),
                    prefixIcon: Icon(Icons.search, size: 18, color: AppColors.subtext(context)),
                    filled: true,
                    fillColor: AppColors.subtle(context),
                    isDense: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _buildFilterChip(context, 0, 'Tümü ($totalMentees)'),
                    const SizedBox(width: 8),
                    _buildFilterChip(context, 1, 'Riskli / Eksik (${riskList.length})'),
                    const SizedBox(width: 8),
                    _buildFilterChip(context, 2, 'İyi Durumda (${safeList.length})'),
                  ],
                ),
              ],
            ),
          ),

          // 2. ÖĞRENCİ LİSTESİ
          Expanded(
            child: filtered.isEmpty && !_isLoading
                ? Center(
                    child: Text(
                      'Bu filtreye uygun öğrenci kaydı bulunamadı.',
                      style: TextStyle(color: AppColors.subtext(context)),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final student = filtered[index];
                      final missing = (student['missingTasks'] ?? 0) as int;
                      final isAtRisk = missing > 0 || student['status'].toString().toLowerCase().contains('risk');
                      final nameStr = student['name'].toString();

                      return GestureDetector(
                        onTap: () => _showStudentDetailsSheet(context, student),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.card(context),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: isAtRisk ? AppColors.statusError.withAlpha(80) : AppColors.border(context),
                            ),
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 24,
                                backgroundColor: isAtRisk ? AppColors.statusError.withAlpha(25) : AppColors.interactiveBlue.withAlpha(22),
                                child: Text(
                                  nameStr.isNotEmpty ? nameStr.substring(0, 1).toUpperCase() : 'Ö',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                    color: isAtRisk ? AppColors.statusError : AppColors.interactiveBlue,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(nameStr, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.text(context))),
                                    const SizedBox(height: 2),
                                    Text(
                                      student['number'].toString().isNotEmpty
                                          ? '${student['class']} • No: ${student['number']}'
                                          : student['class'].toString(),
                                      style: TextStyle(fontSize: 12, color: AppColors.subtext(context)),
                                    ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 4,
                                      children: [
                                        _buildBadge(
                                          isAtRisk ? 'Yakın Takip / Riskli' : 'Durum: ${student['status']}',
                                          isAtRisk ? AppColors.statusError : AppColors.statusSuccess,
                                        ),
                                        if (student['gpa'] != '-')
                                          _buildBadge('Ort: ${student['gpa']}', AppColors.interactiveBlue),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                decoration: BoxDecoration(
                                  color: AppColors.interactiveBlue.withAlpha(18),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Row(
                                  children: [
                                    Text('İncele', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.interactiveBlue)),
                                    SizedBox(width: 2),
                                    Icon(Icons.chevron_right, size: 16, color: AppColors.interactiveBlue),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(BuildContext context, int index, String label) {
    final isSelected = _selectedFilter == index;
    return GestureDetector(
      onTap: () => setState(() => _selectedFilter = index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.interactiveBlue : AppColors.subtle(context),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: isSelected ? Colors.white : AppColors.subtext(context),
          ),
        ),
      ),
    );
  }

  Widget _buildStatCard(String title, String value, IconData icon, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color.withAlpha(18),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withAlpha(45)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: color.withAlpha(30), shape: BoxShape.circle),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color)),
                  Text(title, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color.withAlpha(210)), maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBadge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withAlpha(22),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withAlpha(55)),
      ),
      child: Text(text, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: color)),
    );
  }

  // ===========================================================================
  // ÖĞRENCİ RÖNTGENİ (Canlı Analitik + Yol Haritası Görevleri + Geçmiş Koçluk Notları)
  // ===========================================================================
  void _showStudentDetailsSheet(BuildContext context, Map<String, dynamic> student) {
    final studentId = student['id'] as int? ?? 1;
    final nameStr = student['name'].toString();

    final dashboardFuture = ref.read(examRepositoryProvider).getStudentDashboard(studentId);
    final subjectsFuture = ref.read(examRepositoryProvider).getSubjectAnalysis(studentId);
    final tasksFuture = ref.read(aiCoachRepositoryProvider).getStudentTasks(studentId);
    final notesFuture = ref.read(coachingRepositoryProvider).getStudentNotes(studentId);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (sheetContext) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        maxChildSize: 0.92,
        minChildSize: 0.55,
        builder: (sheetContext, scrollController) => SingleChildScrollView(
          controller: scrollController,
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: AppColors.border(sheetContext), borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 20),

              // Öğrenci Başlık Kartı
              Row(
                children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: AppColors.interactiveBlue.withAlpha(24),
                    child: Text(
                      nameStr.isNotEmpty ? nameStr.substring(0, 1).toUpperCase() : 'Ö',
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppColors.interactiveBlue),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(nameStr, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.text(sheetContext))),
                        Text('${student['class']} • Öğrenci ID: #$studentId', style: TextStyle(fontSize: 12, color: AppColors.subtext(sheetContext))),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // 1. HIZLI AKSİYON BUTONLARI (Görev Ata & Koçluk Notu Gir)
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        _showAssignTaskToStudentSheet(context, studentId, nameStr);
                      },
                      icon: const Icon(Icons.add_task_rounded, color: Colors.white, size: 17),
                      label: const Text('Yol Haritasına Görev Ata', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.interactiveBlue,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        _showCreateCoachingNoteSheet(context, studentId, nameStr);
                      },
                      icon: const Icon(Icons.rate_review_outlined, color: Colors.white, size: 17),
                      label: const Text('Koçluk & Risk Notu Gir', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.statusSuccess,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),

              // 2. CANLI AKADEMİK PERFORMANS ÖZETİ (/api/Analytics/dashboard/{studentId})
              Text('Canlı Akademik Performans Röntgeni', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.text(sheetContext))),
              const SizedBox(height: 10),
              FutureBuilder<Map<String, dynamic>?>(
                future: dashboardFuture,
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const LinearProgressIndicator(color: AppColors.interactiveBlue);
                  }
                  final data = snap.data;
                  final avgScore = data?['averageScore']?.toString() ?? '-';
                  final advice = data?['aiAdvice']?.toString() ?? 'Öğrenci sınav verileri takip ediliyor.';
                  return Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.subtle(sheetContext),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.border(sheetContext)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: AppColors.interactiveBlue.withAlpha(24), shape: BoxShape.circle),
                          child: const Icon(Icons.auto_graph_rounded, color: AppColors.interactiveBlue, size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Genel Deneme Ortalaması: $avgScore', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.text(sheetContext))),
                              const SizedBox(height: 3),
                              Text(advice, style: TextStyle(fontSize: 12, color: AppColors.subtext(sheetContext))),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 14),

              // 3. DERS BAZLI BAŞARI ORANLARI (/api/Analytics/subjects/{studentId})
              FutureBuilder<List<Map<String, dynamic>>>(
                future: subjectsFuture,
                builder: (context, snap) {
                  final subjects = snap.data ?? [];
                  if (subjects.isEmpty) return const SizedBox.shrink();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Branş Bazlı Başarı Dağılımı', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.text(sheetContext))),
                      const SizedBox(height: 8),
                      ...subjects.take(4).map((s) {
                        final raw = double.tryParse(s['successRate']?.toString() ?? '0') ?? 0;
                        final norm = (raw > 1 ? raw / 100.0 : raw).clamp(0.0, 1.0);
                        final color = norm >= 0.70 ? AppColors.statusSuccess : (norm >= 0.45 ? AppColors.interactiveBlue : AppColors.statusError);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Column(
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(s['lessonName']?.toString() ?? 'Ders', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.text(sheetContext))),
                                  Text('%${(norm * 100).round()}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: color)),
                                ],
                              ),
                              const SizedBox(height: 4),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: LinearProgressIndicator(value: norm, minHeight: 6, backgroundColor: color.withAlpha(24), color: color),
                              ),
                            ],
                          ),
                        );
                      }),
                      const SizedBox(height: 12),
                    ],
                  );
                },
              ),

              // 4. ÖĞRENCİNİN YOL HARİTASI GÖREVLERİ (/api/StudentTasks/student/{studentId})
              Text('Öğrencinin Haftalık Yol Haritası Hedefleri', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.text(sheetContext))),
              const SizedBox(height: 8),
              FutureBuilder<List<Map<String, dynamic>>>(
                future: tasksFuture,
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator()));
                  }
                  final tasks = snap.data ?? [];
                  if (tasks.isEmpty) {
                    return Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.subtle(sheetContext),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        'Öğrencinin yol haritasında henüz kayıtlı görev yok. Yukarıdaki "Yol Haritasına Görev Ata" butonuyla hedef ekleyebilirsiniz.',
                        style: TextStyle(fontSize: 12, color: AppColors.subtext(sheetContext)),
                      ),
                    );
                  }
                  return Column(
                    children: tasks.take(5).map((t) {
                      final done = t['isCompleted'] == true;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: AppColors.subtle(sheetContext),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.border(sheetContext)),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              done ? Icons.check_circle : Icons.radio_button_unchecked,
                              size: 18,
                              color: done ? AppColors.statusSuccess : AppColors.statusWarning,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                '${t['dayOfWeek'] ?? ''} • ${t['lessonName'] ?? ''}: ${t['title'] ?? ''} (${t['targetQuestions'] ?? 20} Soru)',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.text(sheetContext)),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
              const SizedBox(height: 16),

              // 5. GEÇMİŞ KOÇLUK GÖRÜŞME NOTLARI (/api/Coaching/student/{studentId})
              Text('Geçmiş Koçluk & Rehberlik Notları', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.text(sheetContext))),
              const SizedBox(height: 8),
              FutureBuilder<List<Map<String, dynamic>>>(
                future: notesFuture,
                builder: (context, snap) {
                  final notes = snap.data ?? [];
                  if (notes.isEmpty) {
                    return Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.subtle(sheetContext),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        'Bu öğrenci için henüz koçluk görüşme notu girilmemiş.',
                        style: TextStyle(fontSize: 12, color: AppColors.subtext(sheetContext)),
                      ),
                    );
                  }
                  return Column(
                    children: notes.map((n) {
                      final risk = n['riskStatus']?.toString() ?? 'İyi';
                      final dateStr = n['meetingDate']?.toString().split('T').first ?? n['date']?.toString().split('T').first ?? '';
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.subtle(sheetContext),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.border(sheetContext)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                _buildBadge('Risk Durumu: $risk', risk.toLowerCase().contains('risk') ? AppColors.statusError : AppColors.statusSuccess),
                                Text(dateStr, style: TextStyle(fontSize: 11, color: AppColors.subtext(sheetContext))),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(n['note']?.toString() ?? '', style: TextStyle(fontSize: 13, color: AppColors.text(sheetContext))),
                            if ((n['nextGoal'] ?? '').toString().isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text('Sonraki Hedef: ${n['nextGoal']}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.interactiveBlue)),
                            ],
                          ],
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // ÖĞRENCİNİN YOL HARİTASINA CANLI GÖREV ATAMA (POST /api/StudentTasks)
  // ===========================================================================
  void _showAssignTaskToStudentSheet(BuildContext context, int studentId, String studentName) {
    final days = ['Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar'];
    const subjects = ['TYT Matematik', 'AYT Matematik', 'Türkçe', 'Fizik', 'Kimya', 'Biyoloji', 'Geometri'];
    String selectedDay = 'Pazartesi';
    String selectedSubject = 'AYT Matematik';
    final topicController = TextEditingController();
    final targetController = TextEditingController(text: '40');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(sheetCtx).viewInsets.bottom, left: 24, right: 24, top: 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: AppColors.border(sheetCtx), borderRadius: BorderRadius.circular(2)))),
                const SizedBox(height: 16),
                Text('$studentName • Yol Haritasına Görev Ata', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.text(sheetCtx))),
                const SizedBox(height: 4),
                Text('Bu görev doğrudan öğrencinin Haftalık Yol Haritası ekranına (POST /api/StudentTasks) düşer.', style: TextStyle(fontSize: 12, color: AppColors.subtext(sheetCtx))),
                const SizedBox(height: 14),

                Text('Gün Seçimi', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.subtext(sheetCtx))),
                const SizedBox(height: 6),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: days.map((d) {
                      final isSelected = selectedDay == d;
                      return GestureDetector(
                        onTap: () => setSheetState(() => selectedDay = d),
                        child: Container(
                          margin: const EdgeInsets.only(right: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                          decoration: BoxDecoration(
                            color: isSelected ? AppColors.interactiveBlue : AppColors.subtle(sheetCtx),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(d, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isSelected ? Colors.white : AppColors.text(sheetCtx))),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 12),

                Text('Ders Seçimi', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.subtext(sheetCtx))),
                const SizedBox(height: 6),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: subjects.map((s) {
                      final isSelected = selectedSubject == s;
                      return GestureDetector(
                        onTap: () => setSheetState(() => selectedSubject = s),
                        child: Container(
                          margin: const EdgeInsets.only(right: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                          decoration: BoxDecoration(
                            color: isSelected ? AppColors.primary : AppColors.subtle(sheetCtx),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(s, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isSelected ? Colors.white : AppColors.text(sheetCtx))),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 14),

                TextField(
                  controller: topicController,
                  style: TextStyle(color: AppColors.text(sheetCtx)),
                  decoration: InputDecoration(
                    labelText: 'Konu Başlığı (Örn: Türev Karma Soru Çözümü)',
                    labelStyle: TextStyle(color: AppColors.subtext(sheetCtx), fontSize: 13),
                    filled: true,
                    fillColor: AppColors.subtle(sheetCtx),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 12),

                TextField(
                  controller: targetController,
                  keyboardType: TextInputType.number,
                  style: TextStyle(color: AppColors.text(sheetCtx)),
                  decoration: InputDecoration(
                    labelText: 'Hedef Soru Sayısı (Örn: 40)',
                    labelStyle: TextStyle(color: AppColors.subtext(sheetCtx), fontSize: 13),
                    filled: true,
                    fillColor: AppColors.subtle(sheetCtx),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 18),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      final topic = topicController.text.trim();
                      if (topic.isEmpty) return;
                      final targetQ = int.tryParse(targetController.text.trim()) ?? 40;
                      final res = await ref.read(aiCoachRepositoryProvider).createStudentTask(
                            studentId: studentId,
                            dayOfWeek: selectedDay,
                            title: topic,
                            lessonName: selectedSubject,
                            targetQuestions: targetQ,
                          );
                      if (!mounted || !sheetCtx.mounted) return;
                      Navigator.pop(sheetCtx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            res != null
                                ? '$studentName yol haritasına "$selectedSubject - $topic" ($targetQ Soru) atandı!'
                                : 'Görev kaydedilemedi, bağlantıyı kontrol edin.',
                          ),
                          backgroundColor: res != null ? AppColors.statusSuccess : AppColors.statusError,
                        ),
                      );
                    },
                    icon: const Icon(Icons.send_rounded, color: Colors.white, size: 18),
                    label: const Text('Görevi Öğrenciye Ata', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.interactiveBlue,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // KOÇLUK & RİSK NOTU KAYDETME (POST /api/Coaching/notes)
  // ===========================================================================
  void _showCreateCoachingNoteSheet(BuildContext context, int studentId, String studentName) {
    String selectedRisk = 'İyi';
    final noteController = TextEditingController();
    final goalController = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(sheetCtx).viewInsets.bottom, left: 24, right: 24, top: 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: AppColors.border(sheetCtx), borderRadius: BorderRadius.circular(2)))),
                const SizedBox(height: 16),
                Text('$studentName • Koçluk Görüşme Notu', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.text(sheetCtx))),
                const SizedBox(height: 4),
                Text('Görüşme notu ve risk durumu EYS veritabanına (POST /api/Coaching/notes) kaydedilir.', style: TextStyle(fontSize: 12, color: AppColors.subtext(sheetCtx))),
                const SizedBox(height: 14),

                Text('Öğrenci Risk / Takip Durumu', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.subtext(sheetCtx))),
                const SizedBox(height: 8),
                Row(
                  children: ['İyi', 'Takip Edilmeli', 'Riskli'].map((r) {
                    final isSelected = selectedRisk == r;
                    final color = r == 'Riskli'
                        ? AppColors.statusError
                        : (r == 'Takip Edilmeli' ? AppColors.statusWarning : AppColors.statusSuccess);
                    return Expanded(
                      child: GestureDetector(
                        onTap: () => setSheetState(() => selectedRisk = r),
                        child: Container(
                          margin: const EdgeInsets.only(right: 8),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: isSelected ? color : AppColors.subtle(sheetCtx),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            r,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: isSelected ? Colors.white : AppColors.text(sheetCtx),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),

                TextField(
                  controller: noteController,
                  maxLines: 3,
                  style: TextStyle(color: AppColors.text(sheetCtx)),
                  decoration: InputDecoration(
                    labelText: 'Görüşme Özeti ve Değerlendirme Notu',
                    labelStyle: TextStyle(color: AppColors.subtext(sheetCtx), fontSize: 13),
                    filled: true,
                    fillColor: AppColors.subtle(sheetCtx),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 12),

                TextField(
                  controller: goalController,
                  style: TextStyle(color: AppColors.text(sheetCtx)),
                  decoration: InputDecoration(
                    labelText: 'Sonraki Görüşmeye Kadar Hedef (Örn: +10 TYT Net)',
                    labelStyle: TextStyle(color: AppColors.subtext(sheetCtx), fontSize: 13),
                    filled: true,
                    fillColor: AppColors.subtle(sheetCtx),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 18),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      final note = noteController.text.trim();
                      if (note.isEmpty) return;
                      final teacherId = ref.read(ramSessionProvider)?.userId ?? 1;
                      final ok = await ref.read(coachingRepositoryProvider).addCoachingNote(
                            studentId: studentId,
                            teacherId: teacherId,
                            riskStatus: selectedRisk,
                            note: note,
                            nextGoal: goalController.text.trim(),
                          );
                      if (!mounted || !sheetCtx.mounted) return;
                      Navigator.pop(sheetCtx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            ok
                                ? '$studentName için koçluk notu EYS veritabanına kaydedildi!'
                                : 'Koçluk notu kaydedilemedi.',
                          ),
                          backgroundColor: ok ? AppColors.statusSuccess : AppColors.statusError,
                        ),
                      );
                      if (ok) _loadMentees();
                    },
                    icon: const Icon(Icons.save_rounded, color: Colors.white, size: 18),
                    label: const Text('Koçluk Notunu Kaydet', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.statusSuccess,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
