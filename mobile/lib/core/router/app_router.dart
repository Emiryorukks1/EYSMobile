// Dosyanın Amacı: Tüm uygulamadaki sayfa geçişlerinin tanımlandığı merkezdir.
// routerProvider tema veya oturum yenilenmelerinde yeniden oluşturulmaz, böylece
// sayfalar arası geçişte veya geri dönüşte SplashView'a (mavi ekrana) düşmez.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/ai_coach/view/ai_coach_view.dart';
import '../../features/ai_coach/view/focus_timer_view.dart';
import '../../features/ai_coach/view/roadmap_view.dart';
import '../../features/analytics/view/teacher_analytics_view.dart';
import '../../features/assignments/view/assignments_view.dart';
import '../../features/attendance/view/attendance_view.dart';
import '../../features/auth/view/login_view.dart';
import '../../features/coaching/view/coaching_view.dart';
import '../../features/dashboard/view/dashboard_view.dart';
import '../../features/exams/view/exams_view.dart';
import '../../features/payments/view/payments_view.dart';
import '../../features/profile/view/profile_view.dart';
import '../../features/schedule/view/teacher_schedule_view.dart';
import '../../features/splash/view/splash_view.dart';

/// Uygulama genelinde kullanılan rota sabitleri.
class AppRoutes {
  static const String splash = '/splash';
  static const String login = '/login';
  static const String dashboard = '/dashboard';
  static const String attendance = '/attendance';
  static const String assignments = '/assignments';
  static const String exams = '/exams';
  static const String payments = '/payments';
  static const String profile = '/profile';
  static const String schedule = '/schedule';
  static const String coaching = '/coaching';
  static const String analytics = '/analytics';
  static const String aiCoach = '/ai-coach';
  static const String roadmap = '/ai-coach/roadmap';
  static const String focusTimer = '/ai-coach/focus-timer';
}

final GoRouter _appRouter = GoRouter(
  initialLocation: AppRoutes.splash,
  errorBuilder: (context, state) => const DashboardView(),
  routes: [
    GoRoute(
      path: AppRoutes.splash,
      builder: (context, state) => const SplashView(),
    ),
    GoRoute(
      path: AppRoutes.login,
      builder: (context, state) => const LoginView(),
    ),
    GoRoute(
      path: AppRoutes.dashboard,
      builder: (context, state) => const DashboardView(),
    ),
    GoRoute(
      path: AppRoutes.attendance,
      builder: (context, state) => const AttendanceView(),
    ),
    GoRoute(
      path: AppRoutes.assignments,
      builder: (context, state) => const AssignmentView(),
    ),
    GoRoute(
      path: AppRoutes.exams,
      builder: (context, state) => const ExamsView(),
    ),
    GoRoute(
      path: AppRoutes.payments,
      builder: (context, state) => const PaymentsView(),
    ),
    GoRoute(
      path: AppRoutes.profile,
      builder: (context, state) => const ProfileView(),
    ),
    GoRoute(
      path: AppRoutes.schedule,
      builder: (context, state) => const TeacherScheduleView(),
    ),
    GoRoute(
      path: AppRoutes.coaching,
      builder: (context, state) => const CoachingView(),
    ),
    GoRoute(
      path: AppRoutes.analytics,
      builder: (context, state) => const TeacherAnalyticsView(),
    ),
    GoRoute(
      path: AppRoutes.aiCoach,
      builder: (context, state) => const AiCoachView(),
    ),
    GoRoute(
      path: AppRoutes.roadmap,
      builder: (context, state) => const RoadmapView(),
    ),
    GoRoute(
      path: AppRoutes.focusTimer,
      builder: (context, state) => const FocusTimerView(),
    ),
  ],
);

final routerProvider = Provider<GoRouter>((ref) => _appRouter);

/// Güvenli geri dönüş yardımcısı: Yığın boşsa mavi ekrana/boşluğa düşmek yerine Dashboard'a döner.
void safePopOrDashboard(BuildContext context) {
  if (context.canPop()) {
    context.pop();
  } else {
    context.go(AppRoutes.dashboard);
  }
}
