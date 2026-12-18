import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/database/entities/user_session.dart';
import '../../../core/database/isar_manager.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/school_lookup_repository.dart';
import '../../../core/router/app_router.dart';
import '../../../core/session/session_manager.dart';
import '../../../core/theme/app_theme.dart';
import '../../../ui/theme/app_colors.dart';

import '../../ai_coach/repository/ai_coach_repository.dart';
import '../../ai_coach/view/ai_coach_view.dart';
import '../../assignments/repository/assignment_repository.dart';
import '../../attendance/repository/attendance_repository.dart';
import '../../auth/repository/auth_repository.dart';
import '../../coaching/repository/coaching_repository.dart';
import '../../exams/repository/exam_repository.dart';
import '../../profile/view/profile_view.dart';
import '../repository/announcement_repository.dart';
import '../../schedule/repository/schedule_repository.dart';

class DashboardView extends ConsumerStatefulWidget {
  const DashboardView({super.key});

  @override
  ConsumerState<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends ConsumerState<DashboardView> {
  int _selectedIndex = 0;
  int _selectedDayFilter = 0; // 0: Tümü / Bugün, 1..6: Pzt..Cmt

  static const List<String> _dayLabels = [
    'Bugün',
    'Pazartesi',
    'Salı',
    'Çarşamba',
    'Perşembe',
    'Cuma',
    'Cumartesi',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncUserProfileIfNeeded());
  }

  String _formatCleanFullName(String? rawName, String? email, bool isTeacher) {
    final cached = AuthRepository.getCachedFullName(email);
    if (cached != null && cached.trim().isNotEmpty && !cached.contains('@')) {
      return cached.trim();
    }
    if (rawName != null && rawName.trim().isNotEmpty && !rawName.contains('@')) {
      final clean = rawName.trim();
      final emailLocal = email != null && email.contains('@')
          ? email.split('@').first.replaceAll(RegExp(r'[._\-]+'), ' ').trim().toLowerCase()
          : '';
      // Eski sürümden kalma "email ön eki" tahminini isim olarak gösterme.
      if (emailLocal.isEmpty || clean.toLowerCase() != emailLocal) {
        return clean;
      }
    }
    return isTeacher ? 'Akademisyen' : 'Öğrenci';
  }

  Future<void> _syncUserProfileIfNeeded() async {
    final user = ref.read(ramSessionProvider);
    if (user == null) return;
    final diskCachedName = await AuthRepository.loadCachedFullName(user.email);
    final hasCleanName = (diskCachedName != null && diskCachedName.trim().isNotEmpty) ||
        (user.fullName != null &&
            user.fullName!.trim().isNotEmpty &&
            !user.fullName!.contains('@') &&
            user.fullName != user.email &&
            user.fullName!.trim().contains(' '));
    if (hasCleanName && user.userId != null) return;

    final me = await ref.read(authRepositoryProvider).getMe();
    final meFirst = me?['firstName']?.toString().trim() ?? '';
    final meLast = me?['lastName']?.toString().trim() ?? '';
    final meCombined = '$meFirst $meLast'.trim();
    final rawMeName = me?['fullName']?.toString() ??
        me?['name']?.toString() ??
        (meCombined.isNotEmpty ? meCombined : null);
    String? resolvedName = (rawMeName != null && rawMeName.trim().isNotEmpty && !rawMeName.contains('@'))
        ? rawMeName.trim()
        : diskCachedName;

    final studentId = int.tryParse((me?['studentId'] ?? me?['relatedStudentId'] ?? '').toString());
    final teacherId = int.tryParse((me?['teacherId'] ?? me?['relatedTeacherId'] ?? '').toString());
    final cachedEntityId = AuthRepository.getCachedEntityId(user.email);

    // ÖNEMLİ: AppUser.id (me['id']) kesinlikle studentId veya teacherId yerine KULLANILMAZ!
    // Sadece gerçek studentId veya teacherId varsa ilgili kişi tablosundan isim sorgulanır.
    final effectiveEntityId = studentId ?? teacherId ?? cachedEntityId;
    final effectiveRole = me?['role']?.toString().toLowerCase() ?? user.role;

    if ((resolvedName == null || resolvedName.isEmpty || resolvedName.contains('@')) && effectiveEntityId != null) {
      try {
        final apiClient = ref.read(apiClientProvider);
        final endpoint = effectiveRole == 'teacher' ? '/Teachers/$effectiveEntityId' : '/Students/$effectiveEntityId';
        final res = await apiClient.get(endpoint);
        if (ApiClient.isResponseSuccess(res)) {
          final data = ApiClient.unwrapData(res.data);
          if (data is Map<String, dynamic>) {
            final fn = data['fullName']?.toString() ??
                '${data['firstName'] ?? ''} ${data['lastName'] ?? ''}'.trim();
            if (fn.isNotEmpty && !fn.contains('@')) {
              resolvedName = fn;
            }
          }
        }
      } catch (_) {}
    }

    if (resolvedName != null && resolvedName.trim().isNotEmpty && !resolvedName.contains('@')) {
      await AuthRepository.saveLocalFullName(user.email, resolvedName);
    }

    if (!mounted) return;
    final cleanFullName = (resolvedName != null && resolvedName.trim().isNotEmpty && !resolvedName.contains('@'))
        ? resolvedName.trim()
        : null;

    final updated = UserSession()
      ..email = me?['username']?.toString() ?? user.email
      ..token = user.token
      ..fullName = cleanFullName ?? (hasCleanName ? user.fullName : null)
      ..userId = effectiveEntityId
      ..role = effectiveRole;

    await ref.read(sessionManagerProvider).save(updated);
  }

  Widget _buildBody(UserSession user, bool isTeacher) {
    switch (_selectedIndex) {
      case 1:
        return _buildAcademicTab(user, isTeacher);
      case 2:
        return const AiCoachView();
      case 3:
        return const ProfileView();
      case 0:
      default:
        return isTeacher ? _buildTeacherHomeTab(user) : _buildStudentHomeTab(user);
    }
  }

  @override
  Widget build(BuildContext context) {
    final UserSession? user = ref.watch(ramSessionProvider);

    if (user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator(color: AppColors.primary)));
    }

    final isTeacher = user.role == 'teacher';
    final isKeyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;

    return Scaffold(
      backgroundColor: AppColors.bg(context),
      extendBody: !isKeyboardOpen,
      body: _buildBody(user, isTeacher),
      bottomNavigationBar: isKeyboardOpen ? null : _buildFloatingBottomBar(context),
    );
  }

  // ===========================================================================
  // ÜST PORTAL BARI (Tema Değiştirici + Bildirimler + Hızlı Menü)
  // ===========================================================================
  Widget _buildPortalHeader(bool isTeacher) {
    final isDark = AppColors.isDark(context);
    return Container(
      color: AppColors.card(context),
      padding: const EdgeInsets.only(top: 44, left: 12, right: 12, bottom: 12),
      child: Row(
        children: [
          IconButton(
            icon: Icon(Icons.menu_rounded, color: AppColors.text(context)),
            onPressed: () => _showQuickMenuSheet(isTeacher),
          ),
          const SizedBox(width: 4),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              gradient: isTeacher ? AppColors.teacherGradient : AppColors.primaryGradient,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(isTeacher ? Icons.cast_for_education : Icons.school, color: Colors.white, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'EDUPULSE',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.subtext(context), letterSpacing: 0.8),
                ),
                Text(
                  isTeacher ? 'Akademisyen Portalı' : 'Öğrenci Portalı',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.text(context)),
                ),
              ],
            ),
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
            icon: const Icon(Icons.notifications_rounded, color: AppColors.statusWarning),
            onPressed: _showNotificationsSheet,
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 1. ÖĞRENCİ ANA SAYFASI (Zengin, Boşluksuz, Yeni Timeline Ders Programlı)
  // ===========================================================================
  Widget _buildStudentHomeTab(UserSession user) {
    final targetDate = DateTime(2027, 6, 19);
    final now = DateTime.now();
    final int daysLeft = targetDate.difference(now).inDays > 0 ? targetDate.difference(now).inDays : 0;
    final double safeProgress = ((280 - daysLeft) / 280.0).clamp(0.0, 1.0);

    final uid = user.userId ?? 1;
    final announcementsFuture = ref.watch(announcementRepositoryProvider).getAnnouncements();
    final schedulesFuture = ref.watch(scheduleRepositoryProvider).getSchedules();
    final seasonFuture = ref.watch(schoolLookupRepositoryProvider).getActiveSeasonName();
    final dashboardFuture = ref.watch(examRepositoryProvider).getStudentDashboard(uid);
    final attendanceFuture = ref.watch(attendanceRepositoryProvider).getStudentHistory(uid);
    final focusFuture = ref.watch(aiCoachRepositoryProvider).getStudentFocusStats(uid);
    final scoreHistoryFuture = ref.watch(examRepositoryProvider).getStudentScoreHistory(uid);

    final displayName = _formatCleanFullName(user.fullName, user.email, false);

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 120),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildPortalHeader(false),
          Container(
            padding: const EdgeInsets.fromLTRB(24, 22, 24, 24),
            decoration: const BoxDecoration(
              gradient: AppColors.primaryGradient,
              borderRadius: BorderRadius.only(bottomLeft: Radius.circular(32), bottomRight: Radius.circular(32)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'Merhaba, $displayName 👋',
                        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white, letterSpacing: -0.5),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(color: Colors.amber.withAlpha(35), borderRadius: BorderRadius.circular(20)),
                      child: const Row(
                        children: [
                          Icon(Icons.star_rounded, color: Colors.amber, size: 15),
                          SizedBox(width: 4),
                          Text('YKS Grubu', style: TextStyle(color: Colors.amber, fontSize: 12, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    )
                  ],
                ),
                const SizedBox(height: 4),
                FutureBuilder<String?>(
                  future: seasonFuture,
                  builder: (context, snapshot) {
                    final season = snapshot.data ?? '2025-2026 Eğitim Dönemi';
                    return Text(
                      '12. Sınıf (YKS Grubu) • $season',
                      style: TextStyle(color: Colors.white.withAlpha(200), fontSize: 13),
                    );
                  },
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: Colors.white.withAlpha(22), borderRadius: BorderRadius.circular(18)),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('YKS Sınavına Kalan Süre', style: TextStyle(color: Colors.white70, fontSize: 12)),
                          const SizedBox(height: 4),
                          Text('$daysLeft Gün Kaldı', style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
                        ],
                      ),
                      SizedBox(
                        width: 90,
                        height: 7,
                        child: LinearProgressIndicator(
                          value: safeProgress,
                          backgroundColor: Colors.white.withAlpha(45),
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                  decoration: BoxDecoration(
                    color: Colors.black.withAlpha(35),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      FutureBuilder<Map<String, dynamic>?>(
                        future: dashboardFuture,
                        builder: (context, snap) {
                          final avg = snap.data?['averageScore']?.toString() ?? '-';
                          return _buildHeroMiniStat('Ort. Puan', avg, Icons.auto_graph_rounded);
                        },
                      ),
                      Container(width: 1, height: 26, color: Colors.white24),
                      FutureBuilder<List<Map<String, dynamic>>>(
                        future: attendanceFuture,
                        builder: (context, snap) {
                          final list = snap.data ?? [];
                          final rate = list.isEmpty
                              ? '%100'
                              : '%${(list.where((a) => a['isPresent'] == true).length / list.length * 100).round()}';
                          return _buildHeroMiniStat('Devamlılık', rate, Icons.verified_rounded);
                        },
                      ),
                      Container(width: 1, height: 26, color: Colors.white24),
                      FutureBuilder<Map<String, dynamic>?>(
                        future: focusFuture,
                        builder: (context, snap) {
                          final mins = snap.data?['todayMinutes'] ?? snap.data?['totalMinutes'] ?? 0;
                          return _buildHeroMiniStat('Odak Süresi', '$mins dk', Icons.timer_rounded);
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // HIZLI ERİŞİM ŞERİDİ (4'lü Kompakt)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
            child: Row(
              children: [
                _buildMiniActionChip(context, 'Yol Haritam', Icons.map_rounded, AppColors.interactiveBlue, () => context.push(AppRoutes.roadmap)),
                const SizedBox(width: 10),
                _buildMiniActionChip(context, 'Pomodoro', Icons.timer_rounded, AppColors.moduleAttendance, () => context.push(AppRoutes.focusTimer)),
                const SizedBox(width: 10),
                _buildMiniActionChip(context, 'Sınavlarım', Icons.analytics_rounded, AppColors.statusSuccess, () => context.push(AppRoutes.exams)),
                const SizedBox(width: 10),
                _buildMiniActionChip(context, 'Harçlar', Icons.account_balance_wallet_rounded, AppColors.moduleAssignments, () => context.push(AppRoutes.payments)),
              ],
            ),
          ),

          // SON DENEME NETİM (Canlı /api/Analytics/history/{studentId})
          _buildLastExamNetCard(context, scoreHistoryFuture),

          // DUYURULAR
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 14, 16, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Panodaki Duyurular', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                TextButton(onPressed: _showNotificationsSheet, child: const Text('Tümünü Gör', style: TextStyle(color: AppColors.interactiveBlue, fontSize: 12, fontWeight: FontWeight.bold))),
              ],
            ),
          ),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: announcementsFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator(color: AppColors.primary)));
              }
              final announcements = snapshot.data ?? [];
              if (announcements.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.card(context),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.border(context)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(color: AppColors.interactiveBlue.withAlpha(20), shape: BoxShape.circle),
                          child: const Icon(Icons.campaign_rounded, color: AppColors.interactiveBlue, size: 20),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Şu an için yeni bir kurum duyurusu bulunmuyor.',
                            style: TextStyle(fontSize: 13, color: AppColors.subtext(context)),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }

              return SizedBox(
                height: 136,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  itemCount: announcements.length,
                  itemBuilder: (context, index) {
                    final ann = announcements[index];
                    final isUrgent = ann['isUrgent'] == true;
                    return _buildAnnouncementCard(
                      context,
                      ann['title']?.toString() ?? 'Duyuru',
                      ann['content']?.toString() ?? '',
                      isUrgent ? Icons.priority_high_rounded : Icons.campaign_rounded,
                      isUrgent ? AppColors.statusError : AppColors.interactiveBlue,
                    );
                  },
                ),
              );
            },
          ),

          // YENİ TASARIM: ETKİLEŞİMLİ GÜNÜN & HAFTANIN DERS PROGRAMI (TIMELINE + ÖNE ÇIKAN AKTİF DERS)
          _buildInteractiveScheduleSection(context, schedulesFuture, isTeacher: false),
        ],
      ),
    );
  }

  // ===========================================================================
  // YENİ ETKİLEŞİMLİ DERS PROGRAMI MODÜLÜ (GÜN FİLTRELİ + TIMELINE + HIZLI AKSİYON)
  // ===========================================================================
  Widget _buildInteractiveScheduleSection(
    BuildContext context,
    Future<List<Map<String, dynamic>>> schedulesFuture, {
    required bool isTeacher,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 22, 16, 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: AppColors.interactiveBlue.withAlpha(24),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.calendar_today_rounded, size: 16, color: AppColors.interactiveBlue),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    isTeacher ? 'Ders & Sınıf Akışınız' : 'Günün Ders Programı',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.text(context)),
                  ),
                ],
              ),
              TextButton.icon(
                onPressed: () => context.push(AppRoutes.schedule),
                icon: const Icon(Icons.open_in_new_rounded, size: 14, color: AppColors.interactiveBlue),
                label: const Text('Tam Takvim', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.interactiveBlue)),
              ),
            ],
          ),
        ),

        // Gün Seçici Haplar
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: List.generate(_dayLabels.length, (i) {
              final isSelected = _selectedDayFilter == i;
              return GestureDetector(
                onTap: () => setState(() => _selectedDayFilter = i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: isSelected ? AppColors.interactiveBlue : AppColors.card(context),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isSelected ? AppColors.interactiveBlue : AppColors.border(context),
                    ),
                  ),
                  child: Text(
                    _dayLabels[i],
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: isSelected ? Colors.white : AppColors.subtext(context),
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
        const SizedBox(height: 14),

        FutureBuilder<List<Map<String, dynamic>>>(
          future: schedulesFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator(color: AppColors.primary)));
            }

            final allSchedules = snapshot.data ?? [];
            final targetDayName = _dayLabels[_selectedDayFilter];
            final filtered = _selectedDayFilter == 0
                ? allSchedules
                : allSchedules.where((s) {
                    final day = (s['dayOfWeek'] ?? s['day'] ?? '').toString().toLowerCase();
                    return day.isEmpty || day.contains(targetDayName.toLowerCase());
                  }).toList();

            final displayList = filtered.isNotEmpty ? filtered : allSchedules;

            if (displayList.isEmpty) {
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppColors.card(context),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.border(context)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.event_available_rounded, color: AppColors.subtext(context), size: 28),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Planlanmış Ders Bulunmuyor', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.text(context))),
                            const SizedBox(height: 2),
                            Text('Bireysel çalışma için Pomodoro veya Yol Haritası modülünü kullanabilirsiniz.', style: TextStyle(color: AppColors.subtext(context), fontSize: 12)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }

            final activeLesson = displayList.first;
            final activeStart = _shortTime(activeLesson['startTime']?.toString() ?? '09:00');
            final activeEnd = _shortTime(activeLesson['endTime']?.toString() ?? '09:45');
            final activeTitle = activeLesson['subject']?.toString() ?? activeLesson['lessonName']?.toString() ?? 'Ders';
            final activeRoom = activeLesson['room']?.toString() ?? activeLesson['classroomName']?.toString() ?? 'Derslik';
            final activeTeacher = activeLesson['teacherName']?.toString() ?? '';

            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                children: [
                  // 1. ÖNE ÇIKAN AKTİF / SIRADAKİ DERS KARTI
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF1D4ED8), Color(0xFF0F172A)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(22),
                      boxShadow: [
                        BoxShadow(color: AppColors.interactiveBlue.withAlpha(45), blurRadius: 16, offset: const Offset(0, 6)),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: AppColors.statusSuccess.withAlpha(40),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: AppColors.statusSuccess.withAlpha(120)),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  CircleAvatar(radius: 3.5, backgroundColor: Colors.greenAccent),
                                  SizedBox(width: 6),
                                  Text('SIRADAKİ / AKTİF DERS', style: TextStyle(color: Colors.greenAccent, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(color: Colors.white.withAlpha(22), borderRadius: BorderRadius.circular(10)),
                              child: Row(
                                children: [
                                  const Icon(Icons.schedule_rounded, size: 13, color: Colors.white),
                                  const SizedBox(width: 4),
                                  Text('$activeStart - $activeEnd', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Text(activeTitle, style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            const Icon(Icons.meeting_room_outlined, size: 14, color: Colors.white70),
                            const SizedBox(width: 4),
                            Text(activeRoom, style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600)),
                            if (activeTeacher.isNotEmpty) ...[
                              const SizedBox(width: 12),
                              const Icon(Icons.person_outline, size: 14, color: Colors.white70),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(activeTeacher, style: const TextStyle(color: Colors.white70, fontSize: 12), overflow: TextOverflow.ellipsis),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                          decoration: BoxDecoration(
                            color: Colors.black.withAlpha(35),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.info_outline_rounded, size: 14, color: Colors.white70),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  isTeacher
                                      ? 'Ders başlangıcında sınıf yoklamasını ve ders defteri notunu kaydetmeyi unutmayın.'
                                      : 'Ders materyalleriniz ve konu özetiniz derslik ekranında hazır.',
                                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 2. ZAMAN ÇİZELGESİ (TIMELINE) DERS KARTLARI
                  ...displayList.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final s = entry.value;
                    final startTime = _shortTime(s['startTime']?.toString() ?? '09:00');
                    final endTime = _shortTime(s['endTime']?.toString() ?? '09:45');
                    final subject = s['subject']?.toString() ?? s['lessonName']?.toString() ?? 'Ders';
                    final room = s['room']?.toString() ?? s['classroomName']?.toString() ?? 'Derslik';
                    final teacherName = s['teacherName']?.toString() ?? '';
                    final dayText = s['dayOfWeek']?.toString() ?? '';
                    final isCurrent = idx == 0;

                    final List<Color> palette = [
                      AppColors.statusSuccess,
                      AppColors.interactiveBlue,
                      AppColors.moduleAssignments,
                      AppColors.statusWarning,
                    ];
                    final accentColor = palette[idx % palette.length];

                    return _buildTimelineScheduleRow(
                      context,
                      index: idx + 1,
                      startTime: startTime,
                      endTime: endTime,
                      subject: subject,
                      room: room,
                      teacherName: teacherName,
                      dayText: dayText,
                      isCurrent: isCurrent,
                      isTeacher: isTeacher,
                      accentColor: accentColor,
                      isLast: idx == displayList.length - 1,
                    );
                  }),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  String _shortTime(String raw) => raw.length >= 5 ? raw.substring(0, 5) : raw;

  Widget _buildTimelineScheduleRow(
    BuildContext context, {
    required int index,
    required String startTime,
    required String endTime,
    required String subject,
    required String room,
    required String teacherName,
    required String dayText,
    required bool isCurrent,
    required bool isTeacher,
    required Color accentColor,
    required bool isLast,
  }) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Sol Saat Sütunu
          SizedBox(
            width: 54,
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(startTime, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.text(context))),
                  const SizedBox(height: 2),
                  Text(endTime, style: TextStyle(fontSize: 11, color: AppColors.subtext(context))),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),

          // Orta Timeline Nokta & Çizgi
          Column(
            children: [
              Container(
                margin: const EdgeInsets.only(top: 8),
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: isCurrent ? accentColor : AppColors.card(context),
                  shape: BoxShape.circle,
                  border: Border.all(color: accentColor, width: 2.5),
                ),
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2,
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    color: AppColors.border(context),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),

          // Sağ Ders Kartı
          Expanded(
            child: Container(
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: AppColors.card(context),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: isCurrent ? accentColor.withAlpha(100) : AppColors.border(context)),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(width: 4, color: accentColor),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: accentColor.withAlpha(22),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      dayText.isNotEmpty ? '$index. DERS • ${dayText.toUpperCase()}' : '$index. DERS • 45 DK',
                                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: accentColor),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: (isCurrent ? AppColors.statusSuccess : AppColors.interactiveBlue).withAlpha(20),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      isCurrent ? 'Aktif' : 'Planlı',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: isCurrent ? AppColors.statusSuccess : AppColors.interactiveBlue,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                subject,
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.text(context)),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Icon(Icons.location_on_outlined, size: 13, color: AppColors.subtext(context)),
                                  const SizedBox(width: 4),
                                  Text(room, style: TextStyle(fontSize: 12, color: AppColors.subtext(context))),
                                  if (teacherName.isNotEmpty) ...[
                                    const SizedBox(width: 10),
                                    Icon(Icons.person_outline, size: 13, color: AppColors.subtext(context)),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        teacherName,
                                        style: TextStyle(fontSize: 12, color: AppColors.subtext(context)),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              if (isTeacher) ...[
                                const SizedBox(height: 10),
                                Divider(height: 1, color: AppColors.border(context)),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    InkWell(
                                      onTap: () => context.push(AppRoutes.attendance),
                                      borderRadius: BorderRadius.circular(8),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                        decoration: BoxDecoration(
                                          color: AppColors.statusSuccess.withAlpha(20),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.fact_check_outlined, size: 13, color: AppColors.statusSuccess),
                                            SizedBox(width: 4),
                                            Text('Yoklama Al', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.statusSuccess)),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    InkWell(
                                      onTap: _showCreateLessonLogSheet,
                                      borderRadius: BorderRadius.circular(8),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                        decoration: BoxDecoration(
                                          color: AppColors.interactiveBlue.withAlpha(20),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.menu_book_rounded, size: 13, color: AppColors.interactiveBlue),
                                            SizedBox(width: 4),
                                            Text('Konu İşle', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.interactiveBlue)),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 2. AKADEMİSYEN (ÖĞRETMEN) ANA SAYFASI
  // ===========================================================================
  Widget _buildTeacherHomeTab(UserSession user) {
    final uid = user.userId ?? 1;
    final displayName = _formatCleanFullName(user.fullName, user.email, true);

    final schedulesFuture = ref.watch(scheduleRepositoryProvider).getSchedules(teacherId: uid);
    final summaryFuture = ref.watch(schoolLookupRepositoryProvider).getDashboardSummary();
    final menteesFuture = ref.watch(coachingRepositoryProvider).getMentorStudents(uid);
    final homeworksFuture = ref.watch(assignmentRepositoryProvider).getAllHomeworks();

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 120),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildPortalHeader(true),
          Container(
            padding: const EdgeInsets.fromLTRB(24, 22, 24, 24),
            decoration: const BoxDecoration(
              gradient: AppColors.teacherGradient,
              borderRadius: BorderRadius.only(bottomLeft: Radius.circular(32), bottomRight: Radius.circular(32)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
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
                            decoration: BoxDecoration(color: Colors.white.withAlpha(25), borderRadius: BorderRadius.circular(12)),
                            child: const Text('AKADEMİK YÖNETİM PANELİ', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.8)),
                          ),
                          const SizedBox(height: 10),
                          Text('İyi Dersler, $displayName 👨‍🏫', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white, letterSpacing: -0.5)),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: Colors.white.withAlpha(20), shape: BoxShape.circle),
                      child: const Icon(Icons.verified_user_rounded, color: Colors.amber, size: 26),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
                  decoration: BoxDecoration(
                    color: Colors.black.withAlpha(40),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      FutureBuilder<Map<String, dynamic>?>(
                        future: summaryFuture,
                        builder: (context, snap) {
                          final totalStudents = snap.data?['totalStudents'] ?? snap.data?['studentCount'] ?? '-';
                          return _buildHeroMiniStat('Öğrenci', '$totalStudents', Icons.groups_rounded);
                        },
                      ),
                      Container(width: 1, height: 26, color: Colors.white24),
                      FutureBuilder<List<Map<String, dynamic>>>(
                        future: schedulesFuture,
                        builder: (context, snap) {
                          final count = snap.data?.length ?? 0;
                          return _buildHeroMiniStat('Ders Saati', '$count', Icons.schedule_rounded);
                        },
                      ),
                      Container(width: 1, height: 26, color: Colors.white24),
                      FutureBuilder<List<Map<String, dynamic>>>(
                        future: homeworksFuture,
                        builder: (context, snap) {
                          final count = snap.data?.length ?? 0;
                          return _buildHeroMiniStat('Aktif Ödev', '$count', Icons.assignment_rounded);
                        },
                      ),
                      Container(width: 1, height: 26, color: Colors.white24),
                      FutureBuilder<List<Map<String, dynamic>>>(
                        future: menteesFuture,
                        builder: (context, snap) {
                          final list = snap.data ?? [];
                          final risk = list.where((m) => m['riskStatus'] == 'Riskli' || m['status'] == 'Riskli').length;
                          return _buildHeroMiniStat('Riskli', '$risk', Icons.warning_amber_rounded);
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Akademisyen Hızlı İşlemler', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                Text('6 Modül Aktif', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.subtext(context))),
              ],
            ),
          ),

          // 2x3 AKADEMİSYEN KONTROL IZGARASI
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20.0),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _buildTeacherActionTile(
                        context,
                        title: 'Canlı Yoklama',
                        subtitle: 'Sınıf & Katılım',
                        icon: Icons.fact_check_rounded,
                        color: AppColors.statusSuccess,
                        onTap: () => context.push(AppRoutes.attendance),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildTeacherActionTile(
                        context,
                        title: 'Ödev & Proje',
                        subtitle: 'Yeni Görev Ata',
                        icon: Icons.assignment_add,
                        color: AppColors.moduleAssignments,
                        onTap: () => context.push(AppRoutes.assignments),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _buildTeacherActionTile(
                        context,
                        title: 'Sınıf Analitiği',
                        subtitle: 'Deneme Sıralaması',
                        icon: Icons.leaderboard_rounded,
                        color: AppColors.interactiveBlue,
                        onTap: () => context.push(AppRoutes.analytics),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildTeacherActionTile(
                        context,
                        title: 'Koçluk Merkezi',
                        subtitle: 'Rehberlik & Risk',
                        icon: Icons.psychology_rounded,
                        color: AppColors.statusWarning,
                        onTap: () => context.push(AppRoutes.coaching),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _buildTeacherActionTile(
                        context,
                        title: 'Ders Defteri İşle',
                        subtitle: 'Konu & Yoklama Notu',
                        icon: Icons.menu_book_rounded,
                        color: AppColors.accentIndigo,
                        onTap: _showCreateLessonLogSheet,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildTeacherActionTile(
                        context,
                        title: 'Duyuru Yayınla',
                        subtitle: 'Kurum Panosuna',
                        icon: Icons.campaign_rounded,
                        color: AppColors.moduleExams,
                        onTap: _showCreateAnnouncementSheet,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          _buildInteractiveScheduleSection(context, schedulesFuture, isTeacher: true),
        ],
      ),
    );
  }

  // Akademisyen: Ders Defteri İşleme Penceresi (POST /api/LessonLogs)
  void _showCreateLessonLogSheet() {
    final descController = TextEditingController();
    final hwController = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(sheetContext).viewInsets.bottom, left: 24, right: 24, top: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Ders Defteri İşle', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.text(context))),
            const SizedBox(height: 6),
            Text('İşlenen konuyu ve verilen ödevi sisteme kaydedin.', style: TextStyle(fontSize: 12, color: AppColors.subtext(context))),
            const SizedBox(height: 16),
            TextField(
              controller: descController,
              decoration: const InputDecoration(labelText: 'İşlenen Konu & Açıklama', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: hwController,
              decoration: const InputDecoration(labelText: 'Verilen Ödev (İsteğe Bağlı)', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () async {
                  if (descController.text.trim().isEmpty) return;
                  final ok = await ref.read(scheduleRepositoryProvider).createLessonLog({
                    'weeklyScheduleId': 1,
                    'description': descController.text.trim(),
                    'homeworkGiven': hwController.text.trim(),
                    'date': DateTime.now().toIso8601String(),
                  });
                  if (!mounted || !sheetContext.mounted) return;
                  Navigator.pop(sheetContext);
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(ok ? 'Ders defteri kaydedildi!' : 'Ders defteri kaydedilemedi.'),
                    backgroundColor: ok ? AppColors.statusSuccess : AppColors.statusError,
                  ));
                },
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, padding: const EdgeInsets.symmetric(vertical: 14)),
                child: const Text('Kaydet', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  // Akademisyen: Duyuru Yayınlama Penceresi (POST /api/Announcements)
  void _showCreateAnnouncementSheet() {
    final titleController = TextEditingController();
    final contentController = TextEditingController();
    bool isUrgent = false;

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
              Text('Yeni Kurum Duyurusu Yayınla', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.text(context))),
              const SizedBox(height: 16),
              TextField(
                controller: titleController,
                decoration: const InputDecoration(labelText: 'Duyuru Başlığı', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: contentController,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Duyuru İçeriği', border: OutlineInputBorder()),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Önemli / Acil Duyuru', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                value: isUrgent,
                onChanged: (v) => setSheetState(() => isUrgent = v),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () async {
                    if (titleController.text.trim().isEmpty || contentController.text.trim().isEmpty) return;
                    final ok = await ref.read(announcementRepositoryProvider).createAnnouncement({
                      'title': titleController.text.trim(),
                      'content': contentController.text.trim(),
                      'targetAudience': 'All',
                      'isUrgent': isUrgent,
                    });
                    if (!mounted || !sheetContext.mounted) return;
                    Navigator.pop(sheetContext);
                    setState(() {});
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(ok ? 'Duyuru panoda yayınlandı!' : 'Duyuru yayınlanamadı.'),
                      backgroundColor: ok ? AppColors.statusSuccess : AppColors.statusError,
                    ));
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, padding: const EdgeInsets.symmetric(vertical: 14)),
                  child: const Text('Duyuruyu Yayınla', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeroMiniStat(String label, String value, IconData icon) {
    return Column(
      children: [
        Text(value, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(color: Colors.white.withAlpha(190), fontSize: 11)),
      ],
    );
  }

  Widget _buildMiniActionChip(BuildContext context, String label, IconData icon, Color color, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          decoration: BoxDecoration(
            color: AppColors.card(context),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border(context)),
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: color.withAlpha(22), shape: BoxShape.circle),
                child: Icon(icon, color: color, size: 18),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.text(context)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTeacherActionTile(
    BuildContext context, {
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.card(context),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border(context)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: color.withAlpha(22), borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                  const SizedBox(height: 2),
                  Text(subtitle, style: TextStyle(fontSize: 11, color: AppColors.subtext(context)), maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  // SEKME 1: AKADEMİK PORTFOLYO (Aşama 4: Tüm Modüller Aktif & Boşluksuz)
  // ===========================================================================
  Widget _buildAcademicTab(UserSession user, bool isTeacher) {
    final uid = user.userId ?? 1;
    final examsFuture = ref.watch(examRepositoryProvider).getExams();
    final homeworksFuture = ref.watch(assignmentRepositoryProvider).getAllHomeworks();
    final attendanceFuture = !isTeacher
        ? ref.watch(attendanceRepositoryProvider).getStudentHistory(uid)
        : Future.value(<Map<String, dynamic>>[]);
    final schedulesFuture = ref.watch(scheduleRepositoryProvider).getSchedules(
          teacherId: isTeacher ? uid : null,
        );
    final tasksFuture = !isTeacher
        ? ref.watch(aiCoachRepositoryProvider).getStudentTasks(uid)
        : Future.value(<Map<String, dynamic>>[]);
    final focusFuture = !isTeacher
        ? ref.watch(aiCoachRepositoryProvider).getStudentFocusStats(uid)
        : Future.value(null);
    final questionBankFuture = isTeacher
        ? ref.watch(aiCoachRepositoryProvider).getQuestionBank()
        : Future.value(<Map<String, dynamic>>[]);
    final lessonLogsFuture = isTeacher
        ? ref.watch(scheduleRepositoryProvider).getLessonLogs()
        : Future.value(<Map<String, dynamic>>[]);

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 120),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildPortalHeader(isTeacher),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isTeacher ? 'Akademik Yönetim' : 'Akademik Portfolyo',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: AppColors.text(context), letterSpacing: -0.5),
                ),
                const SizedBox(height: 4),
                Text(
                  isTeacher
                      ? 'Sınav denetimi, ödev merkezi, canlı yoklama, koçluk ve soru bankası.'
                      : 'Sınav takviminiz, ödevleriniz, devamlılık ve tüm çalışma merkezleriniz.',
                  style: TextStyle(fontSize: 13, color: AppColors.subtext(context)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 1. BÜYÜK HERO KARTI: SINAV TAKVİMİ & DENEMELER
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: GestureDetector(
              onTap: () => context.push(isTeacher ? AppRoutes.analytics : AppRoutes.exams),
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.interactiveBlue, Color(0xFF0B1F44)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [BoxShadow(color: AppColors.primary.withAlpha(45), blurRadius: 18, offset: const Offset(0, 8))],
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: Colors.white.withAlpha(25), shape: BoxShape.circle),
                      child: const Icon(Icons.assignment_rounded, color: Colors.white, size: 26),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isTeacher ? 'Sınav Takvimi & Salon Denetimi' : 'Sınav Takvimi & Denemeler',
                            style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 4),
                          FutureBuilder<List<Map<String, dynamic>>>(
                            future: examsFuture,
                            builder: (context, snapshot) {
                              final count = snapshot.data?.length;
                              return Text(
                                count == null ? 'Sınavlar yükleniyor...' : 'Yaklaşan & kayıtlı $count deneme sınavı var',
                                style: TextStyle(color: Colors.white.withAlpha(210), fontSize: 12),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: Colors.white, size: 24),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // 2. 2x3 AKADEMİK MODÜL IZGARASI (Tüm Butonlar Canlı Ekranlara Bağlı)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              children: [
                // SATIR 1: Ödev Merkezi & Yoklama Durumu
                Row(
                  children: [
                    Expanded(
                      child: FutureBuilder<List<Map<String, dynamic>>>(
                        future: homeworksFuture,
                        builder: (context, snapshot) {
                          final count = (snapshot.data ?? []).length;
                          return _buildPortfolioCard(
                            context,
                            title: 'Ödev Merkezi',
                            subtitle: isTeacher ? '$count Ödev Yönet' : '$count Teslim Bekliyor',
                            subtitleColor: AppColors.statusWarning,
                            icon: Icons.menu_book_rounded,
                            iconColor: AppColors.moduleAssignments,
                            onTap: () => context.push(AppRoutes.assignments),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: FutureBuilder<List<Map<String, dynamic>>>(
                        future: attendanceFuture,
                        builder: (context, snapshot) {
                          final list = snapshot.data ?? [];
                          String statusText = isTeacher ? 'Canlı Yoklama Al' : '%100 Devamlılık';
                          if (!isTeacher && list.isNotEmpty) {
                            final present = list.where((a) => a['isPresent'] == true).length;
                            final rate = (present / list.length * 100).round();
                            statusText = '%$rate Devamlılık';
                          }
                          return _buildPortfolioCard(
                            context,
                            title: 'Yoklama Durumu',
                            subtitle: statusText,
                            subtitleColor: AppColors.statusSuccess,
                            icon: Icons.fact_check_rounded,
                            iconColor: AppColors.statusSuccess,
                            onTap: () => context.push(AppRoutes.attendance),
                          );
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // SATIR 2: Haftalık Ders Programı & Yol Haritası / Koçluk
                Row(
                  children: [
                    Expanded(
                      child: FutureBuilder<List<Map<String, dynamic>>>(
                        future: schedulesFuture,
                        builder: (context, snapshot) {
                          final count = (snapshot.data ?? []).length;
                          return _buildPortfolioCard(
                            context,
                            title: isTeacher ? 'Program & Özel Ders' : 'Ders Programı',
                            subtitle: '$count Ders Saati',
                            subtitleColor: AppColors.interactiveBlue,
                            icon: Icons.calendar_month_rounded,
                            iconColor: AppColors.interactiveBlue,
                            onTap: () => context.push(AppRoutes.schedule),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: isTeacher
                          ? _buildPortfolioCard(
                              context,
                              title: 'Koçluk Merkezi',
                              subtitle: 'Rehberlik & Risk',
                              subtitleColor: AppColors.statusWarning,
                              icon: Icons.psychology_rounded,
                              iconColor: AppColors.statusWarning,
                              onTap: () => context.push(AppRoutes.coaching),
                            )
                          : FutureBuilder<List<Map<String, dynamic>>>(
                              future: tasksFuture,
                              builder: (context, snapshot) {
                                final list = snapshot.data ?? [];
                                final pending = list.where((t) => t['isCompleted'] != true).length;
                                return _buildPortfolioCard(
                                  context,
                                  title: 'Yol Haritası',
                                  subtitle: '$pending Hedef Bekliyor',
                                  subtitleColor: AppColors.interactiveBlue,
                                  icon: Icons.map_rounded,
                                  iconColor: AppColors.accentIndigo,
                                  onTap: () => context.push(AppRoutes.roadmap),
                                );
                              },
                            ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // SATIR 3: Akademisyen -> Soru Bankası + Ders Defteri | Öğrenci -> Pomodoro & Etüt
                if (isTeacher)
                  Row(
                    children: [
                      Expanded(
                        child: FutureBuilder<List<Map<String, dynamic>>>(
                          future: questionBankFuture,
                          builder: (context, snapshot) {
                            final qCount = (snapshot.data ?? []).length;
                            return _buildPortfolioCard(
                              context,
                              title: 'Soru Bankası',
                              subtitle: '$qCount Kayıtlı Soru',
                              subtitleColor: AppColors.moduleAttendance,
                              icon: Icons.quiz_rounded,
                              iconColor: AppColors.moduleAttendance,
                              onTap: () => setState(() => _selectedIndex = 2),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: FutureBuilder<List<Map<String, dynamic>>>(
                          future: lessonLogsFuture,
                          builder: (context, snapshot) {
                            return _buildPortfolioCard(
                              context,
                              title: 'Ders Defteri',
                              subtitle: 'Konu & Not İşle',
                              subtitleColor: AppColors.accentIndigo,
                              icon: Icons.library_books_rounded,
                              iconColor: AppColors.accentIndigo,
                              onTap: _showCreateLessonLogSheet,
                            );
                          },
                        ),
                      ),
                    ],
                  )
                else
                  SizedBox(
                    width: double.infinity,
                    child: FutureBuilder<Map<String, dynamic>?>(
                      future: focusFuture,
                      builder: (context, snapshot) {
                        final mins = snapshot.data?['totalMinutes'] ?? snapshot.data?['todayMinutes'] ?? 0;
                        return _buildPortfolioCard(
                          context,
                          title: 'Pomodoro & Etüt',
                          subtitle: '$mins dk Odak Kaydı',
                          subtitleColor: AppColors.moduleAttendance,
                          icon: Icons.timer_rounded,
                          iconColor: AppColors.moduleAttendance,
                          onTap: () => context.push(AppRoutes.focusTimer),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),

          // 3. ALT CANLI ÖZET KARTI (Boşluğu Dolduran Yaklaşan Ödev / Sınav Akışı)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 22, 24, 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Yaklaşan Akademik Takvim', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                GestureDetector(
                  onTap: () => context.push(AppRoutes.assignments),
                  child: const Text('Tümü →', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.interactiveBlue)),
                ),
              ],
            ),
          ),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: homeworksFuture,
            builder: (context, snapshot) {
              final list = (snapshot.data ?? []).take(2).toList();
              if (list.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.card(context),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.border(context)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle_outline, color: AppColors.statusSuccess),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Tüm ödev ve akademik teslimleriniz güncel görünüyor.',
                            style: TextStyle(fontSize: 13, color: AppColors.subtext(context)),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  children: list.map((hw) {
                    final due = hw['dueDate']?.toString().split('T').first ?? '';
                    return GestureDetector(
                      onTap: () => context.push(AppRoutes.assignments),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.card(context),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: AppColors.border(context)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(color: AppColors.moduleAssignments.withAlpha(22), borderRadius: BorderRadius.circular(12)),
                              child: const Icon(Icons.assignment_outlined, color: AppColors.moduleAssignments, size: 20),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    hw['title']?.toString() ?? 'Ödev',
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.text(context)),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${hw['lessonName'] ?? 'Ders'} • Son Teslim: $due',
                                    style: TextStyle(fontSize: 11, color: AppColors.subtext(context)),
                                  ),
                                ],
                              ),
                            ),
                            Icon(Icons.chevron_right, color: AppColors.subtext(context), size: 18),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildPortfolioCard(
    BuildContext context, {
    required String title,
    required String subtitle,
    required Color subtitleColor,
    required IconData icon,
    required Color iconColor,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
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
                Container(
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(color: iconColor.withAlpha(25), shape: BoxShape.circle),
                  child: Icon(icon, color: iconColor, size: 21),
                ),
                Icon(Icons.arrow_outward_rounded, size: 16, color: AppColors.subtext(context)),
              ],
            ),
            const SizedBox(height: 18),
            Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.text(context))),
            const SizedBox(height: 4),
            Text(subtitle, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: subtitleColor), maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  // YÜZEN KAPSÜL ALT BAR (Tema Rengine Uyumlu)
  // ===========================================================================
  Widget _buildFloatingBottomBar(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final barBg = isDark ? const Color(0xFF1E293B) : AppColors.card(context);
    final borderColor = isDark ? Colors.white.withAlpha(25) : AppColors.border(context);

    return SafeArea(
      child: Container(
        margin: const EdgeInsets.fromLTRB(20, 0, 20, 14),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: barBg,
          borderRadius: BorderRadius.circular(36),
          border: Border.all(color: borderColor),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(isDark ? 90 : 22),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _buildCapsuleNavItem(0, Icons.home_rounded, Icons.home_outlined, 'Ana sayfa', isDark),
            _buildCapsuleNavItem(1, Icons.school_rounded, Icons.school_outlined, 'Akademik', isDark),
            _buildCapsuleNavItem(2, Icons.auto_awesome, Icons.auto_awesome_outlined, 'Edu AI', isDark),
            _buildCapsuleNavItem(3, Icons.person_rounded, Icons.person_outline, 'Profil', isDark),
          ],
        ),
      ),
    );
  }

  Widget _buildCapsuleNavItem(int index, IconData activeIcon, IconData inactiveIcon, String label, bool isDark) {
    final isSelected = _selectedIndex == index;
    final pillColor = isDark ? Colors.white.withAlpha(28) : AppColors.primary.withAlpha(24);
    final activeColor = isDark ? Colors.white : AppColors.primary;
    final inactiveColor = isDark ? Colors.white60 : AppColors.textSecondary;

    return GestureDetector(
      onTap: () => setState(() => _selectedIndex = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: EdgeInsets.symmetric(horizontal: isSelected ? 16 : 14, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? pillColor : Colors.transparent,
          borderRadius: BorderRadius.circular(28),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(isSelected ? activeIcon : inactiveIcon, color: isSelected ? activeColor : inactiveColor, size: 22),
            if (isSelected) ...[
              const SizedBox(width: 8),
              Text(label, style: TextStyle(color: activeColor, fontSize: 13, fontWeight: FontWeight.bold)),
            ],
          ],
        ),
      ),
    );
  }

  void _showQuickMenuSheet(bool isTeacher) {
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
              Text('Hızlı Menü', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.text(context))),
              const SizedBox(height: 12),
              ListTile(
                leading: const Icon(Icons.analytics, color: AppColors.primary),
                title: Text('Sınavlar ve Analiz', style: TextStyle(color: AppColors.text(context))),
                onTap: () {
                  Navigator.pop(sheetContext);
                  context.push(isTeacher ? AppRoutes.analytics : AppRoutes.exams);
                },
              ),
              ListTile(
                leading: const Icon(Icons.assignment, color: AppColors.moduleAssignments),
                title: Text('Ödevler ve Projeler', style: TextStyle(color: AppColors.text(context))),
                onTap: () {
                  Navigator.pop(sheetContext);
                  context.push(AppRoutes.assignments);
                },
              ),
              ListTile(
                leading: const Icon(Icons.fact_check, color: AppColors.statusSuccess),
                title: Text('Yoklama & Katılım', style: TextStyle(color: AppColors.text(context))),
                onTap: () {
                  Navigator.pop(sheetContext);
                  context.push(AppRoutes.attendance);
                },
              ),
              ListTile(
                leading: const Icon(Icons.calendar_month, color: AppColors.interactiveBlue),
                title: Text(isTeacher ? 'Ders Programı & Özel Ders' : 'Haftalık Ders Programı', style: TextStyle(color: AppColors.text(context))),
                onTap: () {
                  Navigator.pop(sheetContext);
                  context.push(AppRoutes.schedule);
                },
              ),
              if (!isTeacher)
                ListTile(
                  leading: const Icon(Icons.account_balance_wallet, color: AppColors.statusWarning),
                  title: Text('Harç & Taksit Takibi', style: TextStyle(color: AppColors.text(context))),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    context.push(AppRoutes.payments);
                  },
                ),
              if (isTeacher) ...[
                ListTile(
                  leading: const Icon(Icons.groups, color: AppColors.primary),
                  title: Text('Koçluk & Rehberlik Merkezi', style: TextStyle(color: AppColors.text(context))),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    context.push(AppRoutes.coaching);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.campaign_rounded, color: AppColors.moduleExams),
                  title: Text('Kurum Duyurusu Yayınla', style: TextStyle(color: AppColors.text(context))),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _showCreateAnnouncementSheet();
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _showNotificationsSheet() {
    final isTeacher = ref.read(ramSessionProvider)?.role == 'teacher';
    Future<List<Map<String, dynamic>>> future =
        ref.read(announcementRepositoryProvider).getAnnouncements();

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.card(context),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Duyurular & Bildirimler', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.text(sheetContext))),
                    if (isTeacher)
                      TextButton.icon(
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          _showCreateAnnouncementSheet();
                        },
                        icon: const Icon(Icons.add_circle_outline, size: 17, color: AppColors.interactiveBlue),
                        label: const Text('Yeni Duyuru', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.interactiveBlue)),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: FutureBuilder<List<Map<String, dynamic>>>(
                    future: future,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()));
                      }
                      final list = snapshot.data ?? [];
                      if (list.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 24),
                          child: Text('Yeni bildirim bulunmuyor.', style: TextStyle(color: AppColors.subtext(sheetContext))),
                        );
                      }
                      return ListView.separated(
                        shrinkWrap: true,
                        itemCount: list.length,
                        separatorBuilder: (_, __) => Divider(color: AppColors.border(sheetContext)),
                        itemBuilder: (_, idx) {
                          final item = list[idx];
                          final annId = int.tryParse((item['id'] ?? '').toString());
                          final isUrgent = item['isUrgent'] == true;
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: (isUrgent ? AppColors.statusError : AppColors.interactiveBlue).withAlpha(22),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                isUrgent ? Icons.priority_high_rounded : Icons.campaign_rounded,
                                color: isUrgent ? AppColors.statusError : AppColors.interactiveBlue,
                                size: 18,
                              ),
                            ),
                            title: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    item['title']?.toString() ?? 'Duyuru',
                                    style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.text(sheetContext)),
                                  ),
                                ),
                                if (isUrgent)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(color: AppColors.statusError.withAlpha(24), borderRadius: BorderRadius.circular(6)),
                                    child: const Text('ACİL', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: AppColors.statusError)),
                                  ),
                              ],
                            ),
                            subtitle: Text(item['content']?.toString() ?? '', style: TextStyle(color: AppColors.subtext(sheetContext))),
                            trailing: isTeacher && annId != null
                                ? IconButton(
                                    tooltip: 'Duyuruyu Sil',
                                    icon: const Icon(Icons.delete_outline, color: AppColors.statusError, size: 20),
                                    onPressed: () async {
                                      final ok = await ref.read(announcementRepositoryProvider).deleteAnnouncement(annId);
                                      if (!mounted || !sheetContext.mounted) return;
                                      if (ok) {
                                        setSheetState(() {
                                          future = ref.read(announcementRepositoryProvider).getAnnouncements();
                                        });
                                        setState(() {});
                                        ScaffoldMessenger.of(this.context).showSnackBar(
                                          const SnackBar(
                                            content: Text('Duyuru panodan silindi.'),
                                            backgroundColor: AppColors.statusSuccess,
                                          ),
                                        );
                                      }
                                    },
                                  )
                                : null,
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // SON DENEME NETİM KARTI (Gerçek sınav geçmişi; veri yoksa sahte değer göstermez)
  // ===========================================================================
  Widget _buildLastExamNetCard(BuildContext context, Future<List<Map<String, dynamic>>> historyFuture) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: historyFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SizedBox.shrink();
        }

        final history = List<Map<String, dynamic>>.from(snapshot.data ?? []);
        history.sort((a, b) {
          final da = DateTime.tryParse(a['date']?.toString() ?? '') ?? DateTime(1970);
          final db = DateTime.tryParse(b['date']?.toString() ?? '') ?? DateTime(1970);
          return db.compareTo(da);
        });

        double? parseNet(Map<String, dynamic> m) =>
            double.tryParse((m['netCount'] ?? m['net'] ?? m['totalNet'])?.toString() ?? '');

        final latest = history.isNotEmpty ? history.first : null;
        final latestNet = latest != null ? parseNet(latest) : null;
        final previousNet = history.length > 1 ? parseNet(history[1]) : null;
        final diff = (latestNet != null && previousNet != null) ? latestNet - previousNet : null;

        String fmt(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

        final Color diffColor = diff == null
            ? AppColors.subtext(context)
            : (diff > 0 ? AppColors.statusSuccess : (diff < 0 ? AppColors.statusError : AppColors.subtext(context)));
        final IconData diffIcon = diff == null
            ? Icons.remove_rounded
            : (diff > 0 ? Icons.trending_up_rounded : (diff < 0 ? Icons.trending_down_rounded : Icons.trending_flat_rounded));

        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
          child: GestureDetector(
            onTap: () => context.push(AppRoutes.exams),
            child: Container(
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
                    decoration: BoxDecoration(color: AppColors.statusSuccess.withAlpha(22), shape: BoxShape.circle),
                    child: const Icon(Icons.insights_rounded, color: AppColors.statusSuccess, size: 22),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: latest == null || latestNet == null
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Son Deneme Netim', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                              const SizedBox(height: 4),
                              Text('Henüz sonuçlanmış bir deneme sınavınız yok.', style: TextStyle(fontSize: 12, color: AppColors.subtext(context))),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Son Deneme Netim', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.subtext(context))),
                              const SizedBox(height: 2),
                              Text(
                                latest['examName']?.toString() ?? 'Deneme Sınavı',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.text(context)),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Icon(diffIcon, size: 15, color: diffColor),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      diff == null
                                          ? 'Karşılaştırma için önceki deneme yok'
                                          : (diff == 0 ? 'Önceki denemeyle aynı' : '${diff > 0 ? '+' : ''}${fmt(diff)} net (önceki denemeye göre)'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: diffColor),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                  ),
                  if (latestNet != null) ...[
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(fmt(latestNet), style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                        Text('Net', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.subtext(context))),
                      ],
                    ),
                  ],
                  const SizedBox(width: 4),
                  Icon(Icons.chevron_right, color: AppColors.subtext(context), size: 20),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildAnnouncementCard(BuildContext context, String title, String desc, IconData icon, Color color) {
    return Container(
      width: 260,
      margin: const EdgeInsets.only(right: 12),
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
            children: [
              Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: color.withAlpha(20), shape: BoxShape.circle), child: Icon(icon, color: color, size: 16)),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.text(context)), maxLines: 1, overflow: TextOverflow.ellipsis)),
            ],
          ),
          const SizedBox(height: 10),
          Text(desc, style: TextStyle(fontSize: 12, color: AppColors.subtext(context), height: 1.4), maxLines: 3, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}
