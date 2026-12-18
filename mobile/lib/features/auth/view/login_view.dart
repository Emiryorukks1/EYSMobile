// Dosyanın Amacı: Sadece Öğrenci ve Akademisyen girişine izin veren,
// seçilen rol ile hesaptaki rolü doğrulayan, Koyu/Açık tema uyumlu ve API bağlantılı kurumsal giriş ekranı.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/database/entities/user_session.dart';
import '../../../core/router/app_router.dart';
import '../../../core/session/session_manager.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/validation/email_validator.dart';
import '../../../ui/theme/app_colors.dart';
import '../repository/auth_repository.dart';

class LoginView extends ConsumerStatefulWidget {
  const LoginView({super.key});

  @override
  ConsumerState<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends ConsumerState<LoginView> {
  String _selectedRole = 'student';
  bool _isLoading = false;

  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Color get _activeColor => _selectedRole == 'teacher' ? AppColors.moduleAssignments : AppColors.interactiveBlue;
  IconData get _activeIcon => _selectedRole == 'teacher' ? Icons.cast_for_education_rounded : Icons.school_rounded;
  String get _welcomeText => _selectedRole == 'teacher' ? 'Akademisyen Portalı Girişi' : 'Öğrenci Portalı Girişi';

  void _showForgotPasswordSheet() {
    final emailController = TextEditingController();
    bool isChecking = false;
    String? errorText;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(sheetCtx).viewInsets.bottom, left: 24, right: 24, top: 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Şifre Sıfırlama', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.text(sheetCtx))),
                const SizedBox(height: 10),
                Text(
                  'Sisteme kayıtlı ve geçerli e-posta adresinizi girerek şifre sıfırlama talep edebilirsiniz.',
                  style: TextStyle(color: AppColors.subtext(sheetCtx), fontSize: 13),
                ),
                const SizedBox(height: 16),
                if (errorText != null) ...[
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.statusError.withAlpha(24),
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
                TextField(
                  controller: emailController,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  enableSuggestions: false,
                  style: TextStyle(color: AppColors.text(sheetCtx)),
                  decoration: InputDecoration(
                    hintText: 'Kayıtlı e-posta adresiniz (Örn: ad.soyad@gmail.com)',
                    hintStyle: TextStyle(color: AppColors.subtext(sheetCtx)),
                    prefixIcon: Icon(Icons.email_outlined, color: AppColors.subtext(sheetCtx)),
                    filled: true,
                    fillColor: AppColors.subtle(sheetCtx),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: isChecking
                        ? null
                        : () async {
                            final email = emailController.text.trim();
                            final formatCheck = EmailValidator.validateFormat(email);
                            if (!formatCheck.isValid) {
                              setSheetState(() => errorText = formatCheck.errorMessage);
                              return;
                            }

                            setSheetState(() {
                              isChecking = true;
                              errorText = null;
                            });

                            final dnsResult = await EmailValidator.validateFullWithDns(email);
                            if (!sheetCtx.mounted) return;

                            if (!dnsResult.isValid) {
                              setSheetState(() {
                                isChecking = false;
                                errorText = dnsResult.errorMessage;
                              });
                              return;
                            }

                            Navigator.pop(sheetCtx);
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('E-posta alan adı doğrulandı. Şifre sıfırlama talebiniz kurum yönetimine iletildi.'),
                                  backgroundColor: AppColors.statusSuccess,
                                ),
                              );
                            }
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _activeColor,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: isChecking
                        ? const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                              ),
                              SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  'E-posta doğrulanıyor...',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          )
                        : const Text('Sıfırlama Talebi Gönder', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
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

  void _showRegisterSheet() {
    final nameController = TextEditingController();
    final emailController = TextEditingController();
    final passwordController = TextEditingController();
    final branchController = TextEditingController(text: 'Matematik');
    bool isSubmitting = false;
    String submitLabel = 'Hesap oluşturuluyor...';
    String? feedbackText;
    bool isFeedbackSuccess = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(sheetCtx).viewInsets.bottom, left: 24, right: 24, top: 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: _activeColor.withAlpha(24), shape: BoxShape.circle),
                      child: Icon(_activeIcon, color: _activeColor, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _selectedRole == 'teacher' ? 'Akademisyen Hesabı Oluştur' : 'Öğrenci Hesabı Oluştur',
                            style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: AppColors.text(sheetCtx)),
                          ),
                          Text(
                            'EYS Canlı Sunucusuna (${_selectedRole == 'teacher' ? 'Teacher' : 'Student'}) kaydı açılır.',
                            style: TextStyle(color: AppColors.subtext(sheetCtx), fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // Pencere İçi Geri Bildirim Kutusu (SnackBar altta kalsa bile kullanıcı anında görür!)
                if (feedbackText != null) ...[
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: (isFeedbackSuccess ? AppColors.statusSuccess : AppColors.statusError).withAlpha(24),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: (isFeedbackSuccess ? AppColors.statusSuccess : AppColors.statusError).withAlpha(90),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          isFeedbackSuccess ? Icons.check_circle_rounded : Icons.error_outline_rounded,
                          color: isFeedbackSuccess ? AppColors.statusSuccess : AppColors.statusError,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            feedbackText!,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: isFeedbackSuccess ? AppColors.statusSuccess : AppColors.statusError,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                TextField(
                  controller: nameController,
                  style: TextStyle(color: AppColors.text(sheetCtx)),
                  decoration: InputDecoration(
                    hintText: 'Ad Soyad (Örn: Emirhan Yörük)',
                    hintStyle: TextStyle(color: AppColors.subtext(sheetCtx)),
                    prefixIcon: Icon(Icons.person_outline, color: AppColors.subtext(sheetCtx)),
                    filled: true,
                    fillColor: AppColors.subtle(sheetCtx),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 12),
                if (_selectedRole == 'teacher') ...[
                  TextField(
                    controller: branchController,
                    style: TextStyle(color: AppColors.text(sheetCtx)),
                    decoration: InputDecoration(
                      hintText: 'Branş / Bölüm (Örn: Matematik)',
                      hintStyle: TextStyle(color: AppColors.subtext(sheetCtx)),
                      prefixIcon: Icon(Icons.cast_for_education_outlined, color: AppColors.subtext(sheetCtx)),
                      filled: true,
                      fillColor: AppColors.subtle(sheetCtx),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: emailController,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  enableSuggestions: false,
                  style: TextStyle(color: AppColors.text(sheetCtx)),
                  decoration: InputDecoration(
                    hintText: 'Gerçek E-posta Adresiniz (Örn: ad.soyad@gmail.com)',
                    hintStyle: TextStyle(color: AppColors.subtext(sheetCtx)),
                    prefixIcon: Icon(Icons.email_outlined, color: AppColors.subtext(sheetCtx)),
                    filled: true,
                    fillColor: AppColors.subtle(sheetCtx),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    'E-posta alan adının aktif mail sunucusu (MX) kayıt sırasında canlı doğrulanır.',
                    style: TextStyle(fontSize: 11, color: AppColors.subtext(sheetCtx)),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: passwordController,
                  obscureText: true,
                  style: TextStyle(color: AppColors.text(sheetCtx)),
                  decoration: InputDecoration(
                    hintText: 'Şifre Belirleyin (En az 6 karakter)',
                    hintStyle: TextStyle(color: AppColors.subtext(sheetCtx)),
                    prefixIcon: Icon(Icons.lock_outline, color: AppColors.subtext(sheetCtx)),
                    filled: true,
                    fillColor: AppColors.subtle(sheetCtx),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: isSubmitting
                        ? null
                        : () async {
                            final name = nameController.text.trim();
                            final email = emailController.text.trim();
                            final rawPassword = passwordController.text;
                            final password = rawPassword.trim();

                            final nameCheck = EmailValidator.validateFullName(name);
                            if (!nameCheck.isValid) {
                              setSheetState(() {
                                isFeedbackSuccess = false;
                                feedbackText = nameCheck.errorMessage;
                              });
                              return;
                            }

                            final formatCheck = EmailValidator.validateFormat(email);
                            if (!formatCheck.isValid) {
                              setSheetState(() {
                                isFeedbackSuccess = false;
                                feedbackText = formatCheck.errorMessage;
                              });
                              return;
                            }

                            if (rawPassword.contains(' ')) {
                              setSheetState(() {
                                isFeedbackSuccess = false;
                                feedbackText = 'Şifre boşluk karakteri içeremez.';
                              });
                              return;
                            }

                            if (password.length < 6) {
                              setSheetState(() {
                                isFeedbackSuccess = false;
                                feedbackText = 'Şifreniz en az 6 karakter olmalıdır.';
                              });
                              return;
                            }

                            setSheetState(() {
                              isSubmitting = true;
                              submitLabel = 'E-posta sunucusu doğrulanıyor...';
                              feedbackText = null;
                            });

                            final dnsCheck = await EmailValidator.validateFullWithDns(email);
                            if (!sheetCtx.mounted) return;
                            if (!dnsCheck.isValid) {
                              setSheetState(() {
                                isSubmitting = false;
                                isFeedbackSuccess = false;
                                feedbackText = dnsCheck.errorMessage;
                              });
                              return;
                            }

                            setSheetState(() {
                              submitLabel = 'Hesap oluşturuluyor...';
                            });

                            final outcome = await ref.read(authRepositoryProvider).registerWithDetails(
                                  fullName: name,
                                  usernameOrEmail: email,
                                  password: password,
                                  role: _selectedRole,
                                  branch: branchController.text.trim(),
                                  skipDnsCheck: true,
                                );

                            if (!sheetCtx.mounted) return;
                            setSheetState(() {
                              isSubmitting = false;
                              isFeedbackSuccess = outcome.success;
                              feedbackText = outcome.message;
                            });

                            if (outcome.success) {
                              _emailController.text = email;
                              _passwordController.text = password;
                              await Future.delayed(const Duration(milliseconds: 900));
                              if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(outcome.message),
                                    backgroundColor: AppColors.statusSuccess,
                                  ),
                                );
                              }
                            }
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _activeColor,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: isSubmitting
                        ? Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                              ),
                              const SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  submitLabel,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                                ),
                              ),
                            ],
                          )
                        : Text(
                            _selectedRole == 'teacher' ? 'Akademisyen Olarak Kayıt Ol' : 'Öğrenci Olarak Kayıt Ol',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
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

  Future<void> _handleLogin() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();

    if (email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lütfen kullanıcı adı/e-posta ve şifrenizi girin.'), backgroundColor: AppColors.statusError),
      );
      return;
    }

    if (email.contains('@')) {
      final formatCheck = EmailValidator.validateFormat(email);
      if (!formatCheck.isValid) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(formatCheck.errorMessage ?? 'Geçersiz e-posta adresi.'),
            backgroundColor: AppColors.statusError,
          ),
        );
        return;
      }
    }

    setState(() => _isLoading = true);

    try {
      if (email.contains('@')) {
        final dnsCheck = await EmailValidator.validateFullWithDns(email);
        if (!dnsCheck.isValid) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(dnsCheck.errorMessage ?? 'E-posta alan adı doğrulanamadı.'),
                backgroundColor: AppColors.statusError,
              ),
            );
          }
          return;
        }
      }

      final result = await ref.read(authRepositoryProvider).login(email, password);

      if (result != null && result.token != null && result.token!.trim().isNotEmpty) {
        final serverRole = (result.role ?? '').toLowerCase();
        final isTeacherAccount = serverRole == 'teacher' || serverRole == 'admin';
        final isStudentAccount = serverRole == 'student';

        // ROL DOĞRULAMASI: Öğrenci hesabıyla Akademisyen sekmesinden (veya tersi) girişi engelle!
        if (_selectedRole == 'teacher' && isStudentAccount) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Bu hesap bir Öğrenci hesabıdır! Lütfen "Öğrenci Girişi" sekmesinden giriş yapın veya yeni Akademisyen kaydı oluşturun.'),
                backgroundColor: AppColors.statusError,
                duration: Duration(seconds: 3),
              ),
            );
          }
          return;
        }

        if (_selectedRole == 'student' && isTeacherAccount) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Bu hesap bir Akademisyen hesabıdır! Lütfen "Akademisyen Girişi" sekmesinden giriş yapın.'),
                backgroundColor: AppColors.statusError,
                duration: Duration(seconds: 3),
              ),
            );
          }
          return;
        }

        final effectiveRole = isTeacherAccount
            ? 'teacher'
            : (isStudentAccount ? 'student' : _selectedRole);

        final cachedFullName = result.fullName ?? await AuthRepository.loadCachedFullName(email);

        final newSession = UserSession()
          ..email = email
          ..token = result.token
          ..userId = result.userId
          ..fullName = cachedFullName
          ..role = effectiveRole;

        await ref.read(sessionManagerProvider).save(newSession);

        if (mounted) context.go(AppRoutes.dashboard);
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Bu e-posta/hesap sistemde kayıtlı değil veya şifre hatalı!'),
              backgroundColor: AppColors.statusError,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sunucu bağlantı hatası oluştu.'), backgroundColor: AppColors.statusError),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);

    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: isDark ? 'Açık Temaya Geç' : 'Koyu Temaya Geç',
            icon: Icon(
              isDark ? Icons.light_mode_rounded : Icons.dark_mode_outlined,
              color: isDark ? Colors.amber : AppColors.subtext(context),
              size: 22,
            ),
            onPressed: () {
              ref.read(themeModeProvider.notifier).state =
                  isDark ? ThemeMode.light : ThemeMode.dark;
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SizedBox(height: 16),
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: _activeColor.withAlpha(25),
                  shape: BoxShape.circle,
                  border: Border.all(color: _activeColor.withAlpha(70)),
                ),
                child: Icon(_activeIcon, size: 46, color: _activeColor),
              ),
              const SizedBox(height: 20),
              Text(
                'EduPulse',
                style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold, color: AppColors.text(context), letterSpacing: -0.8),
              ),
              const SizedBox(height: 6),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: Text(
                  _welcomeText,
                  key: ValueKey(_welcomeText),
                  style: TextStyle(fontSize: 15, color: AppColors.subtext(context)),
                ),
              ),
              const SizedBox(height: 32),

              // Öğrenci / Akademisyen Seçici
              Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: AppColors.subtle(context),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border(context)),
                ),
                child: Row(
                  children: [
                    _buildRoleTab(context, 'student', 'Öğrenci Girişi'),
                    _buildRoleTab(context, 'teacher', 'Akademisyen Girişi'),
                  ],
                ),
              ),
              const SizedBox(height: 28),

              TextField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                enableSuggestions: false,
                style: TextStyle(color: AppColors.text(context)),
                decoration: InputDecoration(
                  hintText: 'Kullanıcı Adı veya Kurumsal E-posta',
                  hintStyle: TextStyle(color: AppColors.subtext(context)),
                  prefixIcon: Icon(Icons.alternate_email_rounded, color: AppColors.subtext(context)),
                  filled: true,
                  fillColor: AppColors.card(context),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: AppColors.border(context))),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: AppColors.border(context))),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _passwordController,
                obscureText: true,
                style: TextStyle(color: AppColors.text(context)),
                onSubmitted: (_) => _handleLogin(),
                decoration: InputDecoration(
                  hintText: 'Şifre',
                  hintStyle: TextStyle(color: AppColors.subtext(context)),
                  prefixIcon: Icon(Icons.lock_outline_rounded, color: AppColors.subtext(context)),
                  filled: true,
                  fillColor: AppColors.card(context),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: AppColors.border(context))),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: AppColors.border(context))),
                ),
              ),
              const SizedBox(height: 8),

              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _showForgotPasswordSheet,
                  child: Text('Şifremi Unuttum', style: TextStyle(fontWeight: FontWeight.bold, color: _activeColor)),
                ),
              ),
              const SizedBox(height: 16),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _handleLogin,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _activeColor,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    elevation: 0,
                  ),
                  child: _isLoading
                      ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : Text(
                          _selectedRole == 'teacher' ? 'Akademisyen Girişi Yap' : 'Öğrenci Girişi Yap',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('Henüz hesabınız yok mu?', style: TextStyle(color: AppColors.subtext(context), fontSize: 13)),
                  TextButton(
                    onPressed: _showRegisterSheet,
                    child: Text('Kayıt Ol', style: TextStyle(fontWeight: FontWeight.bold, color: _activeColor, fontSize: 13)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRoleTab(BuildContext context, String roleValue, String title) {
    final isSelected = _selectedRole == roleValue;
    final isDark = AppColors.isDark(context);
    final activeBg = isDark ? _activeColor.withAlpha(45) : AppColors.card(context);

    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedRole = roleValue),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: isSelected ? activeBg : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: isSelected && isDark ? Border.all(color: _activeColor.withAlpha(110)) : null,
          ),
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
              color: isSelected ? (isDark ? Colors.white : _activeColor) : AppColors.subtext(context),
            ),
          ),
        ),
      ),
    );
  }
}
