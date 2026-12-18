// Dosyanın Amacı: 5. görseldeki "Ödevler ve Projeler" tasarımıyla hem öğrencilerin
// hem akademisyenlerin canlı ödev akışını gördüğü, akademisyenlerin "+ Yeni Ödev Ekle"
// butonuyla sınıflara ödev atayabildiği ekran (/api/Homeworks).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/isar_manager.dart';
import '../../../core/network/school_lookup_repository.dart';
import '../../../core/theme/app_theme.dart';
import '../../../ui/theme/app_colors.dart';
import '../repository/assignment_repository.dart';

class AssignmentView extends ConsumerStatefulWidget {
  const AssignmentView({super.key});

  @override
  ConsumerState<AssignmentView> createState() => _AssignmentViewState();
}

class _AssignmentViewState extends ConsumerState<AssignmentView> {
  bool _isLoading = true;
  int _selectedFilter = 0; // 0: Aktif Ödevler, 1: Değerlendirme Sırası, 2: Tamamlananlar
  String _searchQuery = '';
  final Set<String> _completedHomeworkIds = {};

  List<Map<String, dynamic>> _homeworks = [];
  List<Map<String, dynamic>> _classrooms = [];
  List<Map<String, dynamic>> _lessons = [];
  String _seasonLabel = 'Aktif Dönem';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadData());
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final lookup = ref.read(schoolLookupRepositoryProvider);
    final classrooms = await lookup.getClassrooms();
    final lessons = await lookup.getLessons();
    final season = await lookup.getActiveSeasonName();
    final homeworks = await ref.read(assignmentRepositoryProvider).getAllHomeworks();

    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _classrooms = classrooms;
      _lessons = lessons;
      if (season != null && season.isNotEmpty) _seasonLabel = season;
      _homeworks = homeworks;
    });
  }

  void _showCreateHomeworkSheet() {
    final titleController = TextEditingController();
    final descController = TextEditingController();
    int? selectedClassroomId = _classrooms.isNotEmpty
        ? int.tryParse(_classrooms.first['id']?.toString() ?? '')
        : 1;
    int? selectedLessonId = _lessons.isNotEmpty
        ? int.tryParse(_lessons.first['id']?.toString() ?? '')
        : 1;
    int dueDays = 3;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(sheetContext).viewInsets.bottom, left: 24, right: 24, top: 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: AppColors.border(context), borderRadius: BorderRadius.circular(2)))),
                const SizedBox(height: 16),
                Text('Yeni Ödev & Proje Ata', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                const SizedBox(height: 4),
                Text('Seçilen sınıfa canlı ödev kaydı oluşturur.', style: TextStyle(fontSize: 12, color: AppColors.subtext(context))),
                const SizedBox(height: 16),

                if (_classrooms.isNotEmpty)
                  DropdownButtonFormField<int>(
                    value: selectedClassroomId,
                    decoration: const InputDecoration(labelText: 'Hedef Sınıf', border: OutlineInputBorder()),
                    items: _classrooms.map((c) {
                      final cid = int.tryParse(c['id']?.toString() ?? '') ?? 1;
                      return DropdownMenuItem(value: cid, child: Text(c['name']?.toString() ?? 'Sınıf'));
                    }).toList(),
                    onChanged: (v) => setSheetState(() => selectedClassroomId = v),
                  ),
                const SizedBox(height: 12),

                if (_lessons.isNotEmpty)
                  DropdownButtonFormField<int>(
                    value: selectedLessonId,
                    decoration: const InputDecoration(labelText: 'Ders', border: OutlineInputBorder()),
                    items: _lessons.map((l) {
                      final lid = int.tryParse(l['id']?.toString() ?? '') ?? 1;
                      return DropdownMenuItem(value: lid, child: Text(l['name']?.toString() ?? 'Ders'));
                    }).toList(),
                    onChanged: (v) => setSheetState(() => selectedLessonId = v),
                  ),
                const SizedBox(height: 12),

                TextField(
                  controller: titleController,
                  decoration: const InputDecoration(labelText: 'Ödev Başlığı (Örn: Türev & İntegral Problem Seti)', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),

                TextField(
                  controller: descController,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Açıklama / Hedef Soru Sayısı', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),

                Row(
                  children: [
                    Text('Teslim Süresi:', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                    const SizedBox(width: 12),
                    ...[2, 3, 7].map((d) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text('$d Gün'),
                            selected: dueDays == d,
                            onSelected: (_) => setSheetState(() => dueDays = d),
                          ),
                        )),
                  ],
                ),
                const SizedBox(height: 20),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      if (titleController.text.trim().isEmpty) return;
                      final teacherId = ref.read(ramSessionProvider)?.userId ?? 1;
                      final ok = await ref.read(assignmentRepositoryProvider).createHomework(
                            title: titleController.text.trim(),
                            description: descController.text.trim(),
                            dueDate: DateTime.now().add(Duration(days: dueDays)),
                            classroomId: selectedClassroomId ?? 1,
                            teacherId: teacherId,
                            lessonId: selectedLessonId ?? 1,
                          );
                      if (!mounted || !sheetContext.mounted) return;
                      Navigator.pop(sheetContext);
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(ok ? 'Ödev EYS veritabanına kaydedildi!' : 'Ödev kaydedilemedi.'),
                        backgroundColor: ok ? AppColors.statusSuccess : AppColors.statusError,
                      ));
                      if (ok) _loadData();
                    },
                    icon: const Icon(Icons.send_rounded, color: Colors.white, size: 18),
                    label: const Text('Ödevi Yayınla', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(ramSessionProvider);
    final isTeacher = user?.role == 'teacher';
    final now = DateTime.now();

    final activeList = <Map<String, dynamic>>[];
    final pastList = <Map<String, dynamic>>[];
    for (final h in _homeworks) {
      final hwKey = (h['id'] ?? h['title'] ?? '').toString();
      final isMarkedDone = _completedHomeworkIds.contains(hwKey);
      final due = DateTime.tryParse(h['dueDate']?.toString() ?? '');
      if (isMarkedDone || (due != null && due.isBefore(now))) {
        pastList.add(h);
      } else {
        activeList.add(h);
      }
    }

    final baseList = _selectedFilter == 0
        ? activeList
        : _selectedFilter == 2
            ? pastList
            : _homeworks;

    final filtered = baseList.where((h) {
      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      final title = (h['title'] ?? '').toString().toLowerCase();
      final lesson = (h['lessonName'] ?? '').toString().toLowerCase();
      final teacher = (h['teacherName'] ?? '').toString().toLowerCase();
      final cls = (h['classroomName'] ?? '').toString().toLowerCase();
      return title.contains(q) || lesson.contains(q) || teacher.contains(q) || cls.contains(q);
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: AppBar(
        backgroundColor: AppColors.card(context),
        elevation: 0,
        centerTitle: true,
        iconTheme: IconThemeData(color: AppColors.text(context)),
        title: Text('Kontrol Paneli', style: TextStyle(color: AppColors.text(context), fontWeight: FontWeight.bold, fontSize: 17)),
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
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData),
        ],
      ),
      floatingActionButton: (isTeacher && MediaQuery.of(context).viewInsets.bottom == 0)
          ? FloatingActionButton.extended(
              onPressed: _showCreateHomeworkSheet,
              backgroundColor: AppColors.primary,
              icon: const Icon(Icons.add, color: Colors.white),
              label: const Text('Yeni Ödev Ekle', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            )
          : null,
      body: Column(
        children: [
          if (_isLoading)
            const LinearProgressIndicator(color: AppColors.primary, minHeight: 2),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. ÜST BAŞLIK (5. Görseldeki Tasarım)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              CircleAvatar(radius: 4, backgroundColor: AppColors.primary),
                              SizedBox(width: 6),
                              Text('AKADEMİK İŞ AKIŞLARI', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.primary, letterSpacing: 0.6)),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text('Ödevler ve Projeler', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: AppColors.text(context), letterSpacing: -0.5)),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(_seasonLabel, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.subtext(context))),
                          const Text('Ödev & Görev Takibi', style: TextStyle(fontSize: 11, color: AppColors.interactiveBlue)),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // 2. 3'LÜ ÖZET METRİK KARTLARI
                  Row(
                    children: [
                      _buildSummaryBox(
                        context,
                        icon: Icons.check_box_outlined,
                        iconColor: AppColors.text(context),
                        label: 'Toplam Ödev',
                        value: '${_homeworks.length}',
                        sub: 'Kayıtlı',
                      ),
                      const SizedBox(width: 10),
                      _buildSummaryBox(
                        context,
                        icon: Icons.pending_actions_rounded,
                        iconColor: AppColors.statusError,
                        label: 'Aktif Süreç',
                        value: '${activeList.length}',
                        sub: 'Teslim Bekleyen',
                        isHighlighted: true,
                      ),
                      const SizedBox(width: 10),
                      _buildSummaryBox(
                        context,
                        icon: Icons.bar_chart_rounded,
                        iconColor: AppColors.moduleAssignments,
                        label: 'Tamamlanan',
                        value: '${pastList.length}',
                        sub: 'Süresi Biten',
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // 3. FİLTRE HAPLARI
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildFilterPill(context, 0, 'Aktif Ödevler (${activeList.length})'),
                        const SizedBox(width: 8),
                        _buildFilterPill(context, 1, 'Tüm Liste (${_homeworks.length})'),
                        const SizedBox(width: 8),
                        _buildFilterPill(context, 2, 'Tamamlananlar (${pastList.length})'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 4. ARAMA KUTUSU
                  TextField(
                    onChanged: (v) => setState(() => _searchQuery = v),
                    decoration: InputDecoration(
                      hintText: 'Ödev, akademisyen veya konu ara...',
                      prefixIcon: Icon(Icons.search, color: AppColors.subtext(context)),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: Icon(Icons.clear, color: AppColors.subtext(context), size: 18),
                              onPressed: () => setState(() => _searchQuery = ''),
                            )
                          : null,
                      filled: true,
                      fillColor: AppColors.card(context),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: AppColors.border(context))),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: AppColors.border(context))),
                    ),
                  ),
                  const SizedBox(height: 22),

                  // 5. ÖNCELİKLİ GÖREV AKIŞI BAŞLIĞI
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Öncelikli Görev Akışı', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                      Text('${_homeworks.length} görevden ${filtered.length} tanesi', style: TextStyle(fontSize: 12, color: AppColors.subtext(context))),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // 6. ZENGİN ÖDEV KARTLARI LİSTESİ
                  if (filtered.isEmpty && !_isLoading)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(28),
                      decoration: BoxDecoration(
                        color: AppColors.card(context),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.border(context)),
                      ),
                      child: Column(
                        children: [
                          Icon(Icons.assignment_turned_in_outlined, size: 42, color: AppColors.subtext(context)),
                          const SizedBox(height: 10),
                          Text('Bu filtrede kayıtlı ödev bulunamadı.', style: TextStyle(color: AppColors.subtext(context))),
                        ],
                      ),
                    )
                  else
                    ...filtered.map((hw) => _buildHomeworkCard(context, hw, isTeacher)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryBox(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required String label,
    required String value,
    required String sub,
    bool isHighlighted = false,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isHighlighted ? AppColors.statusError.withAlpha(18) : AppColors.card(context),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: isHighlighted ? AppColors.statusError.withAlpha(60) : AppColors.border(context)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: iconColor),
                const SizedBox(width: 4),
                Expanded(child: Text(label, style: TextStyle(fontSize: 11, color: isHighlighted ? AppColors.statusError : AppColors.subtext(context)), maxLines: 1, overflow: TextOverflow.ellipsis)),
              ],
            ),
            const SizedBox(height: 10),
            Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: isHighlighted ? AppColors.statusError : AppColors.text(context))),
            const SizedBox(height: 4),
            Text(sub, style: TextStyle(fontSize: 10, color: AppColors.subtext(context))),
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
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : AppColors.card(context),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: isSelected ? AppColors.primary : AppColors.border(context)),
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

  Widget _buildHomeworkCard(BuildContext context, Map<String, dynamic> hw, bool isTeacher) {
    final id = int.tryParse(hw['id']?.toString() ?? '');
    final hwKey = (hw['id'] ?? hw['title'] ?? '').toString();
    final isCompletedByStudent = _completedHomeworkIds.contains(hwKey);
    final classroomName = (hw['classroomName'] ?? 'SINIF').toString().toUpperCase();
    final lessonName = (hw['lessonName'] ?? 'DERS').toString().toUpperCase();
    final dueDate = DateTime.tryParse(hw['dueDate']?.toString() ?? '');
    final dueStr = hw['dueDate']?.toString().split('T').first ?? 'Belirtilmedi';
    final daysRemaining = dueDate != null ? dueDate.difference(DateTime.now()).inDays : 0;
    final isDone = isCompletedByStudent || daysRemaining < 0;
    final badgeText = isCompletedByStudent
        ? '✓ Tamamlandı'
        : (daysRemaining >= 0 ? '$dueStr ($daysRemaining Gün)' : 'Süresi Doldu ($dueStr)');

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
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
              Expanded(
                child: Text(
                  '$classroomName • $lessonName',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.primary, letterSpacing: 0.4),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: AppColors.subtle(context), borderRadius: BorderRadius.circular(12)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.access_time_rounded, size: 12, color: AppColors.text(context)),
                    const SizedBox(width: 4),
                    Text(badgeText, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            hw['title']?.toString() ?? 'Ödev Başlığı',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.text(context)),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              CircleAvatar(
                radius: 11,
                backgroundColor: AppColors.subtle(context),
                child: Icon(Icons.person, size: 13, color: AppColors.subtext(context)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${hw['teacherName'] ?? 'Akademisyen'} • ${hw['description'] ?? 'Kurumsal Ödev'}',
                  style: TextStyle(fontSize: 12, color: AppColors.subtext(context)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Teslim Durumu:', style: TextStyle(fontSize: 11, color: AppColors.subtext(context))),
              Text(
                isDone ? 'Tamamlandı' : 'Aktif Süreçte',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: isDone ? AppColors.statusSuccess : AppColors.text(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: isDone ? 1.0 : 0.75,
              minHeight: 6,
              backgroundColor: AppColors.subtle(context),
              color: isDone ? AppColors.statusSuccess : AppColors.primary,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    isDone ? Icons.check_circle_outline_rounded : Icons.info_outline_rounded,
                    size: 14,
                    color: isDone ? AppColors.statusSuccess : AppColors.statusWarning,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    isCompletedByStudent
                        ? 'Öğrenci tarafından tamamlandı'
                        : (daysRemaining >= 0 ? 'Teslim bekliyor' : 'Dönem ödevi arşivlendi'),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: isDone ? AppColors.statusSuccess : AppColors.statusWarning,
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  if (isTeacher && id != null)
                    IconButton(
                      tooltip: 'Ödevi Sil',
                      icon: const Icon(Icons.delete_outline, color: AppColors.statusError, size: 20),
                      onPressed: () async {
                        final ok = await ref.read(assignmentRepositoryProvider).deleteHomework(id);
                        if (ok) _loadData();
                      },
                    ),
                  ElevatedButton(
                    onPressed: () {
                      showModalBottomSheet(
                        context: context,
                        backgroundColor: AppColors.card(context),
                        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
                        builder: (ctx) => Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Center(
                                child: Container(
                                  width: 40,
                                  height: 4,
                                  decoration: BoxDecoration(color: AppColors.border(ctx), borderRadius: BorderRadius.circular(2)),
                                ),
                              ),
                              const SizedBox(height: 16),
                              Text(hw['title']?.toString() ?? 'Ödev Detayı', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.text(ctx))),
                              const SizedBox(height: 6),
                              Text('$classroomName • $lessonName • Son Teslim: $dueStr', style: TextStyle(fontSize: 12, color: AppColors.subtext(ctx))),
                              Divider(height: 24, color: AppColors.border(ctx)),
                              Text(
                                hw['description']?.toString().isNotEmpty == true
                                    ? hw['description'].toString()
                                    : 'Bu ödev için ek açıklama girilmemiş.',
                                style: TextStyle(fontSize: 14, color: AppColors.text(ctx), height: 1.4),
                              ),
                              const SizedBox(height: 22),
                              if (!isTeacher)
                                SizedBox(
                                  width: double.infinity,
                                  child: ElevatedButton.icon(
                                    onPressed: () {
                                      setState(() {
                                        if (isCompletedByStudent) {
                                          _completedHomeworkIds.remove(hwKey);
                                        } else {
                                          _completedHomeworkIds.add(hwKey);
                                        }
                                      });
                                      Navigator.pop(ctx);
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            isCompletedByStudent
                                                ? '"${hw['title'] ?? 'Ödev'}" tekrar aktif ödevlere alındı.'
                                                : '"${hw['title'] ?? 'Ödev'}" tamamlandı olarak işaretlendi!',
                                          ),
                                          backgroundColor: isCompletedByStudent ? AppColors.interactiveBlue : AppColors.statusSuccess,
                                        ),
                                      );
                                    },
                                    icon: Icon(
                                      isCompletedByStudent ? Icons.replay_rounded : Icons.check_circle_rounded,
                                      color: Colors.white,
                                      size: 18,
                                    ),
                                    label: Text(
                                      isCompletedByStudent ? 'Aktif Ödevlere Geri Al' : 'Ödevi Tamamladım Olarak İşaretle',
                                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: isCompletedByStudent ? AppColors.interactiveBlue : AppColors.statusSuccess,
                                      padding: const EdgeInsets.symmetric(vertical: 14),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 10),
                            ],
                          ),
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isCompletedByStudent ? AppColors.statusSuccess : AppColors.primary,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          isCompletedByStudent ? 'Tamamlandı' : 'Detayı İncele',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                        const SizedBox(width: 4),
                        Icon(isCompletedByStudent ? Icons.check : Icons.arrow_forward, size: 14, color: Colors.white),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
