// Dosyanın Amacı: Öğrencinin yapay zeka ile mesajlaştığı, soru ürettirebildiği,
// yol haritası ve pomodoro kaydı ekleyebildiği; Akademisyenlerin (Öğretmenlerin)
// ise Kurumsal Soru Bankası (/api/QuestionBank) yönetimi yapabildiği, AI ile
// ürettiği soruları doğrudan soru bankasına kaydedebildiği merkez.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/database/isar_manager.dart';
import '../../../core/network/school_lookup_repository.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../ui/theme/app_colors.dart';
import '../repository/ai_coach_repository.dart';

class AiCoachView extends ConsumerStatefulWidget {
  const AiCoachView({super.key});

  @override
  ConsumerState<AiCoachView> createState() => _AiCoachViewState();
}

class _AiCoachViewState extends ConsumerState<AiCoachView> {
  final TextEditingController _chatController = TextEditingController();
  bool _isSending = false;

  // Akademisyen: 0 -> AI Soru Üretici & Asistan, 1 -> Kurumsal Soru Bankası (/api/QuestionBank)
  int _teacherModeTab = 0;
  bool _isLoadingBank = false;
  List<Map<String, dynamic>> _questionBank = [];
  List<Map<String, dynamic>> _lessons = [];

  int _activeRoadmapTasksCount = 0;
  int _todayFocusMinutes = 0;

  final List<Map<String, dynamic>> _messages = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _initByRole());
  }

  Future<void> _initByRole() async {
    final user = ref.read(ramSessionProvider);
    final isTeacher = user?.role == 'teacher';

    setState(() {
      _messages.clear();
      if (isTeacher) {
        _messages.add({
          'sender': 'ai',
          'title': 'Edu AI Akademisyen Asistanı & Soru Üretici 👨‍🏫',
          'body':
              'Hoş geldiniz Hocam! Kurumsal Soru Bankası (/api/QuestionBank) bağlantınız aktif.\n\n'
              '• Branş ve konu yazarak (örn: "Matematik Türev Zor") anında 4 şıklı sınav/ödev sorusu üretebilir ve tek tıkla Soru Bankası\'na kaydedebilirsiniz.\n'
              '• Üstteki "Soru Bankası" sekmesinden kurumdaki tüm soruları inceleyebilir veya yeni soru ekleyebilirsiniz.',
          'actionRoute': null,
          'actionLabel': null,
        });
      } else {
        _messages.add({
          'sender': 'ai',
          'title': 'Edu AI Koç & Planlayıcı 🤖',
          'body':
              'Merhaba! Yol Haritan ve Pomodoro/Etüt kayıtlarınla canlı bağlantım aktif.\n\n'
              '• Soru üretmek için: "Matematik Üslü Sayılar"\n'
              '• Yol haritana görev eklemek için: "Pazartesi Matematik Türev 30 soru ekle"\n'
              '• Çalışma süresi kaydetmek için: "45 dk Fizik çalıştım kaydet" yazabilirsin.',
          'actionRoute': null,
          'actionLabel': null,
        });
      }
    });

    if (isTeacher) {
      await _loadQuestionBank();
    } else {
      await _syncAiContextStats();
    }
  }

  Future<void> _loadQuestionBank() async {
    setState(() => _isLoadingBank = true);
    final bank = await ref.read(aiCoachRepositoryProvider).getQuestionBank();
    final lessons = await ref.read(schoolLookupRepositoryProvider).getLessons();
    if (!mounted) return;
    setState(() {
      _isLoadingBank = false;
      _questionBank = bank;
      _lessons = lessons;
    });
  }

  Future<void> _syncAiContextStats() async {
    final studentId = ref.read(ramSessionProvider)?.userId ?? 1;
    final repo = ref.read(aiCoachRepositoryProvider);
    final tasks = await repo.getStudentTasks(studentId);
    final focus = await repo.getStudentFocusStats(studentId);

    if (!mounted) return;
    setState(() {
      _activeRoadmapTasksCount = tasks.where((t) => t['isCompleted'] != true).length;
      _todayFocusMinutes = int.tryParse((focus?['todayMinutes'] ?? focus?['totalMinutes'] ?? '0').toString()) ?? 0;
    });
  }

  @override
  void dispose() {
    _chatController.dispose();
    super.dispose();
  }

  String? _detectDay(String lower) {
    const dayMap = {
      'pazartesi': 'Pazartesi',
      'salı': 'Salı',
      'sali': 'Salı',
      'çarşamba': 'Çarşamba',
      'carsamba': 'Çarşamba',
      'perşembe': 'Perşembe',
      'persembe': 'Perşembe',
      'cuma': 'Cuma',
      'cumartesi': 'Cumartesi',
      'pazar': 'Pazar',
    };
    for (final entry in dayMap.entries) {
      if (lower.contains(entry.key)) return entry.value;
    }
    return null;
  }

  String _detectLesson(String text) {
    const knownLessons = [
      'Matematik',
      'Fizik',
      'Kimya',
      'Biyoloji',
      'Türkçe',
      'Tarih',
      'Coğrafya',
      'Geometri',
      'Edebiyat',
    ];
    for (final l in knownLessons) {
      if (text.toLowerCase().contains(l.toLowerCase())) return l;
    }
    return 'Matematik';
  }

  Future<void> _sendPrompt([String? presetText]) async {
    final text = (presetText ?? _chatController.text).trim();
    if (text.isEmpty || _isSending) return;

    _chatController.clear();
    FocusScope.of(context).unfocus();

    final isTeacher = ref.read(ramSessionProvider)?.role == 'teacher';

    setState(() {
      _isSending = true;
      _messages.add({
        'sender': 'user',
        'title': isTeacher ? 'Akademisyen' : 'Sen',
        'body': text,
      });
    });

    final lower = text.toLowerCase();
    final repo = ref.read(aiCoachRepositoryProvider);
    final studentId = ref.read(ramSessionProvider)?.userId ?? 1;

    if (!isTeacher) {
      // 1. ÖĞRENCİ KOMUTU: POMODORO / ÇALIŞMA SÜRESİ KAYDETME
      final isFocusCommand = (lower.contains('dk') || lower.contains('dakika') || lower.contains('pomodoro') || lower.contains('odak') || lower.contains('çalıştım')) &&
          !lower.contains('soru');

      // 2. ÖĞRENCİ KOMUTU: YOL HARİTASINA GÖREV EKLEME
      final detectedDay = _detectDay(lower);
      final isRoadmapCommand = detectedDay != null ||
          lower.contains('yol harita') ||
          lower.contains('görev ekle') ||
          lower.contains('hedef ekle') ||
          lower.contains('planıma ekle') ||
          (lower.contains('soru') && lower.contains('ekle'));

      if (isFocusCommand) {
        final numMatch = RegExp(r'(\d+)').firstMatch(text);
        final duration = int.tryParse(numMatch?.group(1) ?? '45') ?? 45;
        final lesson = _detectLesson(text);

        await repo.saveFocusSession(
          studentId: studentId,
          lessonName: lesson,
          roomName: 'Edu AI Kaydı',
          durationMinutes: duration,
          isCompleted: true,
        );

        await _syncAiContextStats();
        if (!mounted) return;
        setState(() {
          _isSending = false;
          _todayFocusMinutes += duration;
          _messages.add({
            'sender': 'ai',
            'title': 'Pomodoro & Etüt Güncellendi ⏱️',
            'body': '$duration dakikalık "$lesson" çalışma kaydını doğrudan Pomodoro & Etüt geçmişine işledim.',
            'actionRoute': AppRoutes.focusTimer,
            'actionLabel': 'Pomodoro & Analizde Gör →',
          });
        });
        return;
      }

      if (isRoadmapCommand) {
        final day = detectedDay ?? 'Pazartesi';
        final numMatch = RegExp(r'(\d+)').firstMatch(text);
        final targetQ = int.tryParse(numMatch?.group(1) ?? '30') ?? 30;
        final lesson = _detectLesson(text);

        String cleanTopic = text
            .replaceAll(RegExp(r'\d+'), '')
            .replaceAll(RegExp(r'(pazartesi|salı|sali|çarşamba|carsamba|perşembe|persembe|cuma|cumartesi|pazar)', caseSensitive: false), '')
            .replaceAll(RegExp(r'(soru|ekle|görev|hedef|yol haritasına|yol haritama|planıma)', caseSensitive: false), '')
            .replaceAll(RegExp(lesson, caseSensitive: false), '')
            .trim();
        if (cleanTopic.isEmpty) cleanTopic = '$lesson Soru Çözümü';

        await repo.createStudentTask(
          studentId: studentId,
          dayOfWeek: day,
          title: cleanTopic,
          lessonName: lesson,
          targetQuestions: targetQ,
        );

        await _syncAiContextStats();
        if (!mounted) return;
        setState(() {
          _isSending = false;
          _activeRoadmapTasksCount++;
          _messages.add({
            'sender': 'ai',
            'title': 'Haftalık Yol Haritası Güncellendi 🗺️',
            'body': '$day gününe "$lesson - $cleanTopic" ($targetQ Soru) hedefini ekledim.',
            'actionRoute': AppRoutes.roadmap,
            'actionLabel': 'Haftalık Yol Haritasını Aç →',
          });
        });
        return;
      }
    }

    // 3. YAPAY ZEKA SORU ÜRETİCİ (POST /api/QuestionBank/ask-ai)
    final parts = text.split(' ');
    final lessonName = parts.first;
    final difficulty = lower.contains('zor') ? 'Zor' : (lower.contains('kolay') ? 'Kolay' : 'Orta');
    final topicName = parts.length > 1 ? parts.sublist(1).join(' ') : text;

    final result = await repo.askAiQuestion(
      lessonName: lessonName,
      topicName: topicName,
      difficulty: difficulty,
    );

    if (!mounted) return;

    setState(() {
      _isSending = false;
      if (result != null) {
        final qText = result['questionText']?.toString() ?? 'Soru üretildi.';
        final optA = result['optionA']?.toString() ?? '';
        final optB = result['optionB']?.toString() ?? '';
        final optC = result['optionC']?.toString() ?? '';
        final optD = result['optionD']?.toString() ?? '';
        final correct = result['correctOption']?.toString() ?? 'A';
        _messages.add({
          'sender': 'ai',
          'title': 'Edu AI Soru Üretici ($lessonName • $difficulty)',
          'body': '$qText\n\nA) $optA\nB) $optB\nC) $optC\nD) $optD\n\nDoğru Cevap: $correct',
          'generatedQuestion': {
            'questionText': qText,
            'optionA': optA,
            'optionB': optB,
            'optionC': optC,
            'optionD': optD,
            'correctOption': correct,
            'difficulty': difficulty,
          },
          'actionRoute': isTeacher ? null : AppRoutes.roadmap,
          'actionLabel': isTeacher ? null : 'Yol Haritasına Git →',
        });
        if (isTeacher) _loadQuestionBank();
      } else {
        _messages.add({
          'sender': 'ai',
          'title': 'Edu AI Asistan',
          'body': isTeacher
              ? '"$text" konusu için soru bankasına manuel soru eklemek isterseniz üstteki "Soru Bankası" sekmesini kullanabilirsiniz.'
              : '"$text" konusunu not aldım. Bu konuyu Haftalık Yol Haritana eklememi istersen "Pazartesi $text 25 soru ekle" yazabilirsin.',
          'actionRoute': isTeacher ? null : AppRoutes.roadmap,
          'actionLabel': isTeacher ? null : 'Yol Haritasına Git →',
        });
      }
    });
  }

  void _showAddQuestionToBankSheet() {
    final qController = TextEditingController();
    final aController = TextEditingController();
    final bController = TextEditingController();
    final cController = TextEditingController();
    final dController = TextEditingController();
    String correctOption = 'A';
    String difficulty = 'Orta';
    int? selectedLessonId = _lessons.isNotEmpty
        ? int.tryParse(_lessons.first['id']?.toString() ?? '1')
        : 1;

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
                Text('Kurumsal Soru Bankasına Ekle', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.text(sheetCtx))),
                const SizedBox(height: 4),
                Text('Soru doğrudan EYS Soru Bankası\'na (POST /api/QuestionBank) kaydedilir.', style: TextStyle(fontSize: 12, color: AppColors.subtext(sheetCtx))),
                const SizedBox(height: 14),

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
                const SizedBox(height: 10),

                TextField(
                  controller: qController,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Soru Metni', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),

                Row(
                  children: [
                    Expanded(child: TextField(controller: aController, decoration: const InputDecoration(labelText: 'A Şıkkı', border: OutlineInputBorder(), isDense: true))),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: bController, decoration: const InputDecoration(labelText: 'B Şıkkı', border: OutlineInputBorder(), isDense: true))),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: TextField(controller: cController, decoration: const InputDecoration(labelText: 'C Şıkkı', border: OutlineInputBorder(), isDense: true))),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: dController, decoration: const InputDecoration(labelText: 'D Şıkkı', border: OutlineInputBorder(), isDense: true))),
                  ],
                ),
                const SizedBox(height: 12),

                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Text('Doğru Şık: ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.text(sheetCtx))),
                        ...['A', 'B', 'C', 'D'].map((opt) => Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                label: Text(opt),
                                selected: correctOption == opt,
                                onSelected: (_) => setSheetState(() => correctOption = opt),
                              ),
                            )),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text('Zorluk: ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.text(sheetCtx))),
                    ...['Kolay', 'Orta', 'Zor'].map((dif) => Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(dif),
                            selected: difficulty == dif,
                            onSelected: (_) => setSheetState(() => difficulty = dif),
                          ),
                        )),
                  ],
                ),
                const SizedBox(height: 16),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      if (qController.text.trim().isEmpty) return;
                      final ok = await ref.read(aiCoachRepositoryProvider).createQuestion(
                            questionText: qController.text.trim(),
                            optionA: aController.text.trim(),
                            optionB: bController.text.trim(),
                            optionC: cController.text.trim(),
                            optionD: dController.text.trim(),
                            correctOption: correctOption,
                            lessonId: selectedLessonId ?? 1,
                            difficulty: difficulty,
                          );
                      if (!mounted || !sheetCtx.mounted) return;
                      Navigator.pop(sheetCtx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(ok ? 'Soru kurumsal soru bankasına eklendi!' : 'Soru eklenemedi.'),
                          backgroundColor: ok ? AppColors.statusSuccess : AppColors.statusError,
                        ),
                      );
                      if (ok) _loadQuestionBank();
                    },
                    icon: const Icon(Icons.save_rounded, color: Colors.white, size: 18),
                    label: const Text('Soru Bankasına Kaydet', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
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

  @override
  Widget build(BuildContext context) {
    final isKeyboardOpen = View.of(context).viewInsets.bottom > 0;
    final isDark = AppColors.isDark(context);
    final isTeacher = ref.watch(ramSessionProvider)?.role == 'teacher';

    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: AppBar(
        title: Row(
          children: [
            const Icon(Icons.auto_awesome, color: AppColors.interactiveBlue, size: 20),
            const SizedBox(width: 8),
            Text(
              isTeacher ? 'Edu AI & Soru Bankası' : 'Edu AI Asistan',
              style: TextStyle(color: AppColors.text(context), fontWeight: FontWeight.bold),
            ),
          ],
        ),
        backgroundColor: AppColors.card(context),
        elevation: 0,
        actions: [
          if (isTeacher && _teacherModeTab == 1)
            IconButton(
              tooltip: 'Yeni Soru Ekle',
              icon: const Icon(Icons.add_circle_outline, color: AppColors.interactiveBlue),
              onPressed: _showAddQuestionToBankSheet,
            ),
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
            icon: Icon(
              isTeacher && _teacherModeTab == 1 ? Icons.refresh : Icons.delete_sweep_outlined,
              color: AppColors.subtext(context),
            ),
            onPressed: () {
              if (isTeacher && _teacherModeTab == 1) {
                _loadQuestionBank();
              } else {
                setState(() {
                  if (_messages.length > 1) {
                    _messages.removeRange(1, _messages.length);
                  }
                });
              }
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          if (isTeacher)
            Container(
              color: AppColors.card(context),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppColors.subtle(context),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    _buildTeacherTopTab(context, 0, 'AI Soru Üretici', Icons.auto_awesome),
                    _buildTeacherTopTab(context, 1, 'Soru Bankası (${_questionBank.length})', Icons.library_books_rounded),
                  ],
                ),
              ),
            ),

          Expanded(
            child: (isTeacher && _teacherModeTab == 1)
                ? _buildQuestionBankManager(context)
                : _buildAiChatBody(context, isTeacher, isDark, isKeyboardOpen),
          ),
        ],
      ),
    );
  }

  Widget _buildTeacherTopTab(BuildContext context, int index, String label, IconData icon) {
    final isSelected = _teacherModeTab == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _teacherModeTab = index),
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
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: isSelected ? Colors.white : AppColors.subtext(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // AKADEMİSYEN: KURUMSAL SORU BANKASI YÖNETİMİ (/api/QuestionBank)
  // ===========================================================================
  Widget _buildQuestionBankManager(BuildContext context) {
    if (_isLoadingBank) {
      return const Center(child: CircularProgressIndicator(color: AppColors.interactiveBlue));
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Kayıtlı Sorular (${_questionBank.length})', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.text(context))),
              ElevatedButton.icon(
                onPressed: _showAddQuestionToBankSheet,
                icon: const Icon(Icons.add, size: 16, color: Colors.white),
                label: const Text('Yeni Soru Ekle', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.interactiveBlue,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 0,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _questionBank.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Text(
                      'Soru bankasında henüz kayıtlı soru bulunmuyor. "Yeni Soru Ekle" veya "AI Soru Üretici" ile soru ekleyebilirsiniz.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.subtext(context)),
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
                  itemCount: _questionBank.length,
                  itemBuilder: (context, idx) {
                    final q = _questionBank[idx];
                    final qId = int.tryParse((q['id'] ?? '').toString());
                    final diff = q['difficulty']?.toString() ?? 'Orta';
                    final lessonName = q['lessonName']?.toString() ?? 'Kurum Sorusu';
                    final correct = q['correctOption']?.toString() ?? 'A';

                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.card(context),
                        borderRadius: BorderRadius.circular(18),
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
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(color: AppColors.interactiveBlue.withAlpha(22), borderRadius: BorderRadius.circular(8)),
                                    child: Text(lessonName, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.interactiveBlue)),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(color: AppColors.statusWarning.withAlpha(22), borderRadius: BorderRadius.circular(8)),
                                    child: Text(diff, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.statusWarning)),
                                  ),
                                ],
                              ),
                              if (qId != null)
                                IconButton(
                                  icon: const Icon(Icons.delete_outline, color: AppColors.statusError, size: 20),
                                  onPressed: () async {
                                    final ok = await ref.read(aiCoachRepositoryProvider).deleteQuestion(qId);
                                    if (ok) _loadQuestionBank();
                                  },
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            q['questionText']?.toString() ?? '',
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.text(context)),
                          ),
                          const SizedBox(height: 10),
                          Text('A) ${q['optionA'] ?? ''}', style: TextStyle(fontSize: 12, color: AppColors.subtext(context))),
                          Text('B) ${q['optionB'] ?? ''}', style: TextStyle(fontSize: 12, color: AppColors.subtext(context))),
                          Text('C) ${q['optionC'] ?? ''}', style: TextStyle(fontSize: 12, color: AppColors.subtext(context))),
                          Text('D) ${q['optionD'] ?? ''}', style: TextStyle(fontSize: 12, color: AppColors.subtext(context))),
                          const SizedBox(height: 8),
                          Text('Doğru Cevap: $correct', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.statusSuccess)),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildAiChatBody(BuildContext context, bool isTeacher, bool isDark, bool isKeyboardOpen) {
    return Column(
      children: [
        if (_isSending)
          const LinearProgressIndicator(color: AppColors.interactiveBlue, minHeight: 2),

        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.card(context),
            border: Border(bottom: BorderSide(color: AppColors.border(context))),
          ),
          child: Row(
            children: [
              const Icon(Icons.bolt_rounded, size: 16, color: AppColors.interactiveBlue),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  isTeacher
                      ? 'Kurumsal Soru Bankası Bağlı • ${_questionBank.length} Kayıtlı Soru'
                      : 'AI Bağlantısı Aktif • $_activeRoadmapTasksCount Bekleyen Hedef • $_todayFocusMinutes dk Odak',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.subtext(context)),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),

        Expanded(
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            children: _messages
                .map((msg) => Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: _buildMessageBubble(context, msg, isTeacher),
                    ))
                .toList(),
          ),
        ),

        // SABİT ALT GİRİŞ ALANI (Mesajların üzerine binmez, klavye açılınca tam klavye üstüne oturur)
        Container(
          width: double.infinity,
          padding: EdgeInsets.only(top: 10, bottom: isKeyboardOpen ? 10 : 104),
          decoration: BoxDecoration(
            color: AppColors.bg(context),
            border: Border(top: BorderSide(color: AppColors.border(context))),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!isKeyboardOpen) ...[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  physics: const BouncingScrollPhysics(),
                  child: Row(
                    children: isTeacher
                        ? [
                            _buildSuggestionChip(context, 'Matematik Türev Zor Soru', Icons.auto_awesome),
                            _buildSuggestionChip(context, 'Fizik Manyetizma Orta Soru', Icons.bolt_outlined),
                            _buildSuggestionChip(context, 'Kimya Denge Soru', Icons.science_outlined),
                            _buildSuggestionChip(context, 'Türkçe Paragraf Soru', Icons.menu_book_outlined),
                          ]
                        : [
                            _buildSuggestionChip(context, 'Pazartesi Matematik Türev 30 soru ekle', Icons.add_task_rounded),
                            _buildSuggestionChip(context, '45 dk Fizik çalıştım kaydet', Icons.timer_outlined),
                            _buildSuggestionChip(context, 'Matematik Üslü Sayılar', Icons.quiz_outlined),
                            _buildSuggestionChip(context, 'Cuma Türkçe Paragraf 40 soru ekle', Icons.map_outlined),
                          ],
                  ),
                ),
                const SizedBox(height: 10),
              ],

              Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.card(context),
                  borderRadius: BorderRadius.circular(40),
                  border: Border.all(color: AppColors.border(context)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withAlpha(isDark ? 60 : 20),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    )
                  ],
                ),
                child: Row(
                  children: [
                    const Icon(Icons.auto_awesome_outlined, color: AppColors.interactiveBlue, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _chatController,
                        minLines: 1,
                        maxLines: 3,
                        style: TextStyle(fontSize: 14, color: AppColors.text(context)),
                        onSubmitted: (_) => _sendPrompt(),
                        decoration: InputDecoration(
                          hintText: isTeacher
                              ? 'Soru üretilecek ders ve konuyu yazın (örn: Matematik Türev)...'
                              : 'Soru iste, yol haritasına görev veya etüt ekle...',
                          hintStyle: TextStyle(color: AppColors.subtext(context), fontSize: 13),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(colors: [AppColors.interactiveBlue, Colors.blueAccent]),
                        shape: BoxShape.circle,
                      ),
                      child: IconButton(
                        icon: const Icon(Icons.arrow_upward, color: Colors.white, size: 20),
                        onPressed: _isSending ? null : () => _sendPrompt(),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMessageBubble(BuildContext context, Map<String, dynamic> msg, bool isTeacher) {
    final isAi = msg['sender'] == 'ai';
    final actionRoute = msg['actionRoute']?.toString();
    final actionLabel = msg['actionLabel']?.toString();
    final generatedQ = msg['generatedQuestion'] as Map<String, dynamic>?;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: isAi ? MainAxisAlignment.start : MainAxisAlignment.end,
      children: [
        if (isAi) ...[
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [AppColors.interactiveBlue, Colors.purpleAccent]),
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: AppColors.interactiveBlue.withAlpha(50), blurRadius: 12, offset: const Offset(0, 4))],
            ),
            child: const Icon(Icons.auto_awesome, color: Colors.white, size: 20),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isAi
                    ? [AppColors.interactiveBlue, Colors.purpleAccent]
                    : [AppColors.primary, AppColors.interactiveBlue],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: const BorderRadius.only(
                topRight: Radius.circular(18),
                bottomLeft: Radius.circular(18),
                bottomRight: Radius.circular(18),
              ),
            ),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.card(context),
                borderRadius: const BorderRadius.only(
                  topRight: Radius.circular(16),
                  bottomLeft: Radius.circular(16),
                  bottomRight: Radius.circular(16),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    msg['title']?.toString() ?? '',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.text(context)),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    msg['body']?.toString() ?? '',
                    style: TextStyle(fontSize: 14, color: AppColors.subtext(context), height: 1.45),
                  ),
                  if (isTeacher && generatedQ != null) ...[
                    const SizedBox(height: 12),
                    InkWell(
                      onTap: () => setState(() => _teacherModeTab = 1),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppColors.statusSuccess.withAlpha(22),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.statusSuccess.withAlpha(80)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.library_add_check_rounded, size: 15, color: AppColors.statusSuccess),
                            SizedBox(width: 6),
                            Text(
                              'Soru Bankasına Kaydedildi • Bankada Gör →',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.statusSuccess),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  if (actionRoute != null && actionLabel != null) ...[
                    const SizedBox(height: 12),
                    InkWell(
                      onTap: () => context.push(actionRoute),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppColors.interactiveBlue.withAlpha(22),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.interactiveBlue.withAlpha(70)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.check_circle_outline, size: 15, color: AppColors.interactiveBlue),
                            const SizedBox(width: 6),
                            Text(
                              actionLabel,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: AppColors.interactiveBlue,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSuggestionChip(BuildContext context, String text, IconData icon) {
    return GestureDetector(
      onTap: () => _sendPrompt(text),
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.card(context),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.border(context)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 14, color: AppColors.interactiveBlue),
            const SizedBox(width: 6),
            Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.text(context))),
          ],
        ),
      ),
    );
  }
}
