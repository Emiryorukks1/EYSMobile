// Dosyanın Amacı: Esnek süreleri olan, odak müzikleri barındıran,
// öğrencilerin "Ortak Çalışma Odaları"na katılabildiği, "Çevrimdışı Çalışma Ekle"
// özelliğiyle harici etütlerini kaydedebildiği ve Günlük/Haftalık çalışma grafiklerini
// görebildiği gelişmiş odak merkezi (/api/FocusSessions).

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/isar_manager.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../ui/theme/app_colors.dart';
import '../repository/ai_coach_repository.dart';

class FocusTimerView extends ConsumerStatefulWidget {
  const FocusTimerView({super.key});

  @override
  ConsumerState<FocusTimerView> createState() => _FocusTimerViewState();
}

class _FocusTimerViewState extends ConsumerState<FocusTimerView> with SingleTickerProviderStateMixin {
  int _activeTab = 0; // 0: Pomodoro & Odak Sayacı, 1: Çalışmalarım & Çevrimdışı Kayıt

  bool _isRunning = false;
  int _selectedMinutes = 25;
  String _selectedLesson = 'TYT Matematik';
  late int _secondsRemaining;
  Timer? _timer;
  late AnimationController _pulseController;

  // Ortak Oda Değişkenleri
  bool _isInRoom = false;
  String _activeRoomName = '';
  List<Map<String, dynamic>> _rooms = [];

  // Günlük & Haftalık İstatistikler (Sadece canlı API ve kullanıcının eklediği gerçek kayıtlar)
  int _todayMinutes = 0;
  int _weeklyMinutes = 0;
  int _completedSessionsCount = 0;
  final List<int> _weeklyDayMinutes = [0, 0, 0, 0, 0, 0, 0]; // Pzt..Paz

  final List<Map<String, dynamic>> _studyLogs = [];

  static const List<String> _lessonChoices = [
    'TYT Matematik',
    'AYT Matematik',
    'TYT Türkçe',
    'AYT Fizik',
    'AYT Kimya',
    'AYT Biyoloji',
    'Tarih & Coğrafya',
    'Genel Deneme / Etüt',
  ];

  static const List<String> _shortDays = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];

  final List<Map<String, dynamic>> _roomParticipants = [
    {'initials': 'AM', 'color': Colors.blue, 'isFocusing': true},
    {'initials': 'CK', 'color': Colors.purple, 'isFocusing': true},
    {'initials': 'ZB', 'color': Colors.orange, 'isFocusing': false},
    {'initials': 'EY', 'color': Colors.teal, 'isFocusing': true},
    {'initials': '+12', 'color': Colors.grey, 'isFocusing': true},
  ];

  @override
  void initState() {
    super.initState();
    _secondsRemaining = _selectedMinutes * 60;
    _pulseController = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat(reverse: true);
    _recalculateLocalTotals();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadDataFromApi());
  }

  void _recalculateLocalTotals() {
    final todaySum = _studyLogs
        .where((l) => l['day'] == 'Bugün')
        .fold<int>(0, (sum, l) => sum + ((l['minutes'] as int?) ?? 0));
    final weekBarSum = _weeklyDayMinutes.fold<int>(0, (sum, v) => sum + v);
    _todayMinutes = todaySum;
    _weeklyMinutes = weekBarSum + todaySum;
    _completedSessionsCount = _studyLogs.length;
  }

  Future<void> _loadDataFromApi() async {
    final repo = ref.read(aiCoachRepositoryProvider);
    final studentId = ref.read(ramSessionProvider)?.userId ?? 1;

    final apiRooms = await repo.getFocusRooms();
    final stats = await repo.getStudentFocusStats(studentId);

    if (!mounted) return;
    setState(() {
      if (apiRooms.isNotEmpty) {
        _rooms = apiRooms.map((r) {
          final mins = r['durationMinutes'] ?? r['defaultMinutes'] ?? 25;
          return {
            'name': r['name'] ?? r['roomName'] ?? 'Çalışma Odası',
            'duration': r['duration']?.toString() ?? '$mins dk',
            'participantCount': r['participantCount'] ?? r['activeUsers'] ?? 0,
            'isFocusing': r['isFocusing'] ?? true,
          };
        }).toList();
      }

      if (stats != null) {
        final apiToday = int.tryParse(stats['todayMinutes']?.toString() ?? '');
        final apiTotal = int.tryParse(stats['totalMinutes']?.toString() ?? stats['weeklyMinutes']?.toString() ?? '');
        final apiCount = int.tryParse(stats['totalSessions']?.toString() ?? stats['sessionCount']?.toString() ?? '');

        if (apiToday != null && apiToday > 0) _todayMinutes = apiToday;
        if (apiTotal != null && apiTotal > 0) _weeklyMinutes = apiTotal;
        if (apiCount != null && apiCount > 0) _completedSessionsCount = apiCount;

        final sessions = stats['recentSessions'] ?? stats['sessions'];
        if (sessions is List && sessions.isNotEmpty) {
          _studyLogs.clear();
          for (final s in sessions) {
            if (s is Map<String, dynamic>) {
              final roomName = s['roomName']?.toString() ?? 'Sanal Kütüphane';
              final isOffline = roomName.toLowerCase().contains('çevrimdışı') || roomName.toLowerCase().contains('offline');
              _studyLogs.add({
                'lesson': s['lessonName']?.toString() ?? 'Genel Çalışma',
                'topic': roomName,
                'minutes': int.tryParse(s['durationMinutes']?.toString() ?? '25') ?? 25,
                'type': isOffline ? 'Çevrimdışı Çalışma' : 'Pomodoro Seansı',
                'day': s['date']?.toString().split('T').first ?? 'Bugün',
                'isOffline': isOffline,
              });
            }
          }
        }
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  void _changeDuration(int minutes) {
    if (_isRunning || _isInRoom) return;
    setState(() {
      _selectedMinutes = minutes;
      _secondsRemaining = minutes * 60;
    });
  }

  void _toggleTimer() {
    setState(() => _isRunning = !_isRunning);

    if (_isRunning) {
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (_secondsRemaining > 0) {
          setState(() => _secondsRemaining--);
        } else {
          _timer?.cancel();
          setState(() => _isRunning = false);
          _saveAndShowCompleteDialog();
        }
      });
    } else {
      _timer?.cancel();
    }
  }

  String get _formattedTime {
    int minutes = _secondsRemaining ~/ 60;
    int seconds = _secondsRemaining % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  Future<void> _saveAndShowCompleteDialog() async {
    final studentId = ref.read(ramSessionProvider)?.userId ?? 1;
    final room = _isInRoom && _activeRoomName.isNotEmpty ? _activeRoomName : 'Sanal Kütüphane';
    await ref.read(aiCoachRepositoryProvider).saveFocusSession(
          studentId: studentId,
          lessonName: _selectedLesson,
          roomName: room,
          durationMinutes: _selectedMinutes,
          isCompleted: true,
        );
    if (!mounted) return;
    setState(() {
      _studyLogs.insert(0, {
        'lesson': _selectedLesson,
        'topic': room,
        'minutes': _selectedMinutes,
        'type': 'Pomodoro Seansı',
        'day': 'Bugün',
        'isOffline': false,
      });
      _todayMinutes += _selectedMinutes;
      _weeklyMinutes += _selectedMinutes;
      _completedSessionsCount++;
    });
    _showSessionCompleteDialog();
  }

  // ===========================================================================
  // ÇEVRİMDIŞI ÇALIŞMA EKLEME PENCERESİ (POST /api/FocusSessions)
  // ===========================================================================
  void _showAddOfflineStudySheet() {
    String chosenLesson = _selectedLesson;
    final topicController = TextEditingController();
    final durationController = TextEditingController(text: '45');
    final questionsController = TextEditingController(text: '30');
    String chosenDay = 'Bugün';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1E293B),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(sheetCtx).viewInsets.bottom,
            left: 24,
            right: 24,
            top: 20,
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
                    decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                const SizedBox(height: 18),
                const Row(
                  children: [
                    Icon(Icons.offline_pin_rounded, color: Colors.amber, size: 22),
                    SizedBox(width: 8),
                    Text(
                      'Çevrimdışı Çalışma Ekle',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Telefon kullanmadan yaptığınız kütüphane, dershane veya bireysel etüt çalışmalarınızı kaydedin.',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
                const SizedBox(height: 18),

                // Ders Seçimi
                const Text('Çalışılan Ders', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F172A),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      isExpanded: true,
                      dropdownColor: const Color(0xFF0F172A),
                      value: chosenLesson,
                      items: _lessonChoices.map((l) {
                        return DropdownMenuItem(
                          value: l,
                          child: Text(l, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
                        );
                      }).toList(),
                      onChanged: (v) {
                        if (v != null) setSheetState(() => chosenLesson = v);
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Konu / Açıklama
                TextField(
                  controller: topicController,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  decoration: InputDecoration(
                    labelText: 'Konu veya Çalışma Notu (Örn: Paragraf Denemesi)',
                    labelStyle: const TextStyle(color: Colors.white60, fontSize: 13),
                    filled: true,
                    fillColor: const Color(0xFF0F172A),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 14),

                // Hızlı Süre Seçimi + Manuel Dakika & Soru Sayısı
                const Text('Çalışma Süresi (Dakika)', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Row(
                  children: [30, 45, 60, 90, 120].map((m) {
                    final isCurrent = durationController.text.trim() == '$m';
                    return Expanded(
                      child: GestureDetector(
                        onTap: () => setSheetState(() => durationController.text = '$m'),
                        child: Container(
                          margin: const EdgeInsets.only(right: 6),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: isCurrent ? AppColors.interactiveBlue : const Color(0xFF0F172A),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: isCurrent ? AppColors.interactiveBlue : Colors.white12),
                          ),
                          child: Text(
                            '$m dk',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: isCurrent ? Colors.white : Colors.white70,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),

                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: durationController,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                        decoration: InputDecoration(
                          labelText: 'Süre (dk)',
                          labelStyle: const TextStyle(color: Colors.white60, fontSize: 12),
                          prefixIcon: const Icon(Icons.timer_outlined, color: AppColors.interactiveBlue, size: 18),
                          filled: true,
                          fillColor: const Color(0xFF0F172A),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: questionsController,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                        decoration: InputDecoration(
                          labelText: 'Çözülen Soru',
                          labelStyle: const TextStyle(color: Colors.white60, fontSize: 12),
                          prefixIcon: const Icon(Icons.quiz_outlined, color: Colors.amber, size: 18),
                          filled: true,
                          fillColor: const Color(0xFF0F172A),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Gün Seçimi
                Row(
                  children: ['Bugün', 'Dün', 'Bu Hafta'].map((d) {
                    final selected = chosenDay == d;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(d),
                        selected: selected,
                        selectedColor: AppColors.interactiveBlue,
                        backgroundColor: const Color(0xFF0F172A),
                        labelStyle: TextStyle(color: selected ? Colors.white : Colors.white70, fontWeight: FontWeight.bold, fontSize: 12),
                        onSelected: (_) => setSheetState(() => chosenDay = d),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 20),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      final mins = int.tryParse(durationController.text.trim()) ?? 45;
                      final qCount = int.tryParse(questionsController.text.trim()) ?? 0;
                      final topicText = topicController.text.trim().isNotEmpty
                          ? '${topicController.text.trim()} ($qCount Soru)'
                          : 'Çevrimdışı Etüt ($qCount Soru)';
                      final studentId = ref.read(ramSessionProvider)?.userId ?? 1;

                      final ok = await ref.read(aiCoachRepositoryProvider).saveFocusSession(
                            studentId: studentId,
                            lessonName: chosenLesson,
                            roomName: 'Çevrimdışı: $topicText',
                            durationMinutes: mins,
                            isCompleted: true,
                          );

                      if (!mounted || !sheetCtx.mounted) return;
                      Navigator.pop(sheetCtx);

                      setState(() {
                        _studyLogs.insert(0, {
                          'lesson': chosenLesson,
                          'topic': topicText,
                          'minutes': mins,
                          'type': 'Çevrimdışı Çalışma',
                          'day': chosenDay,
                          'isOffline': true,
                        });
                        if (chosenDay == 'Bugün') {
                          _todayMinutes += mins;
                          _weeklyDayMinutes[6] += mins;
                        }
                        _weeklyMinutes += mins;
                        _completedSessionsCount++;
                      });

                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            ok
                                ? '$mins dk çevrimdışı çalışma EYS profilinize kaydedildi!'
                                : '$mins dk çevrimdışı çalışma çalışma günlüğünüze eklendi!',
                          ),
                          backgroundColor: AppColors.statusSuccess,
                        ),
                      );
                    },
                    icon: const Icon(Icons.save_rounded, color: Colors.white, size: 18),
                    label: const Text(
                      'Çevrimdışı Çalışmayı Kaydet',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.interactiveBlue,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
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

  void _showSessionCompleteDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text('Harika Odaklanma! 🎉', style: TextStyle(color: Colors.white, fontSize: 18)),
        content: Text(
          _isInRoom
              ? 'Oda seansı tamamlandı ve EYS profiline kaydedildi.'
              : '$_selectedMinutes dakikalık $_selectedLesson odak seansın EYS profiline kaydedildi.',
          style: const TextStyle(color: Colors.white70, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Tamam', style: TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold)),
          )
        ],
      ),
    );
  }

  void _showRoomsSheet() {
    final codeController = TextEditingController();
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E293B),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) => Container(
        padding: const EdgeInsets.all(24),
        height: MediaQuery.of(context).size.height * 0.65,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Birlikte Çalışma Odaları', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
            const SizedBox(height: 8),
            const Text('Arkadaşlarınla veya kurumdaki diğer öğrencilerle eşzamanlı çalış.', style: TextStyle(color: Colors.white70, fontSize: 13)),
            const SizedBox(height: 24),

            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: Colors.black.withAlpha(50),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withAlpha(20)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.lock_outline, color: Colors.white54, size: 18),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: codeController,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        hintText: 'Özel Oda Kodu (Örn: MAT44)',
                        hintStyle: TextStyle(color: Colors.white54, fontSize: 13),
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      final code = codeController.text.trim().toUpperCase();
                      if (code.isEmpty) return;
                      Navigator.pop(context);
                      setState(() {
                        _isInRoom = true;
                        _activeRoomName = 'Özel Oda ($code)';
                        _isRunning = false;
                        _selectedMinutes = 25;
                        _secondsRemaining = 25 * 60;
                      });
                    },
                    child: const Text('Katıl', style: TextStyle(color: Colors.blueAccent, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            const Text('Kurum Odaları (Canlı)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white)),
            const SizedBox(height: 12),

            Expanded(
              child: ListView(
                physics: const BouncingScrollPhysics(),
                children: _rooms.map((r) {
                  return _buildRoomCard(
                    r['name']?.toString() ?? 'Oda',
                    r['duration']?.toString() ?? '25 dk',
                    int.tryParse(r['participantCount']?.toString() ?? '0') ?? 0,
                    r['isFocusing'] == true,
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRoomCard(String name, String duration, int count, bool isFocusing) {
    return GestureDetector(
      onTap: () {
        Navigator.pop(context);
        final parsedMinutes = int.tryParse(duration.split(' ').first) ?? 25;
        setState(() {
          _isInRoom = true;
          _activeRoomName = name;
          _isRunning = false;
          _selectedMinutes = parsedMinutes;
          _secondsRemaining = _selectedMinutes * 60;
        });
        if (isFocusing) _toggleTimer();
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Colors.white.withAlpha(10), borderRadius: BorderRadius.circular(16)),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isFocusing ? Colors.greenAccent.withAlpha(20) : Colors.orangeAccent.withAlpha(20),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.groups, color: isFocusing ? Colors.greenAccent : Colors.orangeAccent),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(Icons.person, size: 12, color: Colors.white.withAlpha(150)),
                      const SizedBox(width: 4),
                      Text('$count Kişi', style: TextStyle(color: Colors.white.withAlpha(150), fontSize: 11)),
                      const SizedBox(width: 12),
                      Icon(Icons.timer, size: 12, color: Colors.white.withAlpha(150)),
                      const SizedBox(width: 4),
                      Text(duration, style: TextStyle(color: Colors.white.withAlpha(150), fontSize: 11)),
                    ],
                  )
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: isFocusing ? Colors.greenAccent.withAlpha(20) : Colors.orangeAccent.withAlpha(20),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                isFocusing ? 'Çalışıyor' : 'Molada',
                style: TextStyle(
                  color: isFocusing ? Colors.greenAccent : Colors.orangeAccent,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddOfflineStudySheet,
        backgroundColor: AppColors.interactiveBlue,
        icon: const Icon(Icons.add_task_rounded, color: Colors.white),
        label: const Text(
          'Çevrimdışı Çalışma Ekle',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
        ),
      ),
      body: Stack(
        children: [
          Positioned(
            top: MediaQuery.of(context).size.height * 0.2,
            left: -100,
            right: -100,
            child: Container(
              height: 400,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: Colors.blueAccent.withAlpha(20), blurRadius: 150, spreadRadius: 50)],
              ),
            ),
          ),

          SafeArea(
            child: Column(
              children: [
                // Üst Bar
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 6.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.white70),
                        onPressed: () => safePopOrDashboard(context),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(color: Colors.white.withAlpha(20), borderRadius: BorderRadius.circular(20)),
                        child: Row(
                          children: [
                            const Icon(Icons.headset, color: Colors.white70, size: 14),
                            const SizedBox(width: 8),
                            Text(
                              _isInRoom ? 'Ortak Oda' : 'Sanal Kütüphane & Etüt',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      Row(
                        children: [
                          IconButton(
                            tooltip: isDark ? 'Açık Temaya Geç' : 'Koyu Temaya Geç',
                            icon: Icon(
                              isDark ? Icons.light_mode_rounded : Icons.dark_mode_outlined,
                              color: isDark ? Colors.amber : Colors.white70,
                              size: 20,
                            ),
                            onPressed: () {
                              ref.read(themeModeProvider.notifier).state =
                                  isDark ? ThemeMode.light : ThemeMode.dark;
                            },
                          ),
                          IconButton(
                            icon: const Icon(Icons.groups_outlined, color: Colors.white70),
                            onPressed: _showRoomsSheet,
                            tooltip: 'Çalışma Odaları',
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Üst Sekme Seçici: [Pomodoro Sayacı] vs [Günlük & Haftalık Çalışmalarım]
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(15),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    children: [
                      _buildTopModeTab(0, 'Pomodoro Sayacı', Icons.timer_outlined),
                      _buildTopModeTab(1, 'Günlük & Haftalık Analiz', Icons.bar_chart_rounded),
                    ],
                  ),
                ),

                Expanded(
                  child: _activeTab == 0
                      ? _buildTimerTab()
                      : _buildStudyAnalyticsTab(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopModeTab(int index, String label, IconData icon) {
    final isSelected = _activeTab == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _activeTab = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.interactiveBlue : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: isSelected ? Colors.white : Colors.white60),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: isSelected ? Colors.white : Colors.white60,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // SEKME 0: POMODORO SAYACI
  // ===========================================================================
  Widget _buildTimerTab() {
    return Column(
      children: [
        const SizedBox(height: 10),

        // Günlük & Haftalık Hızlı Özet Bandı
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
            decoration: BoxDecoration(
              color: Colors.white.withAlpha(12),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withAlpha(18)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildMiniStat('Bugün Çalışılan', '$_todayMinutes dk', Colors.greenAccent),
                Container(width: 1, height: 24, color: Colors.white24),
                _buildMiniStat('Bu Hafta Toplam', '$_weeklyMinutes dk', Colors.amber),
                Container(width: 1, height: 24, color: Colors.white24),
                _buildMiniStat('Tamamlanan', '$_completedSessionsCount Etüt', Colors.lightBlueAccent),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        if (_isInRoom)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.blueAccent.withAlpha(20),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.blueAccent.withAlpha(50)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.wifi_tethering, color: Colors.blueAccent, size: 16),
                const SizedBox(width: 8),
                Text(_activeRoomName, style: const TextStyle(color: Colors.blueAccent, fontWeight: FontWeight.bold, fontSize: 13)),
                const SizedBox(width: 12),
                GestureDetector(
                  onTap: () {
                    setState(() {
                      _isInRoom = false;
                      _isRunning = false;
                      _timer?.cancel();
                    });
                  },
                  child: const Icon(Icons.exit_to_app, color: Colors.white70, size: 16),
                )
              ],
            ),
          )
        else
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildDurationChip(15, '15 dk'),
              const SizedBox(width: 8),
              _buildDurationChip(25, '25 dk'),
              const SizedBox(width: 8),
              _buildDurationChip(45, '45 dk'),
              const SizedBox(width: 8),
              _buildDurationChip(60, '60 dk'),
            ],
          ),

        const Spacer(flex: 1),

        // Dairesel Sayaç
        Stack(
          alignment: Alignment.center,
          children: [
            SizedBox(
              width: 240,
              height: 240,
              child: CircularProgressIndicator(
                value: _secondsRemaining / (_selectedMinutes * 60),
                strokeWidth: 5,
                backgroundColor: Colors.white.withAlpha(12),
                valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
              ),
            ),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  _formattedTime,
                  style: const TextStyle(fontSize: 62, fontWeight: FontWeight.w300, color: Colors.white, letterSpacing: -2),
                ),
                const SizedBox(height: 4),
                Text(
                  _isInRoom ? 'Oda ile Senkronize' : '$_selectedLesson • $_selectedMinutes Dk',
                  style: TextStyle(fontSize: 12, color: Colors.white.withAlpha(170), letterSpacing: 0.5),
                ),
              ],
            )
          ],
        ),

        const Spacer(flex: 1),

        if (_isInRoom)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32.0, vertical: 12.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: _roomParticipants.map((p) {
                return Container(
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: p['isFocusing'] ? Colors.greenAccent : Colors.orangeAccent, width: 2),
                    boxShadow: p['isFocusing'] ? [BoxShadow(color: Colors.greenAccent.withAlpha(40), blurRadius: 8)] : [],
                  ),
                  child: CircleAvatar(
                    radius: 16,
                    backgroundColor: p['color'],
                    child: Text(p['initials'], style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                  ),
                );
              }).toList(),
            ),
          ),

        // Başlat / Duraklat Butonu
        GestureDetector(
          onTap: _toggleTimer,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            padding: const EdgeInsets.symmetric(horizontal: 42, vertical: 16),
            decoration: BoxDecoration(
              color: _isRunning ? Colors.white.withAlpha(20) : Colors.white,
              borderRadius: BorderRadius.circular(40),
              boxShadow: _isRunning ? [] : [BoxShadow(color: Colors.white.withAlpha(50), blurRadius: 30, offset: const Offset(0, 10))],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(_isRunning ? Icons.pause : Icons.play_arrow, color: _isRunning ? Colors.white : const Color(0xFF0F172A), size: 24),
                const SizedBox(width: 10),
                Text(
                  _isRunning ? 'DURAKLAT' : 'ODAK BAŞLAT',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: _isRunning ? Colors.white : const Color(0xFF0F172A),
                    letterSpacing: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ),

        const Spacer(flex: 1),

        // Ambiyans Ses Çubuğu
        Container(
          margin: const EdgeInsets.fromLTRB(24, 0, 24, 80),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.black.withAlpha(60),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: Colors.white.withAlpha(15)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: Colors.white.withAlpha(20), shape: BoxShape.circle),
                child: const Icon(Icons.music_note, color: Colors.white, size: 16),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Lo-Fi Chill & Kütüphane Ambiyansı', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                    Text('Çalıyor: Yağmur & Odak Frekansı', style: TextStyle(color: Colors.white54, fontSize: 11)),
                  ],
                ),
              ),
              if (_isRunning)
                FadeTransition(opacity: _pulseController, child: const Icon(Icons.equalizer, color: Colors.greenAccent, size: 18)),
            ],
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // SEKME 1: GÜNLÜK & HAFTALIK ÇALIŞMA ANALİZİ + ÇEVRİMDIŞI ÇALIŞMA GÜNLÜĞÜ
  // ===========================================================================
  Widget _buildStudyAnalyticsTab() {
    const int dailyGoalMinutes = 180;
    final double dailyProgress = (_todayMinutes / dailyGoalMinutes).clamp(0.0, 1.0);
    final int maxDayVal = _weeklyDayMinutes.reduce((a, b) => a > b ? a : b).clamp(60, 300);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 100),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. GÜNLÜK HEDEF VE ÇEVRİMDIŞI EKLEME KARTI
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1D4ED8), Color(0xFF1E293B)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white.withAlpha(25)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: Colors.white.withAlpha(24), borderRadius: BorderRadius.circular(12)),
                      child: const Text('GÜNLÜK & HAFTALIK PERFORMANS', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.6)),
                    ),
                    const Icon(Icons.insights_rounded, color: Colors.amber, size: 22),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Bugünkü Toplam Çalışma', style: TextStyle(color: Colors.white70, fontSize: 12)),
                        const SizedBox(height: 4),
                        Text(
                          '$_todayMinutes dk / $dailyGoalMinutes dk Hedef',
                          style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(color: Colors.greenAccent.withAlpha(30), borderRadius: BorderRadius.circular(14)),
                      child: Text(
                        '%${(dailyProgress * 100).round()}',
                        style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: LinearProgressIndicator(
                    value: dailyProgress,
                    minHeight: 8,
                    backgroundColor: Colors.white24,
                    color: Colors.greenAccent,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _buildMiniStat('Haftalık Süre', '${(_weeklyMinutes / 60).toStringAsFixed(1)} Saat', Colors.white),
                    _buildMiniStat('Toplam Etüt', '$_completedSessionsCount Kayıt', Colors.amber),
                    _buildMiniStat(
                      'Çevrimdışı',
                      '${_studyLogs.where((l) => l['isOffline'] == true).length} Etüt',
                      Colors.lightBlueAccent,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // 2. HAFTALIK ÇALIŞMA GRAFİĞİ (Pazartesi - Pazar)
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: Colors.white.withAlpha(18)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Haftalık Çalışma Dağılımı (Dk)', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold)),
                    Text('Son 7 Gün', style: TextStyle(color: Colors.white60, fontSize: 12)),
                  ],
                ),
                const SizedBox(height: 18),
                SizedBox(
                  height: 130,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: List.generate(7, (i) {
                      final mins = i == 6 ? _todayMinutes : _weeklyDayMinutes[i];
                      final ratio = (mins / maxDayVal).clamp(0.08, 1.0);
                      final isToday = i == 6;
                      return Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            '$mins',
                            style: TextStyle(
                              color: isToday ? Colors.greenAccent : Colors.white70,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            width: 26,
                            height: 82 * ratio,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: isToday
                                    ? [Colors.greenAccent, AppColors.statusSuccess]
                                    : [AppColors.interactiveBlue, const Color(0xFF1D4ED8)],
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                              ),
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            isToday ? 'Bugün' : _shortDays[i],
                            style: TextStyle(
                              color: isToday ? Colors.greenAccent : Colors.white60,
                              fontSize: 11,
                              fontWeight: isToday ? FontWeight.bold : FontWeight.normal,
                            ),
                          ),
                        ],
                      );
                    }),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // 3. GÜNLÜK & ÇEVRİMDIŞI ÇALIŞMA GEÇMİŞİ LİSTESİ
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Kaydedilen Çalışmalar (Pomodoro & Çevrimdışı)',
                style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
              ),
              TextButton.icon(
                onPressed: _showAddOfflineStudySheet,
                icon: const Icon(Icons.add, size: 15, color: Colors.amber),
                label: const Text('Ekle', style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 12)),
              ),
            ],
          ),
          const SizedBox(height: 8),

          ..._studyLogs.map((log) {
            final isOffline = log['isOffline'] == true;
            final badgeColor = isOffline ? Colors.amber : Colors.greenAccent;
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF1E293B),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white.withAlpha(18)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: badgeColor.withAlpha(24),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      isOffline ? Icons.menu_book_rounded : Icons.timer_rounded,
                      color: badgeColor,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              log['lesson'].toString(),
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: badgeColor.withAlpha(24),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                log['type'].toString(),
                                style: TextStyle(color: badgeColor, fontSize: 10, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${log['topic']} • ${log['day']}',
                          style: const TextStyle(color: Colors.white60, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${log['minutes']} dk',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildMiniStat(String label, String value, Color valueColor) {
    return Column(
      children: [
        Text(value, style: TextStyle(color: valueColor, fontWeight: FontWeight.bold, fontSize: 15)),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(color: Colors.white60, fontSize: 11)),
      ],
    );
  }

  Widget _buildDurationChip(int minutes, String label) {
    final isSelected = _selectedMinutes == minutes;
    return GestureDetector(
      onTap: () => _changeDuration(minutes),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? Colors.white : Colors.white.withAlpha(10),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? const Color(0xFF0F172A) : Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
      ),
    );
  }
}
