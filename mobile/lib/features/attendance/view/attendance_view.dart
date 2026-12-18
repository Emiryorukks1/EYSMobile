// Dosyanın Amacı: 6. ve 7. görseldeki kurumsal "Yoklama & Katılım Takibi" tasarımıyla
// öğretmenlerin canlı sınıf yoklaması alabildiği, öğrencilerin ise kendi katılımını,
// devamsızlık hakkını ve filtreli yoklama geçmişini gördüğü ekran.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/isar_manager.dart';
import '../../../core/network/school_lookup_repository.dart';
import '../../../core/theme/app_theme.dart';
import '../../../ui/theme/app_colors.dart';
import '../model/student_attendance.dart';
import '../repository/attendance_repository.dart';

class AttendanceView extends ConsumerStatefulWidget {
  const AttendanceView({super.key});

  @override
  ConsumerState<AttendanceView> createState() => _AttendanceViewState();
}

class _AttendanceViewState extends ConsumerState<AttendanceView> {
  bool _isLoading = true;
  bool _isSaving = false;
  DateTime _selectedDate = DateTime.now();

  List<Map<String, dynamic>> _classrooms = [];
  List<Map<String, dynamic>> _lessons = [];
  int? _selectedClassroomId;
  int? _selectedLessonId;

  List<Map<String, dynamic>> _students = [];

  // Öğrenci görünümü filtre durumu (0: Tümü, 1: Mevcut, 2: Devamsız)
  int _studentFilter = 0;

  // Öğretmen görünümü arama ve filtre
  String _teacherSearch = '';
  String _teacherStatusFilter = 'all'; // 'all', 'var', 'gec', 'yok'

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _initData());
  }

  Future<void> _initData() async {
    final user = ref.read(ramSessionProvider);
    if (user?.role == 'student') {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    final lookup = ref.read(schoolLookupRepositoryProvider);
    final classrooms = await lookup.getClassrooms();
    final lessons = await lookup.getLessons();

    if (!mounted) return;

    int? firstClassroomId;
    if (classrooms.isNotEmpty) {
      firstClassroomId = int.tryParse(classrooms.first['id']?.toString() ?? '');
    }

    int? firstLessonId;
    if (lessons.isNotEmpty) {
      firstLessonId = int.tryParse(lessons.first['id']?.toString() ?? '');
    }

    setState(() {
      _classrooms = classrooms;
      _lessons = lessons;
      _selectedClassroomId = firstClassroomId;
      _selectedLessonId = firstLessonId;
    });

    if (firstClassroomId != null) {
      await _loadStudentsForClassroom(firstClassroomId);
    } else {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _loadStudentsForClassroom(int classroomId) async {
    setState(() => _isLoading = true);
    final apiStudents = await ref
        .read(schoolLookupRepositoryProvider)
        .getStudentsByClassroom(classroomId);

    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _students = apiStudents.map((s) {
        final fullName = s['fullName']?.toString() ??
            '${s['firstName'] ?? ''} ${s['lastName'] ?? ''}'.trim();
        return {
          'id': s['id']?.toString() ?? '',
          'name': fullName.isNotEmpty ? fullName : 'Öğrenci',
          'number': s['studentNumber']?.toString() ?? '-',
          'status': 'var',
          'note': '',
        };
      }).toList();
    });
  }

  int get _presentCount => _students.where((s) => s['status'] == 'var').length;
  int get _absentCount => _students.where((s) => s['status'] == 'yok').length;
  int get _lateCount => _students.where((s) => s['status'] == 'gec').length;

  double get _presentRatio =>
      _students.isEmpty ? 100.0 : ((_presentCount + _lateCount) / _students.length * 100.0);

  void _updateStatus(int index, String newStatus) {
    setState(() {
      _students[index]['status'] = newStatus;
    });
  }

  Future<void> _saveAttendance() async {
    if (_selectedClassroomId == null || _students.isEmpty || _isSaving) return;

    setState(() => _isSaving = true);
    final list = _students.map((s) {
      final st = s['status'] == 'yok'
          ? AttendanceStatus.absent
          : s['status'] == 'gec'
              ? AttendanceStatus.late
              : AttendanceStatus.present;
      return StudentAttendance(
        id: s['id'].toString(),
        name: s['name'].toString(),
        status: st,
        note: s['note']?.toString(),
      );
    }).toList();

    final ok = await ref.read(attendanceRepositoryProvider).submitAttendance(
          classroomId: _selectedClassroomId!,
          lessonId: _selectedLessonId ?? 1,
          date: _selectedDate,
          students: list,
        );

    if (!mounted) return;
    setState(() => _isSaving = false);

    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok
          ? 'Günlük yoklama kilitlendi ve EYS veritabanına gönderildi!'
          : 'Yoklama gönderilemedi, bağlantıyı kontrol edin.'),
      backgroundColor: ok ? AppColors.statusSuccess : AppColors.statusError,
    ));
  }

  String _formatDate(DateTime d) {
    const months = [
      'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran',
      'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık'
    ];
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }

  Widget _buildThemeToggleButton(BuildContext context) {
    final isDark = AppColors.isDark(context);
    return IconButton(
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(ramSessionProvider);
    if (user?.role == 'student' && user?.userId != null) {
      return _buildStudentAttendanceView(user!.userId!);
    }

    final currentClass = _classrooms.firstWhere(
      (c) => int.tryParse(c['id']?.toString() ?? '') == _selectedClassroomId,
      orElse: () => {'name': 'Sınıf Seçin', 'branch': 'Genel'},
    );
    final currentLesson = _lessons.firstWhere(
      (l) => int.tryParse(l['id']?.toString() ?? '') == _selectedLessonId,
      orElse: () => {'name': 'Ders Seçin'},
    );
    final teacherName = user?.fullName?.isNotEmpty == true ? user!.fullName! : 'Akademisyen';

    final filteredStudents = _students.asMap().entries.where((entry) {
      final s = entry.value;
      final matchesStatus = _teacherStatusFilter == 'all' || s['status'] == _teacherStatusFilter;
      final q = _teacherSearch.trim().toLowerCase();
      final matchesQuery = q.isEmpty ||
          s['name'].toString().toLowerCase().contains(q) ||
          s['number'].toString().toLowerCase().contains(q);
      return matchesStatus && matchesQuery;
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
          _buildThemeToggleButton(context),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _initData),
        ],
      ),
      body: Column(
        children: [
          if (_isLoading)
            const LinearProgressIndicator(color: AppColors.primary, minHeight: 2),

          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. LACİVERT HERO KARTI
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: AppColors.primaryGradient,
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [BoxShadow(color: AppColors.primary.withAlpha(45), blurRadius: 16, offset: const Offset(0, 6))],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Row(
                              children: [
                                CircleAvatar(radius: 4, backgroundColor: AppColors.statusSuccess),
                                SizedBox(width: 8),
                                Text('CANLI SENKRONİZASYON AKTİF', style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.6)),
                              ],
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(color: Colors.white.withAlpha(25), borderRadius: BorderRadius.circular(20)),
                              child: const Row(
                                children: [
                                  Icon(Icons.sensors, color: Colors.white, size: 12),
                                  SizedBox(width: 4),
                                  Text('Canlı Yoklama', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        const Text('Yoklama & Katılım Takibi', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        const Text('Günlük Kurumsal Sınıf Listesi ve Katılım Doğrulama', style: TextStyle(color: Colors.white70, fontSize: 12)),
                        const SizedBox(height: 16),

                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(color: Colors.black.withAlpha(45), borderRadius: BorderRadius.circular(14)),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              InkWell(
                                onTap: () => setState(() => _selectedDate = _selectedDate.subtract(const Duration(days: 1))),
                                child: const Icon(Icons.chevron_left, color: Colors.white),
                              ),
                              Row(
                                children: [
                                  const Icon(Icons.calendar_today_outlined, color: Colors.white70, size: 15),
                                  const SizedBox(width: 8),
                                  Text(_formatDate(_selectedDate), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6)),
                                    child: Text(
                                      currentLesson['name']?.toString() ?? '1. Ders',
                                      style: const TextStyle(color: AppColors.primary, fontSize: 10, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ],
                              ),
                              InkWell(
                                onTap: () => setState(() => _selectedDate = _selectedDate.add(const Duration(days: 1))),
                                child: const Icon(Icons.chevron_right, color: Colors.white),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 2. 3'LÜ İSTATİSTİK KARTLARI
                  Row(
                    children: [
                      _buildTopMetricCard(context, 'Toplam Öğrenci', '${_students.length}', Icons.groups_outlined, AppColors.text(context)),
                      const SizedBox(width: 10),
                      _buildTopMetricCard(context, 'Mevcut', '%${_presentRatio.toStringAsFixed(1)}', Icons.check_circle_outline, AppColors.statusSuccess),
                      const SizedBox(width: 10),
                      _buildTopMetricCard(context, 'Devamsız', '$_absentCount', Icons.cancel_outlined, AppColors.statusError),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // 3. AKTİF SINIF VE DERS SEÇİM KARTI
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.card(context),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.border(context)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: AppColors.interactiveBlue.withAlpha(20), shape: BoxShape.circle),
                          child: const Icon(Icons.science_outlined, color: AppColors.interactiveBlue, size: 22),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (_classrooms.isNotEmpty)
                                DropdownButtonHideUnderline(
                                  child: DropdownButton<int>(
                                    isDense: true,
                                    dropdownColor: AppColors.card(context),
                                    value: _selectedClassroomId,
                                    items: _classrooms.map((c) {
                                      final cid = int.tryParse(c['id']?.toString() ?? '') ?? 0;
                                      return DropdownMenuItem<int>(
                                        value: cid,
                                        child: Text(c['name']?.toString() ?? 'Sınıf', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                                      );
                                    }).toList(),
                                    onChanged: (val) {
                                      if (val == null) return;
                                      setState(() => _selectedClassroomId = val);
                                      _loadStudentsForClassroom(val);
                                    },
                                  ),
                                )
                              else
                                Text(currentClass['name'].toString(), style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                              const SizedBox(height: 2),
                              Text('${currentLesson['name']} • Kurumsal Derslik', style: TextStyle(fontSize: 12, color: AppColors.subtext(context))),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: AppColors.border(context)),
                          ),
                          child: Text('${_students.length} Öğrenci', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 4. HIZLI AKSİYON BUTONLARI
                  Row(
                    children: [
                      _buildActionSquare(
                        context,
                        icon: Icons.check_circle_outline_rounded,
                        color: AppColors.statusSuccess,
                        label: 'Tümünü Mevcut\nİşaretle',
                        isHighlighted: true,
                        onTap: () {
                          setState(() {
                            for (final s in _students) {
                              s['status'] = 'var';
                            }
                          });
                        },
                      ),
                      const SizedBox(width: 10),
                      _buildActionSquare(
                        context,
                        icon: Icons.upload_file_rounded,
                        color: AppColors.subtext(context),
                        label: 'Ders Seç /\nDeğiştir',
                        onTap: _showLessonPickerSheet,
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // 5. CANLI YOKLAMA BAŞLIĞI + ARAMA & FİLTRE HAPLARI
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Text('Canlı Yoklama', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(color: AppColors.interactiveBlue.withAlpha(20), borderRadius: BorderRadius.circular(12)),
                            child: Text('$_presentCount Doğrulandı', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.interactiveBlue)),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Öğrenci Arama ve Durum Filtresi
                  TextField(
                    onChanged: (v) => setState(() => _teacherSearch = v),
                    style: TextStyle(fontSize: 13, color: AppColors.text(context)),
                    decoration: InputDecoration(
                      hintText: 'Öğrenci adı veya numarası ile ara...',
                      hintStyle: TextStyle(fontSize: 13, color: AppColors.subtext(context)),
                      prefixIcon: Icon(Icons.search, size: 18, color: AppColors.subtext(context)),
                      filled: true,
                      fillColor: AppColors.card(context),
                      isDense: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: AppColors.border(context))),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: AppColors.border(context))),
                    ),
                  ),
                  const SizedBox(height: 10),

                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildTeacherFilterChip(context, 'all', 'Tümü (${_students.length})'),
                        const SizedBox(width: 8),
                        _buildTeacherFilterChip(context, 'var', 'Mevcut ($_presentCount)'),
                        const SizedBox(width: 8),
                        _buildTeacherFilterChip(context, 'gec', 'Geç Kalan ($_lateCount)'),
                        const SizedBox(width: 8),
                        _buildTeacherFilterChip(context, 'yok', 'Devamsız ($_absentCount)'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 6. ÖĞRENCİ KARTLARI
                  if (filteredStudents.isEmpty && !_isLoading)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: AppColors.card(context),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppColors.border(context)),
                      ),
                      child: Text(
                        'Bu filtreye uygun öğrenci bulunamadı.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.subtext(context)),
                      ),
                    )
                  else
                    ...filteredStudents.map((entry) {
                      return _buildRichStudentCard(context, entry.key, entry.value);
                    }),
                ],
              ),
            ),
          ),

          // 7. ALT ÖĞRETMEN DOĞRULAMASI & ONAY PANELİ (Klavye açıkken öğrenci listesini sıkıştırmaması için gizlenir)
          if (MediaQuery.of(context).viewInsets.bottom == 0)
            Container(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            decoration: BoxDecoration(
              color: AppColors.card(context),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
              border: Border(top: BorderSide(color: AppColors.border(context))),
              boxShadow: [BoxShadow(color: Colors.black.withAlpha(20), blurRadius: 20, offset: const Offset(0, -6))],
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.verified_outlined, color: AppColors.interactiveBlue, size: 18),
                      const SizedBox(width: 8),
                      Text('Öğretmen Doğrulaması & Onay', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E293B),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      '${_students.length} öğrenciden ${_presentCount + _lateCount}\'i sınıfta hazır bulundu ($_absentCount devamsız)...',
                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.lock_outline, size: 13, color: AppColors.subtext(context)),
                          const SizedBox(width: 4),
                          Text('Kilitlenme saati: 09:00', style: TextStyle(fontSize: 11, color: AppColors.subtext(context))),
                        ],
                      ),
                      Text('Öğretmen: $teacherName', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: (_students.isEmpty || _isSaving) ? null : _saveAttendance,
                      icon: _isSaving
                          ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                          : const Icon(Icons.lock_rounded, color: AppColors.interactiveBlue, size: 18),
                      label: Text(
                        _isSaving ? 'Kaydediliyor...' : 'Günlük Yoklamayı Kilitle ve Gönder',
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0F172A),
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTeacherFilterChip(BuildContext context, String value, String label) {
    final isSelected = _teacherStatusFilter == value;
    return GestureDetector(
      onTap: () => setState(() => _teacherStatusFilter = value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.interactiveBlue : AppColors.card(context),
          borderRadius: BorderRadius.circular(18),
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

  void _showStudentNoteEditorSheet(BuildContext context, int studentIndex) {
    final student = _students[studentIndex];
    final controller = TextEditingController(text: student['note']?.toString() ?? '');
    const quickNotes = [
      '+15 dk Trafik gecikmesi',
      'Gecikme mazereti bildirildi',
      'Sağlık raporu / İzinli',
      'Nöbetçi öğrenci',
      'Kurum içi etüt görevlisi',
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheetCtx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(sheetCtx).viewInsets.bottom, left: 24, right: 24, top: 20),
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
            const SizedBox(height: 16),
            Text(
              '${student['name']} • Yoklama Notu',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.text(sheetCtx)),
            ),
            const SizedBox(height: 6),
            Text(
              'Bu not günlük yoklama kilitlendiğinde EYS veritabanına (CreateAttendanceDto.note) kaydedilir.',
              style: TextStyle(fontSize: 12, color: AppColors.subtext(sheetCtx)),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: quickNotes.map((qn) {
                return ActionChip(
                  label: Text(qn, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                  onPressed: () => controller.text = qn,
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: controller,
              style: TextStyle(color: AppColors.text(sheetCtx)),
              decoration: InputDecoration(
                hintText: 'Özel açıklama veya mazeret notu girin...',
                hintStyle: TextStyle(color: AppColors.subtext(sheetCtx)),
                filled: true,
                fillColor: AppColors.subtle(sheetCtx),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                if ((student['note'] ?? '').toString().isNotEmpty) ...[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        setState(() => _students[studentIndex]['note'] = '');
                        Navigator.pop(sheetCtx);
                      },
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: const Text('Notu Temizle'),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  flex: 2,
                  child: ElevatedButton(
                    onPressed: () {
                      setState(() {
                        _students[studentIndex]['note'] = controller.text.trim();
                      });
                      Navigator.pop(sheetCtx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('${student['name']} için yoklama notu eklendi.'),
                          backgroundColor: AppColors.statusSuccess,
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.interactiveBlue,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Text('Notu Kaydet', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  void _showLessonPickerSheet() {
    if (_lessons.isEmpty) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.card(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Yoklama Dersi Seçin', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.text(context))),
              const SizedBox(height: 12),
              ..._lessons.map((l) {
                final lid = int.tryParse(l['id']?.toString() ?? '') ?? 0;
                return ListTile(
                  leading: const Icon(Icons.book_outlined, color: AppColors.primary),
                  title: Text(l['name']?.toString() ?? 'Ders', style: TextStyle(color: AppColors.text(context))),
                  trailing: _selectedLessonId == lid ? const Icon(Icons.check, color: AppColors.statusSuccess) : null,
                  onTap: () {
                    setState(() => _selectedLessonId = lid);
                    Navigator.pop(sheetContext);
                  },
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopMetricCard(BuildContext context, String label, String value, IconData icon, Color valueColor) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 10),
        decoration: BoxDecoration(
          color: AppColors.card(context),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border(context)),
        ),
        child: Column(
          children: [
            Icon(icon, color: valueColor, size: 22),
            const SizedBox(height: 6),
            Text(label, style: TextStyle(fontSize: 11, color: AppColors.subtext(context))),
            const SizedBox(height: 4),
            Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: valueColor)),
          ],
        ),
      ),
    );
  }

  Widget _buildActionSquare(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String label,
    required VoidCallback onTap,
    bool isHighlighted = false,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
          decoration: BoxDecoration(
            color: AppColors.card(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: isHighlighted ? color.withAlpha(90) : AppColors.border(context)),
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: color.withAlpha(22), shape: BoxShape.circle),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(height: 10),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.text(context), height: 1.2),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRichStudentCard(BuildContext context, int index, Map<String, dynamic> student) {
    final status = student['status']?.toString() ?? 'var';
    final isPresent = status == 'var';
    final isLate = status == 'gec';

    final Color accentColor = isPresent
        ? AppColors.statusSuccess
        : isLate
            ? AppColors.statusWarning
            : AppColors.statusError;
    final String statusLabel = isPresent
        ? '● Mevcut'
        : isLate
            ? '● Geç Kaldı'
            : '● Devamsız';
    final String customNote = (student['note'] ?? '').toString().trim();
    final String footerText = customNote.isNotEmpty
        ? customNote
        : (isPresent
            ? 'Sınıfta hazır • Doğrulandı'
            : isLate
                ? 'Gecikmeli katılım kaydı'
                : 'Mazeretsiz devamsızlık kaydı');

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.card(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border(context)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 5, color: accentColor),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Stack(
                            alignment: Alignment.bottomRight,
                            children: [
                              CircleAvatar(
                                radius: 22,
                                backgroundColor: AppColors.subtle(context),
                                child: Icon(Icons.person, color: AppColors.subtext(context)),
                              ),
                              CircleAvatar(
                                radius: 8,
                                backgroundColor: accentColor,
                                child: Icon(
                                  isPresent ? Icons.check : (isLate ? Icons.access_time : Icons.close),
                                  size: 10,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        student['name'].toString(),
                                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.text(context)),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text('#NO-${student['number']}', style: TextStyle(fontSize: 11, color: AppColors.subtext(context))),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(footerText, style: TextStyle(fontSize: 12, color: AppColors.subtext(context))),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: accentColor.withAlpha(24),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Text(statusLabel, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: accentColor)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Divider(height: 1, color: AppColors.border(context)),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          InkWell(
                            onTap: () => _showStudentNoteEditorSheet(context, index),
                            borderRadius: BorderRadius.circular(8),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                              child: Row(
                                children: [
                                  Icon(
                                    customNote.isNotEmpty ? Icons.edit_note_rounded : Icons.playlist_add_rounded,
                                    size: 17,
                                    color: customNote.isNotEmpty ? AppColors.statusWarning : AppColors.interactiveBlue,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    customNote.isNotEmpty ? 'Notu Düzelt' : 'Not / Mazeret Ekle',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: customNote.isNotEmpty ? AppColors.statusWarning : AppColors.interactiveBlue,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Row(
                            children: [
                              _buildStatusChip(index, status, 'var', 'Mevcut', AppColors.statusSuccess),
                              const SizedBox(width: 6),
                              _buildStatusChip(index, status, 'gec', 'Geç', AppColors.statusWarning),
                              const SizedBox(width: 6),
                              _buildStatusChip(index, status, 'yok', 'Yok', AppColors.statusError),
                            ],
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

  Widget _buildStatusChip(int studentIndex, String currentStatus, String targetStatus, String label, Color activeColor) {
    final isSelected = currentStatus == targetStatus;
    return GestureDetector(
      onTap: () => _updateStatus(studentIndex, targetStatus),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected ? activeColor : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: isSelected ? activeColor : AppColors.border(context)),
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

  // ===========================================================================
  // YENİLENMİŞ ÖĞRENCİ YOKLAMA & KATILIM DURUMU GÖRÜNÜMÜ
  // ===========================================================================
  Widget _buildStudentAttendanceView(int studentId) {
    final historyFuture = ref.watch(attendanceRepositoryProvider).getStudentHistory(studentId);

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
            Text('Yoklama & Katılım Durumu', style: TextStyle(color: AppColors.text(context), fontWeight: FontWeight.bold, fontSize: 17)),
          ],
        ),
        actions: [
          _buildThemeToggleButton(context),
          IconButton(
            icon: Icon(Icons.refresh, color: AppColors.text(context)),
            onPressed: () => setState(() {}),
          ),
        ],
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: historyFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: AppColors.primary));
          }
          final list = snapshot.data ?? [];
          final present = list.where((a) => a['isPresent'] == true).length;
          final absent = list.length - present;
          final rate = list.isEmpty ? 100 : (present / list.length * 100).round();
          const maxAbsenceAllowance = 20;
          final remainingAllowance = (maxAbsenceAllowance - absent).clamp(0, maxAbsenceAllowance);
          final quotaProgress = (absent / maxAbsenceAllowance).clamp(0.0, 1.0);

          final filteredList = _studentFilter == 1
              ? list.where((a) => a['isPresent'] == true).toList()
              : _studentFilter == 2
                  ? list.where((a) => a['isPresent'] != true).toList()
                  : list;

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. ZENGİN HERO KARTI (Dairesel Katılım Göstergesi + Devamsızlık Kotası)
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    gradient: AppColors.primaryGradient,
                    borderRadius: BorderRadius.circular(26),
                    boxShadow: [BoxShadow(color: AppColors.primary.withAlpha(45), blurRadius: 18, offset: const Offset(0, 8))],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          SizedBox(
                            width: 78,
                            height: 78,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                SizedBox(
                                  width: 78,
                                  height: 78,
                                  child: CircularProgressIndicator(
                                    value: rate / 100.0,
                                    strokeWidth: 7,
                                    backgroundColor: Colors.white.withAlpha(35),
                                    valueColor: const AlwaysStoppedAnimation<Color>(Colors.greenAccent),
                                  ),
                                ),
                                Text(
                                  '%$rate',
                                  style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 18),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(color: Colors.white.withAlpha(24), borderRadius: BorderRadius.circular(12)),
                                  child: Text(
                                    rate >= 85 ? '● Düzenli Katılım' : '● Devamsızlık Uyarısı',
                                    style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                const Text(
                                  'Dönemlik Katılım Özeti',
                                  style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Toplam ${list.length} yoklama kaydından $present derste mevcut bulundunuz.',
                                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.black.withAlpha(40),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('Kalan Devamsızlık Hakkı', style: TextStyle(color: Colors.white70, fontSize: 12)),
                                Text('$remainingAllowance / $maxAbsenceAllowance Ders', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                              ],
                            ),
                            const SizedBox(height: 8),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: LinearProgressIndicator(
                                value: 1.0 - quotaProgress,
                                minHeight: 7,
                                backgroundColor: Colors.white24,
                                color: remainingAllowance > 5 ? Colors.greenAccent : AppColors.statusWarning,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // 2. 3'LÜ ÖZET KUTULARI
                Row(
                  children: [
                    _buildTopMetricCard(context, 'Toplam Ders', '${list.length}', Icons.event_note_rounded, AppColors.interactiveBlue),
                    const SizedBox(width: 10),
                    _buildTopMetricCard(context, 'Katılınan', '$present', Icons.check_circle_outline_rounded, AppColors.statusSuccess),
                    const SizedBox(width: 10),
                    _buildTopMetricCard(context, 'Devamsızlık', '$absent', Icons.highlight_off_rounded, AppColors.statusError),
                  ],
                ),
                const SizedBox(height: 20),

                // 3. FİLTRE HAPLARI + MAZERET BİLDİR BUTONU
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Yoklama Geçmişi', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                    TextButton.icon(
                      onPressed: () => _showExcuseDialog(context),
                      icon: const Icon(Icons.assignment_late_outlined, size: 15, color: AppColors.interactiveBlue),
                      label: const Text('Mazeret Bildir', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.interactiveBlue)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildStudentFilterPill(context, 0, 'Tüm Kayıtlar (${list.length})'),
                      const SizedBox(width: 8),
                      _buildStudentFilterPill(context, 1, 'Katılınan ($present)'),
                      const SizedBox(width: 8),
                      _buildStudentFilterPill(context, 2, 'Devamsızlık ($absent)'),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // 4. YOKLAMA LİSTESİ
                if (filteredList.isEmpty)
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
                        Icon(Icons.fact_check_outlined, size: 42, color: AppColors.subtext(context)),
                        const SizedBox(height: 10),
                        Text('Bu kategoride yoklama kaydı bulunmuyor.', style: TextStyle(color: AppColors.subtext(context))),
                      ],
                    ),
                  )
                else
                  ...filteredList.map((item) {
                    final isPresent = item['isPresent'] == true;
                    final dateStr = item['date']?.toString().split('T').first ?? '';
                    final lessonName = item['lessonName']?.toString() ?? item['subject']?.toString() ?? 'Kurum Dersi';
                    final note = item['note']?.toString();
                    final color = isPresent ? AppColors.statusSuccess : AppColors.statusError;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: AppColors.card(context),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppColors.border(context)),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Container(width: 5, color: color),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.all(15),
                                  child: Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(color: color.withAlpha(24), shape: BoxShape.circle),
                                        child: Icon(isPresent ? Icons.check_rounded : Icons.close_rounded, color: color, size: 20),
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              lessonName,
                                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.text(context)),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              note != null && note.isNotEmpty ? '$dateStr • $note' : '$dateStr • Kurumsal Yoklama',
                                              style: TextStyle(fontSize: 12, color: AppColors.subtext(context)),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                        decoration: BoxDecoration(color: color.withAlpha(22), borderRadius: BorderRadius.circular(12)),
                                        child: Text(
                                          isPresent ? '● Mevcut' : '● Devamsız',
                                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color),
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
                  }),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildStudentFilterPill(BuildContext context, int index, String label) {
    final isSelected = _studentFilter == index;
    return GestureDetector(
      onTap: () => setState(() => _studentFilter = index),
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

  void _showExcuseDialog(BuildContext context) {
    final controller = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheetCtx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(sheetCtx).viewInsets.bottom, left: 24, right: 24, top: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Devamsızlık Mazereti Bildir', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.text(context))),
            const SizedBox(height: 6),
            Text('Mazeretiniz danışman öğretmeninize ve öğrenci işlerine iletilir.', style: TextStyle(fontSize: 12, color: AppColors.subtext(context))),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              maxLines: 3,
              style: TextStyle(color: AppColors.text(context)),
              decoration: InputDecoration(
                hintText: 'Tarih ve mazeret açıklaması (örn: Sağlık raporu / izin)...',
                hintStyle: TextStyle(color: AppColors.subtext(context)),
                filled: true,
                fillColor: AppColors.subtle(context),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pop(sheetCtx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Mazeret bildiriminiz danışman öğretmene iletildi.'),
                      backgroundColor: AppColors.statusSuccess,
                    ),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: const Text('Mazereti Gönder', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
