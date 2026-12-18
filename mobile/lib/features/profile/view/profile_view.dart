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
import '../../../core/validation/email_validator.dart';
import '../../../ui/theme/app_colors.dart';
import '../../ai_coach/repository/ai_coach_repository.dart';
import '../../assignments/repository/assignment_repository.dart';
import '../../attendance/repository/attendance_repository.dart';
import '../../auth/repository/auth_repository.dart';
import '../../coaching/repository/coaching_repository.dart';
import '../../exams/repository/exam_repository.dart';
import '../../payments/repository/payment_repository.dart';
import '../../schedule/repository/schedule_repository.dart';
import '../repository/user_repository.dart';

class ProfileView extends ConsumerStatefulWidget {
  const ProfileView({super.key});

  @override
  ConsumerState<ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends ConsumerState<ProfileView> {
  int _selectedTab = 0;
  bool _isBiometricEnabled = true;
  bool _isNotificationsEnabled = true;

  String? _fullNameFromApi;
  String? _subtitleFromApi;
  String _seasonLabel = 'Aktif Dönem';
  String _scoreText = '-';
  String _attendanceRateText = '-';
  String _activeTasksText = '-';
  String _teacherScheduleCount = '-';
  String _teacherStudentCount = '-';
  String _teacherHomeworkCount = '-';

  String _formatCleanFullName(String? rawName, String? email, bool isTeacher) {
    final cached = AuthRepository.getCachedFullName(email);
    if (cached != null && cached.trim().isNotEmpty && !cached.contains('@')) {
      return cached.trim();
    }
    if (_fullNameFromApi != null && _fullNameFromApi!.trim().isNotEmpty && !_fullNameFromApi!.contains('@')) {
      return _fullNameFromApi!.trim();
    }
    if (rawName != null && rawName.trim().isNotEmpty && !rawName.contains('@')) {
      final clean = rawName.trim();
      final emailLocal = email != null && email.contains('@')
          ? email.split('@').first.replaceAll(RegExp(r'[._\-]+'), ' ').trim().toLowerCase()
          : '';
      if (emailLocal.isEmpty || clean.toLowerCase() != emailLocal) {
        return clean;
      }
    }
    return isTeacher ? 'Akademisyen' : 'Öğrenci';
  }

  Future<void> _showEditNameDialog(UserSession? user) async {
    if (user == null) return;
    final currentDisplay = _formatCleanFullName(user.fullName, user.email, user.role == 'teacher');
    final initial = (currentDisplay == 'Akademisyen' || currentDisplay == 'Öğrenci') ? '' : currentDisplay;
    final controller = TextEditingController(text: initial);
    String? errorMsg;

    await showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          backgroundColor: AppColors.card(dialogCtx),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text('Ad Soyad Düzenle', style: TextStyle(color: AppColors.text(dialogCtx), fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Uygulama genelinde e-posta adresiniz yerine görünecek Ad Soyad bilginizi girin.',
                style: TextStyle(fontSize: 12, color: AppColors.subtext(dialogCtx)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                style: TextStyle(color: AppColors.text(dialogCtx)),
                decoration: InputDecoration(
                  hintText: 'Örn: Emirhan Yörük',
                  hintStyle: TextStyle(color: AppColors.subtext(dialogCtx)),
                  errorText: errorMsg,
                  filled: true,
                  fillColor: AppColors.subtle(dialogCtx),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('İptal'),
            ),
            ElevatedButton(
              onPressed: () async {
                final newName = controller.text.trim();
                final check = EmailValidator.validateFullName(newName);
                if (!check.isValid) {
                  setDialogState(() => errorMsg = check.errorMessage);
                  return;
                }
                await AuthRepository.saveLocalFullName(user.email, newName);
                final updated = UserSession()
                  ..email = user.email
                  ..token = user.token
                  ..userId = user.userId
                  ..role = user.role
                  ..fullName = newName;
                await ref.read(sessionManagerProvider).save(updated);
                if (mounted) {
                  setState(() => _fullNameFromApi = newName);
                }
                if (dialogCtx.mounted) Navigator.pop(dialogCtx);
              },
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
              child: const Text('Kaydet', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadProfileStats());
  }

  Future<void> _loadProfileStats() async {
    final user = ref.read(ramSessionProvider);
    if (user == null) return;
    final uid = user.userId;

    final diskName = await AuthRepository.loadCachedFullName(user.email);
    if (diskName != null && diskName.isNotEmpty && mounted) {
      setState(() => _fullNameFromApi ??= diskName);
    }

    final isTeacher = user.role == 'teacher';
    final apiClient = ref.read(apiClientProvider);

    if (isTeacher) {
      if (uid != null) {
        try {
          final res = await apiClient.get('/Teachers/$uid');
          if (ApiClient.isResponseSuccess(res)) {
            final data = ApiClient.unwrapData(res.data);
            if (data is Map<String, dynamic> && mounted) {
              final branch = data['branch']?.toString();
              final fn = data['fullName']?.toString() ??
                  '${data['firstName'] ?? ''} ${data['lastName'] ?? ''}'.trim();
              if (fn.isNotEmpty && !fn.contains('@')) {
                await AuthRepository.saveLocalFullName(user.email, fn);
              }
              if (!mounted) return;
              setState(() {
                if (fn.isNotEmpty && !fn.contains('@')) _fullNameFromApi = fn;
                if (branch != null && branch.isNotEmpty) _subtitleFromApi = '$branch Öğretmeni';
              });
            }
          }
        } catch (_) {}
      }

      final schedules = await ref.read(scheduleRepositoryProvider).getSchedules(teacherId: uid);
      var mentees = uid != null
          ? await ref.read(coachingRepositoryProvider).getMentorStudents(uid)
          : <Map<String, dynamic>>[];
      if (mentees.isEmpty) {
        mentees = await ref.read(schoolLookupRepositoryProvider).getAllStudents();
      }
      final homeworks = await ref.read(assignmentRepositoryProvider).getAllHomeworks();

      if (!mounted) return;
      setState(() {
        _teacherScheduleCount = schedules.length.toString();
        _teacherStudentCount = mentees.length.toString();
        _teacherHomeworkCount = homeworks.length.toString();
      });
      return;
    }

    if (uid == null) return;

    try {
      final res = await apiClient.get('/Students/$uid');
      if (ApiClient.isResponseSuccess(res)) {
        final data = ApiClient.unwrapData(res.data);
        if (data is Map<String, dynamic> && mounted) {
          final cls = data['classroomName']?.toString();
          final num = data['studentNumber']?.toString();
          final fn = data['fullName']?.toString() ??
              '${data['firstName'] ?? ''} ${data['lastName'] ?? ''}'.trim();
          if (fn.isNotEmpty && !fn.contains('@')) {
            await AuthRepository.saveLocalFullName(user.email, fn);
          }
          if (!mounted) return;
          setState(() {
            if (fn.isNotEmpty && !fn.contains('@')) _fullNameFromApi = fn;
            if (cls != null && cls.isNotEmpty) {
              _subtitleFromApi = num != null ? '$cls • No: $num' : cls;
            }
          });
        }
      }
    } catch (_) {}

    final dashboard = await ref.read(examRepositoryProvider).getStudentDashboard(uid);
    final attendances = await ref.read(attendanceRepositoryProvider).getStudentHistory(uid);
    final tasks = await ref.read(aiCoachRepositoryProvider).getStudentTasks(uid);
    final activeSeason = await ref.read(schoolLookupRepositoryProvider).getActiveSeasonName();

    if (!mounted) return;
    setState(() {
      if (activeSeason != null && activeSeason.isNotEmpty) {
        _seasonLabel = activeSeason;
      }
      if (dashboard != null && dashboard['averageScore'] != null) {
        _scoreText = dashboard['averageScore'].toString();
      }
      if (attendances.isNotEmpty) {
        final presentCount = attendances.where((a) => a['isPresent'] == true).length;
        final rate = (presentCount / attendances.length * 100).round();
        _attendanceRateText = '%$rate';
      }
      final activeCount = tasks.where((t) => t['isCompleted'] != true).length;
      _activeTasksText = activeCount.toString();
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(ramSessionProvider);
    final isTeacher = user?.role == 'teacher';
    final isDark = AppColors.isDark(context);

    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: AppBar(
        title: Text('Profil ve Hesap', style: TextStyle(color: AppColors.text(context), fontWeight: FontWeight.bold)),
        backgroundColor: AppColors.card(context),
        elevation: 0,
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
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 120),
        child: Column(
          children: [
            // 1. LACİVERT HERO KARTI
            Container(
              margin: const EdgeInsets.all(16),
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                gradient: isTeacher ? AppColors.teacherGradient : AppColors.primaryGradient,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [BoxShadow(color: AppColors.primary.withAlpha(50), blurRadius: 20, offset: const Offset(0, 8))],
              ),
              child: Column(
                children: [
                  Stack(
                    alignment: Alignment.bottomRight,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(color: Colors.white.withAlpha(230), shape: BoxShape.circle),
                        child: CircleAvatar(
                          radius: 40,
                          backgroundColor: AppColors.subtle(context),
                          child: Icon(Icons.person, size: 40, color: AppColors.subtext(context)),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.primary, width: 2),
                        ),
                        child: const Icon(Icons.camera_alt, size: 14, color: AppColors.primary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          _formatCleanFullName(user?.fullName, user?.email, isTeacher),
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Icon(Icons.verified, color: Colors.white, size: 18),
                      const SizedBox(width: 4),
                      InkWell(
                        onTap: () => _showEditNameDialog(user),
                        borderRadius: BorderRadius.circular(12),
                        child: const Padding(
                          padding: EdgeInsets.all(4),
                          child: Icon(Icons.edit_outlined, color: Colors.white70, size: 16),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _subtitleFromApi ?? (isTeacher ? 'Akademisyen' : 'Öğrenci'),
                    style: const TextStyle(fontSize: 13, color: Colors.white70),
                  ),
                  if (isTeacher) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(color: Colors.white.withAlpha(25), borderRadius: BorderRadius.circular(20)),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.cast_for_education_rounded, color: Colors.amber, size: 13),
                          SizedBox(width: 6),
                          Text('EduPulse Akademik Kadro', style: TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(color: Colors.black.withAlpha(35), borderRadius: BorderRadius.circular(16)),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          Column(children: [
                            Text(_teacherScheduleCount, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
                            Text('Ders Saati', style: TextStyle(fontSize: 10, color: Colors.white.withAlpha(200))),
                          ]),
                          Container(width: 1, height: 24, color: Colors.white.withAlpha(50)),
                          Column(children: [
                            Text(_teacherStudentCount, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
                            Text('Öğrenci', style: TextStyle(fontSize: 10, color: Colors.white.withAlpha(200))),
                          ]),
                          Container(width: 1, height: 24, color: Colors.white.withAlpha(50)),
                          Column(children: [
                            Text(_teacherHomeworkCount, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
                            Text('Aktif Ödev', style: TextStyle(fontSize: 10, color: Colors.white.withAlpha(200))),
                          ]),
                        ],
                      ),
                    ),
                  ] else ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(color: Colors.white.withAlpha(25), borderRadius: BorderRadius.circular(20)),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.school, color: Colors.white, size: 12),
                          SizedBox(width: 6),
                          Text('EduPulse Özel Öğretim Kursu', style: TextStyle(fontSize: 11, color: Colors.white)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(color: Colors.black.withAlpha(35), borderRadius: BorderRadius.circular(16)),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          Column(children: [
                            Text(_scoreText, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
                            Text('GNO / Puan', style: TextStyle(fontSize: 10, color: Colors.white.withAlpha(200))),
                          ]),
                          Container(width: 1, height: 24, color: Colors.white.withAlpha(50)),
                          Column(children: [
                            Text(_attendanceRateText, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
                            Text('Devam Oranı', style: TextStyle(fontSize: 10, color: Colors.white.withAlpha(200))),
                          ]),
                          Container(width: 1, height: 24, color: Colors.white.withAlpha(50)),
                          Column(children: [
                            Text(_activeTasksText, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
                            Text('Aktif Ödev', style: TextStyle(fontSize: 10, color: Colors.white.withAlpha(200))),
                          ]),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // 2. YAN YANA DURAN İKİ SEKME BUTONU (Tema Uyumlu)
            if (!isTeacher) ...[
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: AppColors.subtle(context),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.border(context)),
                ),
                child: Row(
                  children: [
                    _buildTabButton(context, 0, 'Cüzdan & Harçlar', Icons.account_balance_wallet_outlined),
                    _buildTabButton(context, 1, 'Sistem Ayarları', Icons.settings_outlined),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],

            // 3. SEÇİLEN SEKMEYE GÖRE DEĞİŞEN İÇERİK
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: (!isTeacher && _selectedTab == 0) ? _buildFinancialTab(context) : _buildSettingsTab(context),
            ),

            const SizedBox(height: 24),

            // 4. OTURUMU KAPAT BUTONU
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: ElevatedButton(
                onPressed: () async {
                  await ref.read(sessionManagerProvider).clear();
                  if (context.mounted) context.go(AppRoutes.login);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.statusError.withAlpha(isDark ? 35 : 22),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: AppColors.statusError.withAlpha(80)),
                  ),
                  minimumSize: const Size(double.infinity, 52),
                  elevation: 0,
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.logout_rounded, size: 18, color: AppColors.statusError),
                    SizedBox(width: 8),
                    Text('Oturumu Kapat', style: TextStyle(color: AppColors.statusError, fontWeight: FontWeight.bold, fontSize: 14)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  // SEKME 0: CÜZDAN & HARÇLAR (Koyu/Açık Tema Uyumlu Zengin Tasarım)
  // ===========================================================================
  Widget _buildFinancialTab(BuildContext context) {
    final user = ref.read(ramSessionProvider);
    if (user == null) return const SizedBox.shrink();

    final serverUserId = user.userId;
    final paymentsFuture = serverUserId == null
        ? Future.value(<Map<String, dynamic>>[])
        : ref.read(paymentRepositoryProvider).getUserPayments(serverUserId);

    final isDark = AppColors.isDark(context);

    return Padding(
      key: const ValueKey('cuzdan'),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: paymentsFuture,
        builder: (context, snapshot) {
          final payments = snapshot.data ?? [];
          final paidCount = payments.where((p) => p['isPaid'] == true).length;
          final pendingCount = payments.where((p) => p['isPaid'] == false).length;

          return Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppColors.card(context),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppColors.border(context)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(isDark ? 45 : 8),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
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
                          decoration: BoxDecoration(
                            color: AppColors.interactiveBlue.withAlpha(24),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.receipt_long_rounded, color: AppColors.interactiveBlue, size: 18),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'Dönem Taksit Takibi',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.text(context)),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppColors.interactiveBlue.withAlpha(24),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _seasonLabel,
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.interactiveBlue),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Ödemeler dershane veznesinden veya kurumsal havale ile yapılmaktadır.',
                  style: TextStyle(fontSize: 12, color: AppColors.subtext(context)),
                ),
                if (payments.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.subtle(context),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.check_circle, size: 15, color: AppColors.statusSuccess),
                            const SizedBox(width: 6),
                            Text('$paidCount Ödendi', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                          ],
                        ),
                        Row(
                          children: [
                            const Icon(Icons.schedule, size: 15, color: AppColors.statusWarning),
                            const SizedBox(width: 6),
                            Text('$pendingCount Bekleyen', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                          ],
                        ),
                        GestureDetector(
                          onTap: () => context.push(AppRoutes.payments),
                          child: const Text('Tüm Detay →', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.interactiveBlue)),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),

                if (snapshot.connectionState == ConnectionState.waiting)
                  const Center(child: Padding(padding: EdgeInsets.all(20.0), child: CircularProgressIndicator(color: AppColors.primary)))
                else if (payments.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppColors.subtle(context),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      'Veritabanında size ait ödeme kaydı bulunmuyor.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.subtext(context), fontSize: 13),
                    ),
                  )
                else
                  Column(
                    children: payments.map((payment) {
                      return _buildPaymentStatusItem(
                        context,
                        payment['title'] ?? 'Bilinmeyen Taksit',
                        payment['subtitle'] ?? 'Durum Belirtilmedi',
                        '₺ ${payment['amount'] ?? '0,00'}',
                        payment['isPaid'],
                      );
                    }).toList(),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  // ===========================================================================
  // SEKME 1: SİSTEM AYARLARI (Koyu Modda Yazıların Net Göründüğü Tasarım)
  // ===========================================================================
  Widget _buildSettingsTab(BuildContext context) {
    final isDark = ref.watch(themeModeProvider) == ThemeMode.dark;
    return Padding(
      key: const ValueKey('ayarlar'),
      padding: const EdgeInsets.symmetric(horizontal: 16),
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
            Text('Görünüm ve Tercihler', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.text(context))),
            const SizedBox(height: 16),

            _buildSwitchRow(
              context,
              Icons.dark_mode_outlined,
              'Koyu Tema (Dark Mode)',
              isDark ? 'Şu an Koyu Mod aktif' : 'Şu an Açık Mod aktif',
              isDark,
              (val) {
                ref.read(themeModeProvider.notifier).state = val ? ThemeMode.dark : ThemeMode.light;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(val ? 'Koyu Tema Aktifleştirildi' : 'Açık Tema Aktifleştirildi'),
                    duration: const Duration(seconds: 1),
                  ),
                );
              },
            ),
            Divider(height: 24, color: AppColors.border(context)),

            _buildSwitchRow(
              context,
              Icons.fingerprint,
              'Biyometrik Giriş',
              'FaceID veya Parmak İzi ile koruma',
              _isBiometricEnabled,
              (val) {
                setState(() => _isBiometricEnabled = val);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      val
                          ? 'Biyometrik Giriş (FaceID / Parmak İzi) koruması aktifleştirildi.'
                          : 'Biyometrik Giriş koruması devre dışı bırakıldı.',
                    ),
                    duration: const Duration(seconds: 1),
                  ),
                );
              },
            ),
            Divider(height: 24, color: AppColors.border(context)),

            _buildSwitchRow(
              context,
              Icons.notifications_active_outlined,
              'Anlık Bildirimler',
              'Ödev ve sınav hatırlatıcıları',
              _isNotificationsEnabled,
              (val) {
                setState(() => _isNotificationsEnabled = val);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      val
                          ? 'Anlık sınav, ödev ve muhasebe bildirimleri açıldı.'
                          : 'Anlık bildirimler sessize alındı.',
                    ),
                    duration: const Duration(seconds: 1),
                  ),
                );
              },
            ),
            Divider(height: 24, color: AppColors.border(context)),

            _buildNavRow(
              context,
              Icons.password_rounded,
              'Şifre Güncelle',
              'Kurumsal şifrenizi değiştirin',
              onTap: () => _showPasswordChangeSheet(context),
            ),
            Divider(height: 24, color: AppColors.border(context)),
            _buildNavRow(
              context,
              Icons.language_rounded,
              'Uygulama Dili',
              'Türkçe (TR)',
              onTap: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Kurumsal dil paketi: Türkçe (TR) aktif.'),
                    duration: Duration(seconds: 1),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showPasswordChangeSheet(BuildContext context) {
    final TextEditingController passwordController = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheetCtx) {
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(sheetCtx).viewInsets.bottom, left: 24, right: 24, top: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Şifre Güncelle', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.text(context))),
              const SizedBox(height: 8),
              Text('Hesap güvenliğiniz için yeni şifrenizi girin.', style: TextStyle(fontSize: 13, color: AppColors.subtext(context))),
              const SizedBox(height: 20),
              TextField(
                controller: passwordController,
                obscureText: true,
                style: TextStyle(color: AppColors.text(context)),
                decoration: InputDecoration(
                  hintText: 'Yeni Şifre',
                  hintStyle: TextStyle(color: AppColors.subtext(context)),
                  prefixIcon: Icon(Icons.lock_outline, color: AppColors.subtext(context)),
                  filled: true,
                  fillColor: AppColors.subtle(context),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  minimumSize: const Size(double.infinity, 50),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  elevation: 0,
                ),
                onPressed: () async {
                  final newPassword = passwordController.text.trim();
                  if (newPassword.isEmpty) return;
                  final currentUser = ref.read(ramSessionProvider);
                  final serverUserId = currentUser?.userId;
                  if (serverUserId == null) {
                    Navigator.pop(sheetCtx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Oturum bilgisi eksik.'), backgroundColor: Colors.red),
                    );
                    return;
                  }
                  final success = await ref.read(userRepositoryProvider).updateProfile(serverUserId, {'Password': newPassword});
                  if (sheetCtx.mounted) {
                    Navigator.pop(sheetCtx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(success ? 'Şifreniz güncellendi!' : 'Başarısız oldu.'),
                        backgroundColor: success ? Colors.green : Colors.red,
                      ),
                    );
                  }
                },
                child: const Text('Şifreyi Kaydet', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ),
              const SizedBox(height: 24),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTabButton(BuildContext context, int index, String title, IconData icon) {
    final isSelected = _selectedTab == index;
    final isDark = AppColors.isDark(context);
    final activeBg = isDark ? AppColors.interactiveBlue.withAlpha(45) : AppColors.card(context);
    final activeTextColor = isDark ? Colors.white : AppColors.primary;

    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedTab = index),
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
              Icon(icon, size: 18, color: isSelected ? activeTextColor : AppColors.subtext(context)),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                  color: isSelected ? activeTextColor : AppColors.subtext(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSwitchRow(
    BuildContext context,
    IconData icon,
    String title,
    String subtitle,
    bool value,
    ValueChanged<bool> onChanged,
  ) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: AppColors.subtle(context), shape: BoxShape.circle),
          child: Icon(icon, size: 18, color: AppColors.interactiveBlue),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.text(context))),
              const SizedBox(height: 2),
              Text(subtitle, style: TextStyle(fontSize: 11, color: AppColors.subtext(context))),
            ],
          ),
        ),
        Switch(
          value: value,
          onChanged: onChanged,
          activeThumbColor: AppColors.interactiveBlue,
          activeTrackColor: AppColors.interactiveBlue.withAlpha(70),
        ),
      ],
    );
  }

  Widget _buildNavRow(
    BuildContext context,
    IconData icon,
    String title,
    String subtitle, {
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        color: Colors.transparent,
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: AppColors.subtle(context), shape: BoxShape.circle),
              child: Icon(icon, size: 18, color: AppColors.interactiveBlue),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.text(context))),
                  const SizedBox(height: 2),
                  Text(subtitle, style: TextStyle(fontSize: 11, color: AppColors.subtext(context))),
                ],
              ),
            ),
            Icon(Icons.chevron_right, size: 18, color: AppColors.subtext(context)),
          ],
        ),
      ),
    );
  }

  Widget _buildPaymentStatusItem(
    BuildContext context,
    String title,
    String subtitle,
    String amount,
    bool? isPaid,
  ) {
    final isDark = AppColors.isDark(context);
    Color statusColor = AppColors.statusSuccess;
    IconData statusIcon = Icons.check_circle_rounded;
    if (isPaid == false) {
      statusColor = AppColors.statusWarning;
      statusIcon = Icons.pending_actions_rounded;
    } else if (isPaid == null) {
      statusColor = AppColors.subtext(context);
      statusIcon = Icons.hourglass_top_rounded;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? AppColors.subtle(context).withAlpha(180) : AppColors.bg(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: statusColor.withAlpha(isDark ? 65 : 45)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(color: statusColor.withAlpha(26), shape: BoxShape.circle),
            child: Icon(statusIcon, color: statusColor, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.text(context))),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    color: isPaid == false ? AppColors.statusWarning : AppColors.subtext(context),
                    fontWeight: isPaid == false ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
              ],
            ),
          ),
          Text(amount, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.text(context))),
        ],
      ),
    );
  }
}
