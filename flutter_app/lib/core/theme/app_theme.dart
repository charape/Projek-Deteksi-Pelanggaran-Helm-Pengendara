import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

/// 6 Preset Warna Elegan × 2 Mode (Terang & Gelap) MotoCheck / CekHelm.
enum AppThemePreset {
  emeraldPorcelain,
  tacticalPolriNavy,
  obsidianMinimalLux,
  royalAmethyst,
  crimsonRuby,
  oceanArcticCyan,
}

/// 3 Gaya Animasi Transisi Tema 60fps (750ms).
enum ThemeTransitionStyle {
  diagonalSlash,
  radialWave,
  silkAurora,
}

class AppPresetPalette {
  final AppThemePreset preset;
  final String name;
  final String subtitleId;
  final String subtitleEn;
  final Color accentLight;
  final Color bgLight;
  final Color borderLight;
  final Color accentDark;
  final Color bgDark;
  final Color surfaceDark;
  final Color surfaceElevatedDark;
  final Color borderDark;
  final List<Color> heroLightColors;
  final List<Color> heroDarkColors;

  const AppPresetPalette({
    required this.preset,
    required this.name,
    required this.subtitleId,
    required this.subtitleEn,
    required this.accentLight,
    required this.bgLight,
    required this.borderLight,
    required this.accentDark,
    required this.bgDark,
    required this.surfaceDark,
    required this.surfaceElevatedDark,
    required this.borderDark,
    required this.heroLightColors,
    required this.heroDarkColors,
  });

  LinearGradient get heroLightGradient => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: heroLightColors,
      );

  LinearGradient get heroDarkGradient => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: heroDarkColors,
      );
}

/// Palet warna & sistem desain elegan dua arah (Mode Cerah & Mode Malam) CekHelm / MotoCheck.
class AppColors {
  AppColors._();

  // Aksen Default (Emerald Porcelain — selaras logo resmi MotoCheck)
  static const Color navy = Color(0xFF0B0F19);
  static const Color primaryBlue = Color(0xFF059669);
  static const Color primaryBlueDark = Color(0xFF34D399);
  static const Color accentIndigo = Color(0xFF10B981);
  static const Color accentViolet = Color(0xFF0F766E);

  // Status Semantik
  static const Color compliant = Color(0xFF10B981);
  static const Color compliantSoftLight = Color(0xFFECFDF5);
  static const Color compliantSoftDark = Color(0xFF064E3B);

  static const Color violation = Color(0xFFE11D48);
  static const Color violationSoftLight = Color(0xFFFFF1F2);
  static const Color violationSoftDark = Color(0xFF4C0519);

  static const Color warning = Color(0xFFF59E0B);

  // Permukaan Mode Cerah (Porcelain & Elevated White)
  static const Color lightBackground = Color(0xFFF4F7F6);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceSubtle = Color(0xFFECF2F0);
  static const Color lightBorder = Color(0xFFDDE6E3);
  static const Color lightTextPrimary = Color(0xFF0B0F19);
  static const Color lightTextSecondary = Color(0xFF475569);

  // Permukaan Mode Malam (Deep Charcoal Slate)
  static const Color darkBackground = Color(0xFF071311);
  static const Color darkSurface = Color(0xFF0E1D1A);
  static const Color darkSurfaceElevated = Color(0xFF142824);
  static const Color darkBorder = Color(0xFF1F3B35);
  static const Color darkTextPrimary = Color(0xFFF8FAFC);
  static const Color darkTextSecondary = Color(0xFF94A3B8);

  // Gradien Elegan Default
  static const LinearGradient heroLightGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF0B0F19), Color(0xFF064E3B), Color(0xFF059669)],
  );

  static const LinearGradient heroDarkGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF071311), Color(0xFF064E3B), Color(0xFF0F2F28)],
  );
}

class AppTheme {
  AppTheme._();

  static const List<AppPresetPalette> presets = [
    AppPresetPalette(
      preset: AppThemePreset.emeraldPorcelain,
      name: 'Emerald Porcelain',
      subtitleId: 'Default resmi selaras logo MotoCheck',
      subtitleEn: 'Official default matched to MotoCheck',
      accentLight: Color(0xFF059669),
      bgLight: Color(0xFFF4F7F6),
      borderLight: Color(0xFFDDE6E3),
      accentDark: Color(0xFF34D399),
      bgDark: Color(0xFF071311),
      surfaceDark: Color(0xFF0E1D1A),
      surfaceElevatedDark: Color(0xFF142824),
      borderDark: Color(0xFF1F3B35),
      heroLightColors: [Color(0xFF0B0F19), Color(0xFF064E3B), Color(0xFF059669)],
      heroDarkColors: [Color(0xFF071311), Color(0xFF064E3B), Color(0xFF0F3D33)],
    ),
    AppPresetPalette(
      preset: AppThemePreset.tacticalPolriNavy,
      name: 'Tactical Polri Navy',
      subtitleId: 'Nuansa taktis kepolisian modern & tegas',
      subtitleEn: 'Modern tactical police navy',
      accentLight: Color(0xFF2563EB),
      bgLight: Color(0xFFF2F5FA),
      borderLight: Color(0xFFDCE4F0),
      accentDark: Color(0xFF60A5FA),
      bgDark: Color(0xFF060D1C),
      surfaceDark: Color(0xFF0D172B),
      surfaceElevatedDark: Color(0xFF14223D),
      borderDark: Color(0xFF1E3257),
      heroLightColors: [Color(0xFF0B1528), Color(0xFF1E3A8A), Color(0xFF2563EB)],
      heroDarkColors: [Color(0xFF060D1C), Color(0xFF172554), Color(0xFF1D4ED8)],
    ),
    AppPresetPalette(
      preset: AppThemePreset.obsidianMinimalLux,
      name: 'Obsidian Minimal Lux',
      subtitleId: 'Monokrom elegan dengan sentuhan emas',
      subtitleEn: 'Minimalist monochrome with warm gold',
      accentLight: Color(0xFFB45309),
      bgLight: Color(0xFFF6F5F2),
      borderLight: Color(0xFFE7E2D8),
      accentDark: Color(0xFFFBBF24),
      bgDark: Color(0xFF0B0B0E),
      surfaceDark: Color(0xFF141419),
      surfaceElevatedDark: Color(0xFF1D1D24),
      borderDark: Color(0xFF2E2A22),
      heroLightColors: [Color(0xFF18181B), Color(0xFF78350F), Color(0xFFB45309)],
      heroDarkColors: [Color(0xFF0B0B0E), Color(0xFF451A03), Color(0xFF92400E)],
    ),
    AppPresetPalette(
      preset: AppThemePreset.royalAmethyst,
      name: 'Royal Amethyst',
      subtitleId: 'Ungu premium dengan kontras tinggi',
      subtitleEn: 'Premium royal purple with crisp contrast',
      accentLight: Color(0xFF6D28D9),
      bgLight: Color(0xFFF5F3FA),
      borderLight: Color(0xFFE4DDF2),
      accentDark: Color(0xFFA78BFA),
      bgDark: Color(0xFF0D0819),
      surfaceDark: Color(0xFF160F29),
      surfaceElevatedDark: Color(0xFF20163B),
      borderDark: Color(0xFF33235C),
      heroLightColors: [Color(0xFF1E1038), Color(0xFF4C1D95), Color(0xFF6D28D9)],
      heroDarkColors: [Color(0xFF0D0819), Color(0xFF3B0764), Color(0xFF5B21B6)],
    ),
    AppPresetPalette(
      preset: AppThemePreset.crimsonRuby,
      name: 'Crimson Ruby',
      subtitleId: 'Tegas dan berenergi untuk operasi lapangan',
      subtitleEn: 'Bold energetic crimson for field ops',
      accentLight: Color(0xFFBE123C),
      bgLight: Color(0xFFFAF3F4),
      borderLight: Color(0xFFF0DCE0),
      accentDark: Color(0xFFFB7185),
      bgDark: Color(0xFF16070C),
      surfaceDark: Color(0xFF220D14),
      surfaceElevatedDark: Color(0xFF2F141D),
      borderDark: Color(0xFF4A1D2C),
      heroLightColors: [Color(0xFF240912), Color(0xFF881337), Color(0xFFBE123C)],
      heroDarkColors: [Color(0xFF16070C), Color(0xFF4C0519), Color(0xFF9F1239)],
    ),
    AppPresetPalette(
      preset: AppThemePreset.oceanArcticCyan,
      name: 'Ocean Arctic Cyan',
      subtitleId: 'Biru laut segar dengan keterbacaan optimal',
      subtitleEn: 'Crisp arctic ocean cyan readability',
      accentLight: Color(0xFF0284C7),
      bgLight: Color(0xFFF0F8FC),
      borderLight: Color(0xFFD5E9F3),
      accentDark: Color(0xFF38BDF8),
      bgDark: Color(0xFF05131C),
      surfaceDark: Color(0xFF0B1E2B),
      surfaceElevatedDark: Color(0xFF122C3E),
      borderDark: Color(0xFF1C4159),
      heroLightColors: [Color(0xFF082032), Color(0xFF075985), Color(0xFF0284C7)],
      heroDarkColors: [Color(0xFF05131C), Color(0xFF0C4A6E), Color(0xFF0369A1)],
    ),
  ];

  static AppPresetPalette paletteOf(AppThemePreset preset) {
    return presets.firstWhere(
      (p) => p.preset == preset,
      orElse: () => presets.first,
    );
  }

  /// Scroll physics mengikuti rasa native iOS (Bouncing) dan Android (Clamping).
  static ScrollPhysics get platformScrollPhysics {
    if (!kIsWeb && Platform.isIOS) {
      return const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      );
    }
    return const ClampingScrollPhysics(
      parent: AlwaysScrollableScrollPhysics(),
    );
  }

  static ThemeData get lightTheme =>
      buildTheme(AppThemePreset.emeraldPorcelain, Brightness.light);

  static ThemeData get darkTheme =>
      buildTheme(AppThemePreset.emeraldPorcelain, Brightness.dark);

  static ThemeData buildTheme(AppThemePreset preset, Brightness brightness) {
    final p = paletteOf(preset);
    if (brightness == Brightness.dark) {
      return _buildDark(p);
    }
    return _buildLight(p);
  }

  static ThemeData _buildLight(AppPresetPalette p) {
    final primaryContainer = p.accentLight.withValues(alpha: 0.14);
    final colorScheme = ColorScheme.light(
      primary: p.accentLight,
      onPrimary: Colors.white,
      primaryContainer: primaryContainer,
      onPrimaryContainer: AppColors.lightTextPrimary,
      secondary: p.accentLight,
      onSecondary: Colors.white,
      surface: AppColors.lightSurface,
      onSurface: AppColors.lightTextPrimary,
      error: AppColors.violation,
      onError: Colors.white,
      outline: p.borderLight,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: p.bgLight,
      appBarTheme: AppBarTheme(
        backgroundColor: p.bgLight,
        foregroundColor: AppColors.lightTextPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        titleTextStyle: const TextStyle(
          color: AppColors.lightTextPrimary,
          fontSize: 19,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.35,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.lightSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0.8,
        shadowColor: const Color(0x140F172A),
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: p.borderLight, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.lightSurface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.borderLight),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.borderLight),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.accentLight, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.violation),
        ),
        labelStyle: const TextStyle(color: AppColors.lightTextSecondary),
        hintStyle: const TextStyle(color: Color(0xFF94A3B8)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.accentLight,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(48, 52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.lightTextPrimary,
          backgroundColor: AppColors.lightSurface,
          minimumSize: const Size(48, 52),
          side: BorderSide(color: p.borderLight, width: 1.2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.accentLight,
          minimumSize: const Size(48, 44),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: p.borderLight,
        thickness: 1,
        space: 1,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.lightSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.lightSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: FadeUpwardsPageTransitionsBuilder(),
        },
      ),
    );
  }

  static ThemeData _buildDark(AppPresetPalette p) {
    final colorScheme = ColorScheme.dark(
      primary: p.accentDark,
      onPrimary: p.bgDark,
      primaryContainer: p.accentLight.withValues(alpha: 0.28),
      onPrimaryContainer: AppColors.darkTextPrimary,
      secondary: p.accentDark,
      onSecondary: p.bgDark,
      surface: p.surfaceDark,
      onSurface: AppColors.darkTextPrimary,
      error: const Color(0xFFFB7185),
      onError: const Color(0xFF4C0519),
      outline: p.borderDark,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: p.bgDark,
      appBarTheme: AppBarTheme(
        backgroundColor: p.bgDark,
        foregroundColor: AppColors.darkTextPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        titleTextStyle: const TextStyle(
          color: AppColors.darkTextPrimary,
          fontSize: 19,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.35,
        ),
      ),
      cardTheme: CardThemeData(
        color: p.surfaceDark,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: p.borderDark, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surfaceElevatedDark,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.borderDark),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.borderDark),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.accentDark, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFFB7185)),
        ),
        labelStyle: const TextStyle(color: AppColors.darkTextSecondary),
        hintStyle: const TextStyle(color: Color(0xFF64748B)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.accentLight,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(48, 52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.darkTextPrimary,
          backgroundColor: p.surfaceElevatedDark,
          minimumSize: const Size(48, 52),
          side: BorderSide(color: p.borderDark, width: 1.2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.accentDark,
          minimumSize: const Size(48, 44),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: p.borderDark,
        thickness: 1,
        space: 1,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surfaceDark,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: p.borderDark),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surfaceDark,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: FadeUpwardsPageTransitionsBuilder(),
        },
      ),
    );
  }
}
