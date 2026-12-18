// Dosyanın Amacı: Öğretmenin ve öğrencinin haftalık ders programını (/api/WeeklySchedules)
// ve birebir özel ders / etüt randevularını (/api/PrivateLessons) gördüğü;
// öğretmenin yeni ders saati veya birebir özel ders ekleyip silebildiği ekran.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/isar_manager.dart';
import '../../../core/network/school_lookup_repository.dart';
import '../../../core/theme/app_theme.dart';
import '../../../ui/theme/app_colors.dart';
import '../../assignments/repository/assignment_repository.dart';
import '../../exams/repository/exam_repository.dart';
import '../repository/schedule_repository.dart';

class TeacherScheduleView extends ConsumerStatefulWidget {
  const TeacherScheduleView({super.key});

  @override
  ConsumerState<TeacherScheduleView> createState() => _TeacherScheduleViewState();
}

class _TeacherScheduleViewState extends ConsumerState<TeacherScheduleView> {
  int _selectedModeTab = 0; // 0: Haftalık Program, 1: Etütler, 2: Akademik Ajanda
  int _selectedDayIndex = 0;
  bool _isLoading = true;

  final List<String> _days = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt'];
  final List<String> _fullDays = ['Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi'];

  final List<Map<String, dynamic>> _todaySchedule = [];
  List<Map<String, dynamic>> _privateLessons = [];
  List<Map<String, dynamic>> _classrooms = [];
  List<Map<String, dynamic>> _lessons = [];
  List<Map<String, dynamic>> _students = [];
  List<Map<String, dynamic>> _teachers = [];
  List<Map<String, dynamic>> _agendaEvents = [];

  DateTime _agendaFocusedMonth = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _agendaSelectedDay = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadAllData());
  }

  Future<void> _loadAllData() async {
    setState(() => _isLoading = true);
    final user = ref.read(ramSessionProvider);
    final isTeacher = user?.role == 'teacher';
    final uid = user?.userId;

    final scheduleRepo = ref.read(scheduleRepositoryProvider);
    final lookupRepo = ref.read(schoolLookupRepositoryProvider);
    final examRepo = ref.read(examRepositoryProvider);
    final hwRepo = ref.read(assignmentRepositoryProvider);

    final schedules = await scheduleRepo.getSchedules(
      teacherId: isTeacher ? uid : null,
    );
    final privates = uid == null
        ? <Map<String, dynamic>>[]
        : (isTeacher
            ? await scheduleRepo.getTeacherPrivateLessons(uid)
            : await scheduleRepo.getStudentPrivateLessons(uid));

    final exams = await examRepo.getExams();
    final homeworks = await hwRepo.getAllHomeworks();

    if (_lessons.isEmpty) {
      _lessons = await lookupRepo.getLessons();
    }
    if (isTeacher && _classrooms.isEmpty) {
      _classrooms = await lookupRepo.getClassrooms();
      _students = await lookupRepo.getAllStudents();
    }
    if (!isTeacher && _teachers.isEmpty) {
      _teachers = await lookupRepo.getTeachers();
    }

    // Ortak Akademik Ajanda olayları (Sınavlar + Ödevler + Etütler)
    final combinedAgenda = <Map<String, dynamic>>[];
    for (final e in exams) {
      final dt = DateTime.tryParse(e['examDate']?.toString() ?? '');
      if (dt != null) {
        combinedAgenda.add({
          'date': DateTime(dt.year, dt.month, dt.day),
          'type': 'exam',
          'typeLabel': 'Deneme Sınavı',
          'title': e['name']?.toString() ?? 'Deneme Sınavı',
          'subtitle': '${e['examType'] ?? 'TYT'} • ${dt.toIso8601String().split('T').first}',
          'color': AppColors.moduleExams,
          'icon': Icons.assignment_rounded,
        });
      }
    }
    for (final hw in homeworks) {
      final dt = DateTime.tryParse(hw['dueDate']?.toString() ?? '');
      if (dt != null) {
        combinedAgenda.add({
          'date': DateTime(dt.year, dt.month, dt.day),
          'type': 'homework',
          'typeLabel': 'Ödev Son Teslim',
          'title': hw['title']?.toString() ?? 'Ödev',
          'subtitle': '${hw['lessonName'] ?? 'Ders'} • Son Teslim: ${dt.toIso8601String().split('T').first}',
          'color': AppColors.interactiveBlue,
          'icon': Icons.menu_book_rounded,
        });
      }
    }
    for (final pl in privates) {
      final dt = DateTime.tryParse(pl['lessonDate']?.toString() ?? '');
      if (dt != null) {
        final hh = dt.hour.toString().padLeft(2, '0');
        final mm = dt.minute.toString().padLeft(2, '0');
        combinedAgenda.add({
          'date': DateTime(dt.year, dt.month, dt.day),
          'type': 'private',
          'typeLabel': 'Birebir Etüt',
          'title': '${pl['lessonName'] ?? 'Etüt'} • ${pl['description'] ?? 'Birebir Çalışma'}',
          'subtitle': isTeacher
              ? 'Öğrenci: ${pl['studentName'] ?? '-'} • $hh:$mm (${pl['durationMinutes'] ?? 45} dk)'
              : 'Akademisyen: ${pl['teacherName'] ?? '-'} • $hh:$mm (${pl['durationMinutes'] ?? 45} dk)',
          'color': AppColors.statusSuccess,
          'icon': Icons.person_pin_circle_rounded,
        });
      }
    }
    combinedAgenda.sort((a, b) => (a['date'] as DateTime).compareTo(b['date'] as DateTime));

    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _privateLessons = privates;
      _agendaEvents = combinedAgenda;
      _todaySchedule
        ..clear()
        ..addAll(schedules.asMap().entries.map((entry) {
          final idx = entry.key;
          final w = entry.value;
          final rawStart = w['startTime']?.toString() ?? '09:00';
          final rawEnd = w['endTime']?.toString() ?? '09:45';
          return {
            'id': int.tryParse((w['id'] ?? '').toString()),
            'time': rawStart.length >= 5 ? rawStart.substring(0, 5) : rawStart,
            'endTime': rawEnd.length >= 5 ? rawEnd.substring(0, 5) : rawEnd,
            'class': w['classroomName']?.toString() ?? 'Sınıf',
            'subject': w['subject']?.toString() ?? w['lessonName']?.toString() ?? 'Ders',
            'room': w['room']?.toString() ?? w['classroomName']?.toString() ?? 'Derslik',
            'teacherName': w['teacherName']?.toString() ?? '',
            'dayOfWeek': w['dayOfWeek']?.toString() ?? '',
            'status': idx == 0 ? 'active' : 'upcoming',
          };
        }));
    });
  }

  void _showAddScheduleSheet() {
    int? selectedClassroomId = _classrooms.isNotEmpty
        ? int.tryParse(_classrooms.first['id']?.toString() ?? '1')
        : 1;
    int? selectedLessonId = _lessons.isNotEmpty
        ? int.tryParse(_lessons.first['id']?.toString() ?? '1')
        : 1;
    int selectedDayNum = _selectedDayIndex + 1;
    final startController = TextEditingController(text: '09:00');
    final endController = TextEditingController(text: '09:45');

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
                Text('Haftalık Programa Ders Ekle', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.text(sheetCtx))),
                const SizedBox(height: 4),
                Text('Seçilen sınıfa canlı haftalık ders saati (POST /api/WeeklySchedules) ekler.', style: TextStyle(fontSize: 12, color: AppColors.subtext(sheetCtx))),
                const SizedBox(height: 16),

                if (_classrooms.isNotEmpty)
                  DropdownButtonFormField<int>(
                    value: selectedClassroomId,
                    dropdownColor: AppColors.card(sheetCtx),
                    decoration: const InputDecoration(labelText: 'Sınıf', border: OutlineInputBorder()),
                    items: _classrooms.map((c) {
                      final cid = int.tryParse(c['id']?.toString() ?? '1') ?? 1;
                      return DropdownMenuItem(value: cid, child: Text(c['name']?.toString() ?? 'Sınıf'));
                    }).toList(),
                    onChanged: (v) => setSheetState(() => selectedClassroomId = v),
                  ),
                const SizedBox(height: 12),

                if (_lessons.isNotEmpty)
                  DropdownButtonFormField<int>(
                    value: selectedLessonId,
                    dropdownColor: AppColors.card(sheetCtx),
                    decoration: const InputDecoration(labelText: 'Ders', border: OutlineInputBorder()),
                    items: _lessons.map((l) {
                      final lid = int.tryParse(l['id']?.toString() ?? '1') ?? 1;
                      return DropdownMenuItem(value: lid, child: Text(l['name']?.toString() ?? 'Ders'));
                    }).toList(),
                    onChanged: (v) => setSheetState(() => selectedLessonId = v),
                  ),
                const SizedBox(height: 12),

                DropdownButtonFormField<int>(
                  value: selectedDayNum,
                  dropdownColor: AppColors.card(sheetCtx),
                  decoration: const InputDecoration(labelText: 'Gün', border: OutlineInputBorder()),
                  items: List.generate(_fullDays.length, (i) {
                    return DropdownMenuItem(value: i + 1, child: Text(_fullDays[i]));
                  }),
                  onChanged: (v) {
                    if (v != null) setSheetState(() => selectedDayNum = v);
                  },
                ),
                const SizedBox(height: 12),

                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: startController,
                        decoration: const InputDecoration(labelText: 'Başlangıç (09:00)', border: OutlineInputBorder()),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: endController,
                        decoration: const InputDecoration(labelText: 'Bitiş (09:45)', border: OutlineInputBorder()),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      final teacherId = ref.read(ramSessionProvider)?.userId ?? 1;
                      final ok = await ref.read(scheduleRepositoryProvider).createSchedule(
                            classroomId: selectedClassroomId ?? 1,
                            dayOfWeek: selectedDayNum,
                            startTime: startController.text.trim(),
                            endTime: endController.text.trim(),
                            lessonId: selectedLessonId ?? 1,
                            teacherId: teacherId,
                          );
                      if (!mounted || !sheetCtx.mounted) return;
                      Navigator.pop(sheetCtx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(ok ? 'Ders saati haftalık programa eklendi!' : 'Ders saati eklenemedi.'),
                          backgroundColor: ok ? AppColors.statusSuccess : AppColors.statusError,
                        ),
                      );
                      if (ok) _loadAllData();
                    },
                    icon: const Icon(Icons.save_rounded, color: Colors.white, size: 18),
                    label: const Text('Programa Kaydet', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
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

  void _showAddPrivateLessonSheet() {
    int? selectedStudentId = _students.isNotEmpty
        ? int.tryParse(_students.first['id']?.toString() ?? '1')
        : 1;
    int? selectedLessonId = _lessons.isNotEmpty
        ? int.tryParse(_lessons.first['id']?.toString() ?? '1')
        : 1;
    int durationMins = 45;
    final descController = TextEditingController();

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
                Text('Birebir Özel Ders / Etüt Planla', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.text(sheetCtx))),
                const SizedBox(height: 4),
                Text('Seçilen öğrenciye birebir etüt randevusu (POST /api/PrivateLessons) oluşturur.', style: TextStyle(fontSize: 12, color: AppColors.subtext(sheetCtx))),
                const SizedBox(height: 16),

                if (_students.isNotEmpty)
                  DropdownButtonFormField<int>(
                    value: selectedStudentId,
                    dropdownColor: AppColors.card(sheetCtx),
                    decoration: const InputDecoration(labelText: 'Öğrenci Seçin', border: OutlineInputBorder()),
                    items: _students.map((s) {
                      final sid = int.tryParse(s['id']?.toString() ?? '1') ?? 1;
                      final fn = s['fullName']?.toString() ?? '${s['firstName'] ?? ''} ${s['lastName'] ?? ''}'.trim();
                      return DropdownMenuItem(value: sid, child: Text(fn.isNotEmpty ? fn : 'Öğrenci #$sid'));
                    }).toList(),
                    onChanged: (v) => setSheetState(() => selectedStudentId = v),
                  ),
                const SizedBox(height: 12),

                if (_lessons.isNotEmpty)
                  DropdownButtonFormField<int>(
                    value: selectedLessonId,
                    dropdownColor: AppColors.card(sheetCtx),
                    decoration: const InputDecoration(labelText: 'Ders', border: OutlineInputBorder()),
                    items: _lessons.map((l) {
                      final lid = int.tryParse(l['id']?.toString() ?? '1') ?? 1;
                      return DropdownMenuItem(value: lid, child: Text(l['name']?.toString() ?? 'Ders'));
                    }).toList(),
                    onChanged: (v) => setSheetState(() => selectedLessonId = v),
                  ),
                const SizedBox(height: 12),

                TextField(
                  controller: descController,
                  decoration: const InputDecoration(
                    labelText: 'Etüt Konusu / Not (Örn: AYT Türev Birebir Soru Çözümü)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),

                Row(
                  children: [
                    Text('Etüt Süresi:', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.text(sheetCtx))),
                    const SizedBox(width: 12),
                    ...[30, 45, 60].map((m) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text('$m dk'),
                            selected: durationMins == m,
                            onSelected: (_) => setSheetState(() => durationMins = m),
                          ),
                        )),
                  ],
                ),
                const SizedBox(height: 18),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      final teacherId = ref.read(ramSessionProvider)?.userId ?? 1;
                      final ok = await ref.read(scheduleRepositoryProvider).createPrivateLesson(
                            teacherId: teacherId,
                            studentId: selectedStudentId ?? 1,
                            lessonId: selectedLessonId ?? 1,
                            lessonDate: DateTime.now().add(const Duration(days: 1)),
                            durationMinutes: durationMins,
                            description: descController.text.trim().isNotEmpty
                                ? descController.text.trim()
                                : 'Birebir Akademik Etüt',
                          );
                      if (!mounted || !sheetCtx.mounted) return;
                      Navigator.pop(sheetCtx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(ok ? 'Birebir özel ders/etüt randevusu kaydedildi!' : 'Özel ders kaydedilemedi.'),
                          backgroundColor: ok ? AppColors.statusSuccess : AppColors.statusError,
                        ),
                      );
                      if (ok) _loadAllData();
                    },
                    icon: const Icon(Icons.event_available_rounded, color: Colors.white, size: 18),
                    label: const Text('Birebir Etüdü Planla', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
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

  void _showStudentRequestPrivateLessonSheet() {
    final user = ref.read(ramSessionProvider);
    final studentId = user?.userId;
    if (studentId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Hesabınız henüz bir öğrenci kaydına bağlı değil; etüt talebi için kurum yöneticisiyle görüşün.'),
          backgroundColor: AppColors.statusError,
        ),
      );
      return;
    }

    int? selectedTeacherId = _teachers.isNotEmpty
        ? int.tryParse(_teachers.first['id']?.toString() ?? '')
        : null;
    int? selectedLessonId = _lessons.isNotEmpty
        ? int.tryParse(_lessons.first['id']?.toString() ?? '')
        : null;
    DateTime selectedDate = DateTime.now().add(const Duration(days: 1));
    TimeOfDay selectedTime = const TimeOfDay(hour: 15, minute: 0);
    int durationMins = 45;
    final topicController = TextEditingController();
    bool isSubmitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final dateLabel = '${selectedDate.day.toString().padLeft(2, '0')}.${selectedDate.month.toString().padLeft(2, '0')}.${selectedDate.year}';
          final timeLabel = '${selectedTime.hour.toString().padLeft(2, '0')}:${selectedTime.minute.toString().padLeft(2, '0')}';

          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(sheetCtx).viewInsets.bottom, left: 24, right: 24, top: 20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: AppColors.border(sheetCtx), borderRadius: BorderRadius.circular(2)))),
                  const SizedBox(height: 16),
                  Text('Birebir Etüt / Soru Çözümü Talep Et', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.text(sheetCtx))),
                  const SizedBox(height: 4),
                  Text('Branş öğretmeni, ders ve tarih/saat seçerek etüt randevusu oluşturun.', style: TextStyle(fontSize: 12, color: AppColors.subtext(sheetCtx))),
                  const SizedBox(height: 16),

                  if (_teachers.isNotEmpty)
                    DropdownButtonFormField<int>(
                      value: selectedTeacherId,
                      dropdownColor: AppColors.card(sheetCtx),
                      decoration: const InputDecoration(labelText: 'Branş Öğretmeni', border: OutlineInputBorder()),
                      items: _teachers.map((t) {
                        final tid = int.tryParse(t['id']?.toString() ?? '') ?? 0;
                        final fn = t['fullName']?.toString() ?? '${t['firstName'] ?? ''} ${t['lastName'] ?? ''}'.trim();
                        final branch = t['branch']?.toString() ?? '';
                        final label = branch.isNotEmpty ? '$fn ($branch)' : (fn.isNotEmpty ? fn : 'Öğretmen #$tid');
                        return DropdownMenuItem(value: tid, child: Text(label, overflow: TextOverflow.ellipsis));
                      }).toList(),
                      onChanged: (v) => setSheetState(() => selectedTeacherId = v),
                    )
                  else
                    Text('Sistemde kayıtlı öğretmen bulunamadı.', style: TextStyle(fontSize: 12, color: AppColors.statusError)),
                  const SizedBox(height: 12),

                  if (_lessons.isNotEmpty)
                    DropdownButtonFormField<int>(
                      value: selectedLessonId,
                      dropdownColor: AppColors.card(sheetCtx),
                      decoration: const InputDecoration(labelText: 'Ders', border: OutlineInputBorder()),
                      items: _lessons.map((l) {
                        final lid = int.tryParse(l['id']?.toString() ?? '') ?? 0;
                        return DropdownMenuItem(value: lid, child: Text(l['name']?.toString() ?? 'Ders'));
                      }).toList(),
                      onChanged: (v) => setSheetState(() => selectedLessonId = v),
                    ),
                  const SizedBox(height: 12),

                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: sheetCtx,
                              initialDate: selectedDate,
                              firstDate: DateTime.now(),
                              lastDate: DateTime.now().add(const Duration(days: 60)),
                            );
                            if (picked != null) setSheetState(() => selectedDate = picked);
                          },
                          icon: const Icon(Icons.calendar_today_outlined, size: 16),
                          label: Text(dateLabel),
                          style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showTimePicker(
                              context: sheetCtx,
                              initialTime: selectedTime,
                            );
                            if (picked != null) setSheetState(() => selectedTime = picked);
                          },
                          icon: const Icon(Icons.access_time_rounded, size: 16),
                          label: Text(timeLabel),
                          style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  TextField(
                    controller: topicController,
                    decoration: const InputDecoration(
                      labelText: 'Konu / Soru Çözüm Notu (Örn: Türev Eksikleri)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),

                  Row(
                    children: [
                      Text('Süre:', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.text(sheetCtx))),
                      const SizedBox(width: 12),
                      ...[30, 45, 60].map((m) => Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text('$m dk'),
                              selected: durationMins == m,
                              onSelected: (_) => setSheetState(() => durationMins = m),
                            ),
                          )),
                    ],
                  ),
                  const SizedBox(height: 18),

                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: isSubmitting || selectedTeacherId == null || selectedLessonId == null
                          ? null
                          : () async {
                              setSheetState(() => isSubmitting = true);
                              final combinedDate = DateTime(
                                selectedDate.year,
                                selectedDate.month,
                                selectedDate.day,
                                selectedTime.hour,
                                selectedTime.minute,
                              );
                              final ok = await ref.read(scheduleRepositoryProvider).createPrivateLesson(
                                    teacherId: selectedTeacherId!,
                                    studentId: studentId,
                                    lessonId: selectedLessonId!,
                                    lessonDate: combinedDate,
                                    durationMinutes: durationMins,
                                    description: topicController.text.trim().isNotEmpty
                                        ? topicController.text.trim()
                                        : 'Öğrenci Etüt Talebi',
                                  );
                              if (!mounted || !sheetCtx.mounted) return;
                              Navigator.pop(sheetCtx);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(ok ? 'Etüt randevunuz başarıyla oluşturuldu!' : 'Etüt randevusu oluşturulamadı.'),
                                  backgroundColor: ok ? AppColors.statusSuccess : AppColors.statusError,
                                ),
                              );
                              if (ok) _loadAllData();
                            },
                      icon: isSubmitting
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                          : const Icon(Icons.event_available_rounded, color: Colors.white, size: 18),
                      label: Text(
                        isSubmitting ? 'Kaydediliyor...' : 'Etüt Randevusu Oluştur',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                      ),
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
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final user = ref.watch(ramSessionProvider);
    final isTeacher = user?.role == 'teacher';

    final selectedDayFull = _fullDays[_selectedDayIndex];
    final filtered = _todaySchedule.where((s) {
      final d = (s['dayOfWeek'] ?? '').toString().toLowerCase();
      return d.isEmpty ||
          d == '${_selectedDayIndex + 1}' ||
          d.contains(selectedDayFull.toLowerCase());
    }).toList();
    final displayList = filtered.isNotEmpty ? filtered : _todaySchedule;

    return Scaffold(
      backgroundColor: AppColors.bg(context),
      floatingActionButton: _selectedModeTab == 2
          ? null
          : isTeacher
              ? FloatingActionButton.extended(
                  onPressed: _selectedModeTab == 0 ? _showAddScheduleSheet : _showAddPrivateLessonSheet,
                  backgroundColor: _selectedModeTab == 0 ? AppColors.interactiveBlue : AppColors.statusSuccess,
                  icon: const Icon(Icons.add, color: Colors.white),
                  label: Text(
                    _selectedModeTab == 0 ? 'Ders Saati Ekle' : 'Birebir Etüt Planla',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                )
              : (_selectedModeTab == 1
                  ? FloatingActionButton.extended(
                      onPressed: _showStudentRequestPrivateLessonSheet,
                      backgroundColor: AppColors.statusSuccess,
                      icon: const Icon(Icons.event_available_rounded, color: Colors.white),
                      label: const Text(
                        'Etüt Talep Et',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                      ),
                    )
                  : null),
      appBar: AppBar(
        backgroundColor: AppColors.card(context),
        elevation: 0,
        iconTheme: IconThemeData(color: AppColors.text(context)),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('AKADEMİK TAKVİM & ETÜT', style: TextStyle(color: AppColors.interactiveBlue, fontWeight: FontWeight.bold, fontSize: 10, letterSpacing: 0.6)),
            Text('Ders Programı & Özel Ders', style: TextStyle(color: AppColors.text(context), fontWeight: FontWeight.bold, fontSize: 17)),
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
            onPressed: _loadAllData,
          ),
        ],
      ),
      body: Column(
        children: [
          if (_isLoading)
            const LinearProgressIndicator(color: AppColors.interactiveBlue, minHeight: 2),

          // ÜST SEKME SEÇİCİ: [Program] | [Etütler] | [Ajanda]
          Container(
            color: AppColors.card(context),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: AppColors.subtle(context),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  _buildTopModeButton(context, 0, 'Program', Icons.calendar_view_week_rounded),
                  _buildTopModeButton(context, 1, 'Etütler (${_privateLessons.length})', Icons.person_pin_rounded),
                  _buildTopModeButton(context, 2, 'Ajanda', Icons.calendar_month_rounded),
                ],
              ),
            ),
          ),

          if (_selectedModeTab == 0) ...[
            // 1. ÜST TAKVİM GÜN KAYDIRICISI
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.card(context),
                border: Border(bottom: BorderSide(color: AppColors.border(context))),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: List.generate(_days.length, (index) {
                  return _buildDayItem(context, index);
                }),
              ),
            ),

            // 2. SEÇİLEN GÜNÜN PROGRAMI (TIMELINE)
            Expanded(
              child: displayList.isEmpty && !_isLoading
                  ? Center(
                      child: Text(
                        'Seçilen günde kayıtlı ders programı bulunamadı.',
                        style: TextStyle(color: AppColors.subtext(context)),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 90),
                      itemCount: displayList.length,
                      itemBuilder: (context, index) {
                        final item = displayList[index];
                        return _buildTimelineItem(context, item, isTeacher);
                      },
                    ),
            ),
          ] else if (_selectedModeTab == 1) ...[
            // SEKME 1: BİREBİR ÖZEL DERS & ETÜT LİSTESİ (/api/PrivateLessons)
            Expanded(
              child: _privateLessons.isEmpty && !_isLoading
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(28.0),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.event_note_rounded, size: 46, color: AppColors.subtext(context)),
                            const SizedBox(height: 12),
                            Text(
                              isTeacher
                                  ? 'Henüz kayıtlı birebir özel ders veya etüt randevusu bulunmuyor.'
                                  : 'Henüz planlanmış bir etüt randevunuz yok. Sağ alttaki "Etüt Talep Et" butonundan oluşturabilirsiniz.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: AppColors.subtext(context)),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                      itemCount: _privateLessons.length,
                      itemBuilder: (context, index) {
                        final pl = _privateLessons[index];
                        final plId = int.tryParse((pl['id'] ?? '').toString());
                        final rawDt = DateTime.tryParse(pl['lessonDate']?.toString() ?? '');
                        final dateStr = rawDt != null
                            ? '${rawDt.day.toString().padLeft(2, '0')}.${rawDt.month.toString().padLeft(2, '0')}.${rawDt.year} • ${rawDt.hour.toString().padLeft(2, '0')}:${rawDt.minute.toString().padLeft(2, '0')}'
                            : (pl['lessonDate']?.toString().split('T').first ?? '');
                        final mins = pl['durationMinutes'] ?? 45;
                        final isDone = pl['isCompleted'] == true;
                        final studentName = pl['studentName']?.toString() ?? 'Öğrenci';
                        final teacherName = pl['teacherName']?.toString() ?? 'Akademisyen';
                        final lessonName = pl['lessonName']?.toString() ?? 'Özel Ders';
                        final desc = pl['description']?.toString() ?? 'Birebir Akademik Etüt';

                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.card(context),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: isDone ? AppColors.statusSuccess.withAlpha(100) : AppColors.border(context),
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: (isDone ? AppColors.statusSuccess : AppColors.interactiveBlue).withAlpha(22),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  isDone ? Icons.check_circle_rounded : Icons.person_pin_circle_rounded,
                                  color: isDone ? AppColors.statusSuccess : AppColors.interactiveBlue,
                                  size: 22,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '$lessonName • $desc',
                                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.text(context)),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      isTeacher ? 'Öğrenci: $studentName' : 'Akademisyen: $teacherName',
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.interactiveBlue),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '$dateStr • $mins dk${isDone ? ' • Tamamlandı' : ''}',
                                      style: TextStyle(fontSize: 12, color: isDone ? AppColors.statusSuccess : AppColors.subtext(context)),
                                    ),
                                  ],
                                ),
                              ),
                              if (isTeacher && plId != null && !isDone)
                                IconButton(
                                  tooltip: 'Tamamlandı İşaretle',
                                  icon: const Icon(Icons.check_circle_outline_rounded, color: AppColors.statusSuccess),
                                  onPressed: () async {
                                    final ok = await ref.read(scheduleRepositoryProvider).completePrivateLesson(plId);
                                    if (!mounted) return;
                                    if (ok) _loadAllData();
                                  },
                                ),
                              if (isTeacher && plId != null)
                                IconButton(
                                  icon: const Icon(Icons.delete_outline, color: AppColors.statusError),
                                  onPressed: () async {
                                    final ok = await ref.read(scheduleRepositoryProvider).deletePrivateLesson(plId);
                                    if (!mounted) return;
                                    if (ok) _loadAllData();
                                  },
                                ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ] else ...[
            // SEKME 2: ORTAK AKADEMİK TAKVİM / AJANDA (Sınavlar + Ödevler + Etütler)
            Expanded(child: _buildAgendaTab(context)),
          ],
        ],
      ),
    );
  }

  Widget _buildAgendaTab(BuildContext context) {
    const monthNames = [
      'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran',
      'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık',
    ];
    const weekDays = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];

    final year = _agendaFocusedMonth.year;
    final month = _agendaFocusedMonth.month;
    final firstDay = DateTime(year, month, 1);
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final leadingEmpty = firstDay.weekday - 1; // Pazartesi = 1 -> 0 boşluk

    bool isSameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

    List<Map<String, dynamic>> eventsOn(DateTime day) =>
        _agendaEvents.where((ev) => isSameDay(ev['date'] as DateTime, day)).toList();

    final selectedEvents = eventsOn(_agendaSelectedDay);
    final today = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    final upcomingEvents = _agendaEvents
        .where((ev) => !(ev['date'] as DateTime).isBefore(today))
        .take(6)
        .toList();

    final selectedDateLabel =
        '${_agendaSelectedDay.day} ${monthNames[_agendaSelectedDay.month - 1]} ${_agendaSelectedDay.year}';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Aylık Takvim Kartı
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.card(context),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppColors.border(context)),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: Icon(Icons.chevron_left_rounded, color: AppColors.text(context)),
                      onPressed: () => setState(() {
                        _agendaFocusedMonth = DateTime(year, month - 1, 1);
                      }),
                    ),
                    Text(
                      '${monthNames[month - 1]} $year',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.text(context)),
                    ),
                    IconButton(
                      icon: Icon(Icons.chevron_right_rounded, color: AppColors.text(context)),
                      onPressed: () => setState(() {
                        _agendaFocusedMonth = DateTime(year, month + 1, 1);
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: weekDays
                      .map((w) => Expanded(
                            child: Text(
                              w,
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.subtext(context)),
                            ),
                          ))
                      .toList(),
                ),
                const SizedBox(height: 8),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    mainAxisSpacing: 6,
                    crossAxisSpacing: 4,
                    childAspectRatio: 1.0,
                  ),
                  itemCount: leadingEmpty + daysInMonth,
                  itemBuilder: (context, idx) {
                    if (idx < leadingEmpty) return const SizedBox.shrink();
                    final dayNum = idx - leadingEmpty + 1;
                    final dayDate = DateTime(year, month, dayNum);
                    final dayEvs = eventsOn(dayDate);
                    final isSelected = isSameDay(dayDate, _agendaSelectedDay);
                    final isToday = isSameDay(dayDate, today);

                    return GestureDetector(
                      onTap: () => setState(() => _agendaSelectedDay = dayDate),
                      child: Container(
                        decoration: BoxDecoration(
                          color: isSelected
                              ? AppColors.interactiveBlue
                              : (isToday ? AppColors.interactiveBlue.withAlpha(22) : Colors.transparent),
                          borderRadius: BorderRadius.circular(12),
                          border: isToday && !isSelected
                              ? Border.all(color: AppColors.interactiveBlue.withAlpha(110))
                              : null,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '$dayNum',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: isSelected || isToday ? FontWeight.bold : FontWeight.w600,
                                color: isSelected ? Colors.white : AppColors.text(context),
                              ),
                            ),
                            if (dayEvs.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: dayEvs.take(3).map((ev) {
                                  return Container(
                                    width: 5,
                                    height: 5,
                                    margin: const EdgeInsets.symmetric(horizontal: 1),
                                    decoration: BoxDecoration(
                                      color: isSelected ? Colors.white : (ev['color'] as Color),
                                      shape: BoxShape.circle,
                                    ),
                                  );
                                }).toList(),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
                // Renk Açıklaması
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _buildAgendaLegendDot(context, AppColors.moduleExams, 'Sınav'),
                    _buildAgendaLegendDot(context, AppColors.interactiveBlue, 'Ödev'),
                    _buildAgendaLegendDot(context, AppColors.statusSuccess, 'Etüt'),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),
          Text(
            '$selectedDateLabel Etkinlikleri',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.text(context)),
          ),
          const SizedBox(height: 10),
          if (selectedEvents.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.card(context),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border(context)),
              ),
              child: Text(
                'Seçilen tarihte kayıtlı sınav, ödev teslimi veya etüt bulunmuyor.',
                style: TextStyle(fontSize: 13, color: AppColors.subtext(context)),
              ),
            )
          else
            ...selectedEvents.map((ev) => _buildAgendaEventCard(context, ev)),

          if (upcomingEvents.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              'Yaklaşan Akademik Takvim',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.text(context)),
            ),
            const SizedBox(height: 10),
            ...upcomingEvents.map((ev) => _buildAgendaEventCard(context, ev)),
          ],
        ],
      ),
    );
  }

  Widget _buildAgendaLegendDot(BuildContext context, Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 5),
        Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.subtext(context))),
      ],
    );
  }

  Widget _buildAgendaEventCard(BuildContext context, Map<String, dynamic> ev) {
    final color = ev['color'] as Color;
    final icon = ev['icon'] as IconData;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border(context)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: color.withAlpha(22), borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ev['typeLabel'].toString().toUpperCase(),
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: color),
                ),
                const SizedBox(height: 2),
                Text(
                  ev['title'].toString(),
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.text(context)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  ev['subtitle'].toString(),
                  style: TextStyle(fontSize: 12, color: AppColors.subtext(context)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopModeButton(BuildContext context, int index, String label, IconData icon) {
    final isSelected = _selectedModeTab == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedModeTab = index),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.interactiveBlue : Colors.transparent,
            borderRadius: BorderRadius.circular(13),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: isSelected ? Colors.white : AppColors.subtext(context)),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: isSelected ? Colors.white : AppColors.subtext(context),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDayItem(BuildContext context, int index) {
    final isSelected = _selectedDayIndex == index;
    return GestureDetector(
      onTap: () => setState(() => _selectedDayIndex = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.interactiveBlue : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            Text(
              _days[index],
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: isSelected ? Colors.white : AppColors.text(context),
              ),
            ),
            const SizedBox(height: 4),
            Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                color: isSelected ? Colors.white : Colors.transparent,
                shape: BoxShape.circle,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTimelineItem(BuildContext context, Map<String, dynamic> item, bool isTeacher) {
    final bool isActive = item['status'] == 'active';
    final int? scheduleId = item['id'] as int?;

    return IntrinsicHeight(
      child: Row(
        children: [
          SizedBox(
            width: 58,
            child: Column(
              children: [
                Text(
                  item['time'].toString(),
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.text(context)),
                ),
                const SizedBox(height: 4),
                Text(item['endTime'].toString(), style: TextStyle(fontSize: 11, color: AppColors.subtext(context))),
              ],
            ),
          ),

          SizedBox(
            width: 30,
            child: Column(
              children: [
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: isActive ? AppColors.interactiveBlue : AppColors.subtle(context),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isActive ? AppColors.interactiveBlue : AppColors.border(context),
                      width: 2,
                    ),
                  ),
                ),
                Expanded(child: Container(width: 2, color: AppColors.border(context))),
              ],
            ),
          ),

          Expanded(
            child: Container(
              margin: const EdgeInsets.only(bottom: 18),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isActive ? AppColors.interactiveBlue : AppColors.card(context),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: isActive ? Colors.transparent : AppColors.border(context)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        item['class'].toString(),
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: isActive ? Colors.white : AppColors.interactiveBlue,
                        ),
                      ),
                      Row(
                        children: [
                          if (isActive)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(color: Colors.white.withAlpha(30), borderRadius: BorderRadius.circular(8)),
                              child: const Text('AKTİF DERS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white)),
                            ),
                          if (isTeacher && scheduleId != null)
                            InkWell(
                              onTap: () async {
                                final ok = await ref.read(scheduleRepositoryProvider).deleteSchedule(scheduleId);
                                if (ok) _loadAllData();
                              },
                              child: Padding(
                                padding: const EdgeInsets.only(left: 8),
                                child: Icon(
                                  Icons.delete_outline,
                                  size: 18,
                                  color: isActive ? Colors.white70 : AppColors.statusError,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    item['subject'].toString(),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: isActive ? Colors.white : AppColors.text(context),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(Icons.room_outlined, size: 14, color: isActive ? Colors.white70 : AppColors.subtext(context)),
                      const SizedBox(width: 4),
                      Text(
                        item['room'].toString(),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: isActive ? Colors.white70 : AppColors.subtext(context),
                        ),
                      ),
                      if ((item['teacherName'] ?? '').toString().isNotEmpty) ...[
                        const SizedBox(width: 10),
                        Icon(Icons.person_outline, size: 14, color: isActive ? Colors.white70 : AppColors.subtext(context)),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            item['teacherName'].toString(),
                            style: TextStyle(fontSize: 12, color: isActive ? Colors.white70 : AppColors.subtext(context)),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
