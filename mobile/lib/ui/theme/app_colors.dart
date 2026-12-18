import 'package:flutter/material.dart';

class AppColors {
  // --- ANA MARKA RENKLERİ ---
  static const Color primary = Color(0xFF1E40AF);
  static const Color primaryDark = Color(0xFF0F172A);
  static const Color interactiveBlue = Color(0xFF2563EB);
  static const Color accentIndigo = Color(0xFF4F46E5);
  static const Color accentCyan = Color(0xFF06B6D4);

  // --- AÇIK TEMA YÜZEY VE ARKA PLAN ---
  static const Color background = Color(0xFFF8FAFC);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceSubtle = Color(0xFFF1F5F9);

  // --- KOYU TEMA YÜZEY VE ARKA PLAN ---
  static const Color darkBackground = Color(0xFF0B1120);
  static const Color darkSurface = Color(0xFF1E293B);
  static const Color darkSurfaceSubtle = Color(0xFF334155);

  // --- TİPOGRAFİ VE ÇİZGİLER ---
  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textSecondary = Color(0xFF64748B);
  static const Color divider = Color(0xFFE2E8F0);

  static const Color darkTextPrimary = Color(0xFFF8FAFC);
  static const Color darkTextSecondary = Color(0xFF94A3B8);
  static const Color darkDivider = Color(0xFF334155);

  // --- MODÜL KİMLİK RENKLERİ ---
  static const Color moduleAttendance = Color(0xFFF59E0B);
  static const Color moduleAssignments = Color(0xFF8B5CF6);
  static const Color moduleExams = Color(0xFFEF4444);
  static const Color modulePayments = Color(0xFF10B981);

  // --- DURUM (STATUS) RENKLERİ ---
  static const Color statusSuccess = Color(0xFF10B981);
  static const Color statusSuccessBg = Color(0xFFD1FAE5);
  static const Color statusWarning = Color(0xFFF59E0B);
  static const Color statusWarningBg = Color(0xFFFEF3C7);
  static const Color statusError = Color(0xFFEF4444);
  static const Color statusErrorBg = Color(0xFFFEE2E2);
  static const Color statusInfo = Color(0xFF2563EB);
  static const Color statusInfoBg = Color(0xFFDBEAFE);

  // --- MODERN GRADYANLAR ---
  static const LinearGradient primaryGradient = LinearGradient(
    colors: [Color(0xFF1E40AF), Color(0xFF0F2942)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient teacherGradient = LinearGradient(
    colors: [Color(0xFF312E81), Color(0xFF1E40AF)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // --- TEMA DUYARLI YARDIMCILAR (Açık/Koyu Otomatik Uyum) ---
  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color bg(BuildContext context) =>
      isDark(context) ? darkBackground : background;

  static Color card(BuildContext context) =>
      isDark(context) ? darkSurface : surface;

  static Color subtle(BuildContext context) =>
      isDark(context) ? darkSurfaceSubtle : surfaceSubtle;

  static Color text(BuildContext context) =>
      isDark(context) ? darkTextPrimary : textPrimary;

  static Color subtext(BuildContext context) =>
      isDark(context) ? darkTextSecondary : textSecondary;

  static Color border(BuildContext context) =>
      isDark(context) ? darkDivider : divider;
}
