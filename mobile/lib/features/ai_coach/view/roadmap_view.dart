// Dosyanın Amacı: Öğrencinin haftalık yol haritasını (Kanban) görüntülediği,
// görev düzenleyebildiği (✏️), sıfırlayabildiği (↻), konu anlatım videosuna
// ve Edu AI tartışmasına geçebildiği, D/Y/B girerek net hesaplatabildiği ekran.
// Canlı EYS.WebAPI (/api/StudentTasks) uç noktalarına bağlıdır.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/isar_manager.dart';
import '../../../core/theme/app_theme.dart';
import '../../../ui/theme/app_colors.dart';
import '../repository/ai_coach_repository.dart';

class RoadmapView extends ConsumerStatefulWidget {
  const RoadmapView({super.key});

  @override
  ConsumerState<RoadmapView> createState() => _RoadmapViewState();
}

class _RoadmapViewState extends ConsumerState<RoadmapView> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _tasks = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadTasks());
  }

  Future<void> _loadTasks() async {
    setState(() => _isLoading = true);
    final studentId = ref.read(ramSessionProvider)?.userId ?? 1;
    final list = await ref.read(aiCoachRepositoryProvider).getStudentTasks(studentId);
    if (!mounted) return;

    setState(() {
      _isLoading = false;
      if (list.isNotEmpty) {
        _tasks = list.map((t) {
          final isDone = t['isCompleted'] == true;
          final netVal = t['net'] ?? t['netScore'];
          final targetQ = t['targetQuestions'] ?? 0;
          final subject = t['lessonName']?.toString() ?? 'Ders';
          final topic = t['title']?.toString() ?? 'Görev';
          return {
            'id': t['id'],
            'day': t['dayOfWeek']?.toString() ?? 'Pazartesi',
            'subject': subject,
            'topic': topic,
            'targetQuestions': int.tryParse(targetQ.toString()) ?? 0,
            'target': '$targetQ Soru',
            'isCompleted': isDone,
            'net': netVal != null && netVal.toString() != '0' ? '$netVal Net' : '',
          };
        }).toList();
      } else {
        // Sunucuda görev yoksa sahte başlangıç planı gösterilmez; liste boş kalır.
        _tasks = [];
      }
    });
  }

  // ===========================================================================
  // GÖREV DETAY PENCERESİ (✏️ Düzenle, ↻ Sıfırla, D/Y/B Kutuları + Görevi Tamamla)
  // ===========================================================================
  void _showTaskDetailsSheet(Map<String, dynamic> task) {
    final correctController = TextEditingController();
    final wrongController = TextEditingController();
    final emptyController = TextEditingController();
    String? errorText;
    bool isSubmitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(sheetContext).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
            decoration: BoxDecoration(
              color: AppColors.card(context),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.border(context),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Üst Satır: GÜN Etiketi + ✏️ Planı Düzenle + ↻ Sıfırla
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppColors.interactiveBlue.withAlpha(22),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          task['day'].toString().toUpperCase(),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: AppColors.interactiveBlue,
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          IconButton(
                            tooltip: 'Planı / Görevi Düzenle',
                            icon: Icon(Icons.edit_outlined, color: AppColors.subtext(context), size: 22),
                            onPressed: () {
                              Navigator.pop(sheetContext);
                              _showEditTaskSheet(task);
                            },
                          ),
                          IconButton(
                            tooltip: 'Görevi Sıfırla',
                            icon: Icon(Icons.replay_circle_filled_outlined, color: AppColors.subtext(context), size: 22),
                            onPressed: () {
                              setState(() {
                                task['isCompleted'] = false;
                                task['net'] = '';
                              });
                              Navigator.pop(sheetContext);
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Görev durumu sıfırlandı.')),
                              );
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  // Ders - Konu Başlığı
                  Text(
                    '${task['subject']} - ${task['topic']}',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppColors.text(context)),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Hedeflenen: ${task['target']}',
                    style: TextStyle(fontSize: 13, color: AppColors.subtext(context)),
                  ),
                  const SizedBox(height: 18),

                  // GÖREV SONUCU (D/Y/B) GİRİŞ ALANLARI
                  Text(
                    'Görev Sonucu (D/Y/B)',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.text(context)),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Görevi tamamlamak için Doğru, Yanlış ve Boş sayılarını girin (yoksa 0 yazın).',
                    style: TextStyle(fontSize: 11, color: AppColors.subtext(context)),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _buildInputBox('DOĞRU', AppColors.statusSuccess, correctController),
                      const SizedBox(width: 10),
                      _buildInputBox('YANLIŞ', AppColors.statusError, wrongController),
                      const SizedBox(width: 10),
                      _buildInputBox('BOŞ', AppColors.subtext(context), emptyController),
                    ],
                  ),
                  if (errorText != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.statusError.withAlpha(22),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.statusError.withAlpha(90)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline_rounded, color: AppColors.statusError, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              errorText!,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.statusError),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 22),

                  // GÖREVİ TAMAMLA BUTONU
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ElevatedButton(
                      onPressed: isSubmitting
                          ? null
                          : () async {
                              final dText = correctController.text.trim();
                              final yText = wrongController.text.trim();
                              final bText = emptyController.text.trim();

                              if (dText.isEmpty || yText.isEmpty || bText.isEmpty) {
                                setSheetState(() => errorText = 'Lütfen Doğru, Yanlış ve Boş alanlarının üçünü de doldurun.');
                                return;
                              }

                              final d = int.tryParse(dText);
                              final y = int.tryParse(yText);
                              final b = int.tryParse(bText);
                              if (d == null || y == null || b == null || d < 0 || y < 0 || b < 0) {
                                setSheetState(() => errorText = 'Lütfen yalnızca 0 veya daha büyük tam sayılar girin.');
                                return;
                              }

                              if (d + y + b == 0) {
                                setSheetState(() => errorText = 'En az bir soru çözmüş olmalısınız; toplam soru sayısı 0 olamaz.');
                                return;
                              }

                              final taskId = int.tryParse(task['id']?.toString() ?? '');
                              if (taskId == null) {
                                setSheetState(() => errorText = 'Bu görev sunucuda bulunamadı; lütfen sayfayı yenileyin.');
                                return;
                              }

                              setSheetState(() {
                                isSubmitting = true;
                                errorText = null;
                              });

                              final res = await ref.read(aiCoachRepositoryProvider).completeStudentTask(
                                    taskId: taskId,
                                    correctCount: d,
                                    incorrectCount: y,
                                  );

                              if (!mounted || !sheetContext.mounted) return;

                              if (res == null) {
                                setSheetState(() {
                                  isSubmitting = false;
                                  errorText = 'Görev sunucuya kaydedilemedi. İnternet bağlantınızı kontrol edip tekrar deneyin.';
                                });
                                return;
                              }

                              double calculatedNet = d - (y / 4.0);
                              if (res['net'] != null) {
                                calculatedNet = double.tryParse(res['net'].toString()) ?? calculatedNet;
                              }

                              setState(() {
                                task['isCompleted'] = true;
                                task['net'] = '${calculatedNet.toStringAsFixed(1)} Net';
                              });

                              Navigator.pop(sheetContext);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Görev tamamlandı: $d D / $y Y / $b B • ${calculatedNet.toStringAsFixed(1)} Net'),
                                  backgroundColor: AppColors.statusSuccess,
                                ),
                              );
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.statusWarning,
                        disabledBackgroundColor: AppColors.statusWarning.withAlpha(150),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        elevation: 0,
                      ),
                      child: isSubmitting
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                            )
                          : const Text(
                              'Görevi Tamamla',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // PLAN / GÖREV DÜZENLEME VE SİLME PENCERESİ (✏️ Butonuna Basılınca)
  // ===========================================================================
  void _showEditTaskSheet(Map<String, dynamic> task) {
    final subjectController = TextEditingController(text: task['subject']?.toString() ?? '');
    final topicController = TextEditingController(text: task['topic']?.toString() ?? '');
    final rawQ = task['targetQuestions']?.toString() ??
        task['target']?.toString().replaceAll(RegExp(r'[^0-9]'), '') ??
        '20';
    final targetController = TextEditingController(text: rawQ);
    String selectedDay = task['day']?.toString() ?? 'Pazartesi';
    final days = ['Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar'];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(sheetContext).viewInsets.bottom, left: 24, right: 24, top: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Planı / Görevi Düzenle', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                  IconButton(
                    tooltip: 'Görevi Sil',
                    icon: const Icon(Icons.delete_outline, color: AppColors.statusError),
                    onPressed: () async {
                      final taskId = int.tryParse(task['id']?.toString() ?? '');
                      if (taskId != null) {
                        await ref.read(aiCoachRepositoryProvider).deleteStudentTask(taskId);
                      }
                      if (!mounted || !sheetContext.mounted) return;
                      setState(() => _tasks.remove(task));
                      Navigator.pop(sheetContext);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Görev yol haritasından silindi.')),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: days.contains(selectedDay) ? selectedDay : days.first,
                decoration: const InputDecoration(labelText: 'Gün', border: OutlineInputBorder()),
                items: days.map((d) => DropdownMenuItem(value: d, child: Text(d))).toList(),
                onChanged: (v) {
                  if (v != null) setSheetState(() => selectedDay = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: subjectController,
                decoration: const InputDecoration(labelText: 'Ders Adı', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: topicController,
                decoration: const InputDecoration(labelText: 'Konu Başlığı', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: targetController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Hedef Soru Sayısı', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () async {
                    if (subjectController.text.trim().isEmpty || topicController.text.trim().isEmpty) return;
                    final qCount = int.tryParse(targetController.text.trim()) ?? 20;
                    final studentId = ref.read(ramSessionProvider)?.userId ?? 1;
                    final oldId = int.tryParse(task['id']?.toString() ?? '');

                    // Sunucuda güncellemek için eski kaydı silip yeni değerlerle oluştur
                    if (oldId != null) {
                      await ref.read(aiCoachRepositoryProvider).deleteStudentTask(oldId);
                    }
                    final created = await ref.read(aiCoachRepositoryProvider).createStudentTask(
                          studentId: studentId,
                          dayOfWeek: selectedDay,
                          title: topicController.text.trim(),
                          lessonName: subjectController.text.trim(),
                          targetQuestions: qCount,
                        );

                    if (!mounted || !sheetContext.mounted) return;
                    setState(() {
                      task['id'] = created?['id'] ?? task['id'];
                      task['day'] = selectedDay;
                      task['subject'] = subjectController.text.trim();
                      task['topic'] = topicController.text.trim();
                      task['targetQuestions'] = qCount;
                      task['target'] = '$qCount Soru';
                    });
                    Navigator.pop(sheetContext);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Görev planı güncellendi!'), backgroundColor: AppColors.statusSuccess),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.interactiveBlue,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: const Text('Değişiklikleri Kaydet', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInputBox(String label, Color color, TextEditingController controller) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: color)),
          const SizedBox(height: 6),
          TextField(
            controller: controller,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color),
            decoration: InputDecoration(
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
              filled: true,
              fillColor: AppColors.card(context),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: color.withAlpha(65), width: 1.5),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: color, width: 2),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showAddCustomTaskSheet(String day) {
    final daysList = ['Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar'];
    const presetSubjects = [
      'TYT Matematik',
      'AYT Matematik',
      'Türkçe',
      'Fizik',
      'Kimya',
      'Biyoloji',
      'Tarih & Coğrafya',
      'Geometri',
    ];
    const taskTypes = ['Soru Çözümü', 'Konu Tekrarı', 'Branş Denemesi', 'Video & Not'];

    String selectedDay = daysList.contains(day) ? day : 'Pazartesi';
    String selectedSubject = 'TYT Matematik';
    String selectedTaskType = 'Soru Çözümü';
    final subjectController = TextEditingController(text: selectedSubject);
    final topicController = TextEditingController();
    final targetController = TextEditingController(text: '30');
    final sourceController = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(sheetContext).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
            decoration: BoxDecoration(
              color: AppColors.card(sheetContext),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(color: AppColors.border(sheetContext), borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              color: AppColors.interactiveBlue.withAlpha(24),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(Icons.add_task_rounded, color: AppColors.interactiveBlue, size: 20),
                          ),
                          const SizedBox(width: 10),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Yeni Çalışma Hedefi Planla',
                                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.text(sheetContext)),
                              ),
                              Text(
                                '$selectedDay Günü • Kişisel Yol Haritası',
                                style: TextStyle(fontSize: 12, color: AppColors.subtext(sheetContext)),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // 1. Gün Seçimi
                  Text('Hedef Günü', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.subtext(sheetContext))),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: daysList.map((d) {
                        final isSelected = selectedDay == d;
                        return GestureDetector(
                          onTap: () => setSheetState(() => selectedDay = d),
                          child: Container(
                            margin: const EdgeInsets.only(right: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(
                              color: isSelected ? AppColors.interactiveBlue : AppColors.subtle(sheetContext),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isSelected ? AppColors.interactiveBlue : AppColors.border(sheetContext),
                              ),
                            ),
                            child: Text(
                              d,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: isSelected ? Colors.white : AppColors.text(sheetContext),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 2. Hazır Ders Seçici Haplar
                  Text('Ders Seçimi', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.subtext(sheetContext))),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: presetSubjects.map((subj) {
                        final isSelected = selectedSubject == subj;
                        return GestureDetector(
                          onTap: () {
                            setSheetState(() {
                              selectedSubject = subj;
                              subjectController.text = subj;
                            });
                          },
                          child: Container(
                            margin: const EdgeInsets.only(right: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: isSelected ? AppColors.primary : AppColors.subtle(sheetContext),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isSelected ? AppColors.primary : AppColors.border(sheetContext),
                              ),
                            ),
                            child: Text(
                              subj,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: isSelected ? Colors.white : AppColors.text(sheetContext),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 3. Çalışma Türü Seçici
                  Text('Çalışma Türü', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.subtext(sheetContext))),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: taskTypes.map((t) {
                        final isSelected = selectedTaskType == t;
                        return GestureDetector(
                          onTap: () => setSheetState(() => selectedTaskType = t),
                          child: Container(
                            margin: const EdgeInsets.only(right: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                            decoration: BoxDecoration(
                              color: isSelected ? AppColors.statusSuccess.withAlpha(28) : AppColors.subtle(sheetContext),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isSelected ? AppColors.statusSuccess : AppColors.border(sheetContext),
                              ),
                            ),
                            child: Text(
                              t,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: isSelected ? AppColors.statusSuccess : AppColors.subtext(sheetContext),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 4. Konu ve Kaynak Kitap Girişi
                  TextField(
                    controller: topicController,
                    style: TextStyle(color: AppColors.text(sheetContext)),
                    decoration: InputDecoration(
                      labelText: 'Konu Başlığı (Örn: Türev & Maksimum Minimum)',
                      labelStyle: TextStyle(color: AppColors.subtext(sheetContext), fontSize: 13),
                      prefixIcon: const Icon(Icons.menu_book_rounded, color: AppColors.interactiveBlue, size: 19),
                      filled: true,
                      fillColor: AppColors.subtle(sheetContext),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: sourceController,
                    style: TextStyle(color: AppColors.text(sheetContext)),
                    decoration: InputDecoration(
                      labelText: 'Kaynak Yayın / Not (İsteğe Bağlı - Örn: 3D Yayınları)',
                      labelStyle: TextStyle(color: AppColors.subtext(sheetContext), fontSize: 12),
                      prefixIcon: Icon(Icons.bookmark_border_rounded, color: AppColors.subtext(sheetContext), size: 19),
                      filled: true,
                      fillColor: AppColors.subtle(sheetContext),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 5. Hızlı Soru Sayısı Seçici + Manuel Kutu
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Hedef Soru Sayısı', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.subtext(sheetContext))),
                      SizedBox(
                        width: 85,
                        height: 36,
                        child: TextField(
                          controller: targetController,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.text(sheetContext)),
                          decoration: InputDecoration(
                            contentPadding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                            filled: true,
                            fillColor: AppColors.subtle(sheetContext),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [20, 30, 40, 50, 80].map((q) {
                      final isCurrent = targetController.text.trim() == '$q';
                      return Expanded(
                        child: GestureDetector(
                          onTap: () => setSheetState(() => targetController.text = '$q'),
                          child: Container(
                            margin: const EdgeInsets.only(right: 6),
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            decoration: BoxDecoration(
                              color: isCurrent ? AppColors.interactiveBlue : AppColors.subtle(sheetContext),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isCurrent ? AppColors.interactiveBlue : AppColors.border(sheetContext),
                              ),
                            ),
                            child: Text(
                              '$q Soru',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: isCurrent ? Colors.white : AppColors.text(sheetContext),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 20),

                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        final rawTopic = topicController.text.trim();
                        if (rawTopic.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Lütfen çalışacağınız konu başlığını yazın.')),
                          );
                          return;
                        }
                        final studentId = ref.read(ramSessionProvider)?.userId ?? 1;
                        final targetQ = int.tryParse(targetController.text.trim()) ?? 30;
                        final sourceText = sourceController.text.trim();
                        final fullTopic = sourceText.isNotEmpty
                            ? '$rawTopic ($sourceText)'
                            : '$rawTopic • $selectedTaskType';

                        final created = await ref.read(aiCoachRepositoryProvider).createStudentTask(
                              studentId: studentId,
                              dayOfWeek: selectedDay,
                              title: fullTopic,
                              lessonName: subjectController.text.trim(),
                              targetQuestions: targetQ,
                            );

                        if (!mounted || !sheetContext.mounted) return;
                        setState(() {
                          _tasks.add({
                            'id': created?['id'] ?? DateTime.now().millisecondsSinceEpoch.toString(),
                            'day': selectedDay,
                            'subject': subjectController.text.trim(),
                            'topic': fullTopic,
                            'targetQuestions': targetQ,
                            'target': '$targetQ Soru',
                            'isCompleted': false,
                            'net': '',
                          });
                        });
                        Navigator.pop(sheetContext);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('$selectedDay gününe "$fullTopic" ($targetQ Soru) hedefi eklendi!'),
                            backgroundColor: AppColors.statusSuccess,
                          ),
                        );
                      },
                      icon: const Icon(Icons.check_circle_outline, color: Colors.white, size: 18),
                      label: const Text(
                        'Hedefi Yol Haritasına Ekle',
                        style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 15),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.interactiveBlue,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final days = ['Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar'];

    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: AppBar(
        backgroundColor: AppColors.card(context),
        elevation: 0,
        iconTheme: IconThemeData(color: AppColors.text(context)),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('YAPAY ZEKA ASİSTANI', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.interactiveBlue)),
            Text('Haftalık Yol Haritası', style: TextStyle(color: AppColors.text(context), fontWeight: FontWeight.bold, fontSize: 18)),
          ],
        ),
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
          IconButton(
            icon: Icon(Icons.refresh, color: AppColors.text(context)),
            onPressed: _loadTasks,
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_isLoading)
            const LinearProgressIndicator(color: AppColors.interactiveBlue, minHeight: 2),

          // 1. Görseldeki Bilgi Satırı
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: Text(
              'Görevlerini sürükleyip sıralayabilir, AI tavsiyelerini okuyabilir veya kendi özel hedeflerini ekleyebilirsin.',
              style: TextStyle(fontSize: 13, color: AppColors.subtext(context), height: 1.35),
            ),
          ),

          Expanded(
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.all(16),
              children: days.map((day) {
                final dayTasks = _tasks.where((t) => t['day'] == day).toList();
                return _buildDayColumn(day, dayTasks);
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDayColumn(String day, List<Map<String, dynamic>> tasks) {
    return Align(
      alignment: Alignment.topCenter,
      child: Container(
        width: 285,
        margin: const EdgeInsets.only(right: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.card(context),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppColors.border(context)),
          boxShadow: [BoxShadow(color: Colors.black.withAlpha(6), blurRadius: 10, offset: const Offset(0, 4))],
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(day, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: AppColors.text(context))),
                  Text('${tasks.length} Hedef', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppColors.statusWarning)),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 14),

              if (tasks.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20.0),
                  child: Center(
                    child: Text('Bu gün için görev yok', style: TextStyle(color: AppColors.subtext(context), fontSize: 12)),
                  ),
                )
              else
                ...tasks.map((task) => _buildTaskCard(task)),

              const SizedBox(height: 6),
              GestureDetector(
                onTap: () => _showAddCustomTaskSheet(day),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  decoration: BoxDecoration(
                    color: AppColors.card(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border(context), width: 1.4),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add, size: 16, color: AppColors.subtext(context)),
                      const SizedBox(width: 6),
                      Text('Kendi Görevini Ekle', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.subtext(context))),
                    ],
                  ),
                ),
              )
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTaskCard(Map<String, dynamic> task) {
    final bool isCompleted = task['isCompleted'] == true;
    return GestureDetector(
      onTap: () => _showTaskDetailsSheet(task),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isCompleted ? AppColors.statusSuccess.withAlpha(18) : AppColors.subtle(context),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: isCompleted ? AppColors.statusSuccess.withAlpha(65) : AppColors.border(context)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 6.0, right: 8.0),
              child: Icon(Icons.drag_indicator, size: 16, color: AppColors.subtext(context)),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        task['subject'].toString(),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: isCompleted ? AppColors.statusSuccess : AppColors.interactiveBlue,
                        ),
                      ),
                      if (isCompleted && task['net'].toString().isNotEmpty)
                        Text(
                          task['net'].toString(),
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.statusSuccess),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    task['topic'].toString(),
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.text(context)),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text('Hedef: ', style: TextStyle(fontSize: 12, color: AppColors.subtext(context))),
                      Text(task['target'].toString(), style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (isCompleted)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppColors.statusSuccess.withAlpha(25),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.check, color: AppColors.statusSuccess, size: 13),
                          SizedBox(width: 4),
                          Text('Tamamlandı', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.statusSuccess)),
                        ],
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppColors.card(context),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.border(context)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.edit_note_rounded, color: AppColors.subtext(context), size: 14),
                          const SizedBox(width: 4),
                          Text(
                            'Sonuç (D/Y/B) girerek tamamla',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.subtext(context)),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
