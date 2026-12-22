import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

/// 6 Preset Warna Elegan × 2 Mode (Terang & Gelap) — 1:1 selaras template HTML CekHelm.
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
  final String shortTitle;
  final String shortSub;
  final Color accentLight;
  final Color bgLight;
  final Color surfaceMutedLight;
  final Color borderLight;
  final Color accentDark;
  final Color bgDark;
  final Color surfaceDark;
  final Color surfaceElevatedDark;
  final Color borderDark;
  final List<Color> swatchColors;
  final List<Color> heroLightColors;
  final List<Color> heroDarkColors;
  final List<Color> bentoLightColors;
  final List<Color> bentoDarkColors;
  final List<Color> weatherLightColors;
  final List<Color> weatherDarkColors;
  final List<Color> navFabLightColors;
  final List<Color> navFabDarkColors;
  final Color navFabIconDark;
  final Color primaryBtnDarkText;

  const AppPresetPalette({
    required this.preset,
    required this.name,
    required this.shortTitle,
    required this.shortSub,
    required this.accentLight,
    required this.bgLight,
    required this.surfaceMutedLight,
    required this.borderLight,
    required this.accentDark,
    required this.bgDark,
    required this.surfaceDark,
    required this.surfaceElevatedDark,
    required this.borderDark,
    required this.swatchColors,
    required this.heroLightColors,
    required this.heroDarkColors,
    required this.bentoLightColors,
    required this.bentoDarkColors,
    required this.weatherLightColors,
    required this.weatherDarkColors,
    required this.navFabLightColors,
    required this.navFabDarkColors,
    required this.navFabIconDark,
    required this.primaryBtnDarkText,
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

  LinearGradient bentoGradient(bool isDark) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: isDark ? bentoDarkColors : bentoLightColors,
      );

  LinearGradient weatherGradient(bool isDark) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: isDark ? weatherDarkColors : weatherLightColors,
      );

  LinearGradient navFabGradient(bool isDark) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: isDark ? navFabDarkColors : navFabLightColors,
      );

  LinearGradient get swatchGradient => LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: swatchColors,
      );
}

/// Palet warna & sistem desain elegan dua arah (Mode Cerah & Mode Malam) CekHelm / MotoCheck.
class AppColors {
  AppColors._();

  static const Color navy = Color(0xFF0B1620);
  static const Color primaryBlue = Color(0xFF059669);
  static const Color primaryBlueDark = Color(0xFF34D399);
  static const Color accentIndigo = Color(0xFF10B981);
  static const Color accentViolet = Color(0xFF0F766E);

  // Status Semantik (exact match template HTML)
  static const Color compliant = Color(0xFF047857);
  static const Color compliantDark = Color(0xFF34D399);
  static const Color compliantSoftLight = Color(0xFFDCFCE7);
  static const Color compliantSoftDark = Color(0x2E10B981);

  static const Color violation = Color(0xFFDC2626);
  static const Color violationDark = Color(0xFFFB7185);
  static const Color violationSoftLight = Color(0xFFFEE2E2);
  static const Color violationSoftDark = Color(0x2EF43F5E);

  static const Color warning = Color(0xFFD97706);
  static const Color warningSoftLight = Color(0xFFFEF3C7);
  static const Color warningSoftDark = Color(0x29FBBF24);

  // Permukaan Mode Cerah (Porcelain & Elevated White)
  static const Color lightBackground = Color(0xFFF4F7F6);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceSubtle = Color(0xFFEDF2F0);
  static const Color lightBorder = Color(0x140F172A);
  static const Color lightTextPrimary = Color(0xFF0B1620);
  static const Color lightTextSecondary = Color(0xFF475569);

  // Permukaan Mode Malam (Deep Emerald Slate)
  static const Color darkBackground = Color(0xFF071311);
  static const Color darkSurface = Color(0xFF0E1D1B);
  static const Color darkSurfaceElevated = Color(0xFF142827);
  static const Color darkBorder = Color(0x1FA7F3D0);
  static const Color darkTextPrimary = Color(0xFFF0FDFA);
  static const Color darkTextSecondary = Color(0xFF94B5AD);

  static const LinearGradient heroLightGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF0A201B), Color(0xFF055844), Color(0xFF0F766E)],
  );

  static const LinearGradient heroDarkGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF052E26), Color(0xFF046C4E), Color(0xFF0D9488)],
  );
}

class AppTheme {
  AppTheme._();

  static const List<AppPresetPalette> presets = [
    AppPresetPalette(
      preset: AppThemePreset.emeraldPorcelain,
      name: 'Emerald Porcelain',
      shortTitle: 'Emerald',
      shortSub: 'Porcelain',
      accentLight: Color(0xFF059669),
      bgLight: Color(0xFFF4F7F6),
      surfaceMutedLight: Color(0xFFEDF2F0),
      borderLight: Color(0xFFDDE6E3),
      accentDark: Color(0xFF34D399),
      bgDark: Color(0xFF071311),
      surfaceDark: Color(0xFF0F1F1E),
      surfaceElevatedDark: Color(0xFF142827),
      borderDark: Color(0xFF1E3A36),
      swatchColors: [Color(0xFF064E3B), Color(0xFF059669), Color(0xFF34D399)],
      heroLightColors: [Color(0xFF0A201B), Color(0xFF055844), Color(0xFF0F766E)],
      heroDarkColors: [Color(0xFF052E26), Color(0xFF046C4E), Color(0xFF0D9488)],
      bentoLightColors: [Color(0xFF0F766E), Color(0xFF059669), Color(0xFF10B981)],
      bentoDarkColors: [Color(0xFF065F46), Color(0xFF059669), Color(0xFF14B8A6)],
      weatherLightColors: [Color(0xFF0F2933), Color(0xFF0C4D52), Color(0xFF0D7A6E)],
      weatherDarkColors: [Color(0xFF0C2632), Color(0xFF0B4144), Color(0xFF072926)],
      navFabLightColors: [Color(0xFF0C1824), Color(0xFF0E3A32)],
      navFabDarkColors: [Color(0xFF34D399), Color(0xFF0D9488)],
      navFabIconDark: Color(0xFF052019),
      primaryBtnDarkText: Color(0xFF04211A),
    ),
    AppPresetPalette(
      preset: AppThemePreset.tacticalPolriNavy,
      name: 'Tactical Polri Navy',
      shortTitle: 'Tactical',
      shortSub: 'Polri Navy',
      accentLight: Color(0xFF2563EB),
      bgLight: Color(0xFFF2F5FA),
      surfaceMutedLight: Color(0xFFEAEFF7),
      borderLight: Color(0xFFDCE4F0),
      accentDark: Color(0xFF60A5FA),
      bgDark: Color(0xFF060D1C),
      surfaceDark: Color(0xFF0E1B36),
      surfaceElevatedDark: Color(0xFF122142),
      borderDark: Color(0xFF1E3257),
      swatchColors: [Color(0xFF0C1B36), Color(0xFF2563EB), Color(0xFF60A5FA)],
      heroLightColors: [Color(0xFF081329), Color(0xFF173473), Color(0xFF2563EB)],
      heroDarkColors: [Color(0xFF0A1938), Color(0xFF1E40AF), Color(0xFF0284C7)],
      bentoLightColors: [Color(0xFF1D4ED8), Color(0xFF2563EB), Color(0xFF3B82F6)],
      bentoDarkColors: [Color(0xFF1D4ED8), Color(0xFF2563EB), Color(0xFF0EA5E9)],
      weatherLightColors: [Color(0xFF0B1B3A), Color(0xFF1E3A8A), Color(0xFF0284C7)],
      weatherDarkColors: [Color(0xFF0C1F42), Color(0xFF173473), Color(0xFF0C4A6E)],
      navFabLightColors: [Color(0xFF0C1B36), Color(0xFF1D4ED8)],
      navFabDarkColors: [Color(0xFF60A5FA), Color(0xFF2563EB)],
      navFabIconDark: Color(0xFF04152E),
      primaryBtnDarkText: Color(0xFF041326),
    ),
    AppPresetPalette(
      preset: AppThemePreset.obsidianMinimalLux,
      name: 'Obsidian Minimal Lux',
      shortTitle: 'Obsidian',
      shortSub: 'Minimal Lux',
      accentLight: Color(0xFFB45309),
      bgLight: Color(0xFFF6F5F2),
      surfaceMutedLight: Color(0xFFEEECE7),
      borderLight: Color(0xFFE7E2D8),
      accentDark: Color(0xFFFBBF24),
      bgDark: Color(0xFF0B0B0E),
      surfaceDark: Color(0xFF191920),
      surfaceElevatedDark: Color(0xFF222229),
      borderDark: Color(0xFF332D22),
      swatchColors: [Color(0xFF18181B), Color(0xFF574523), Color(0xFFFBBF24)],
      heroLightColors: [Color(0xFF18181B), Color(0xFF2E2922), Color(0xFF574523)],
      heroDarkColors: [Color(0xFF1B1815), Color(0xFF3B301C), Color(0xFF785A22)],
      bentoLightColors: [Color(0xFF27272A), Color(0xFF44403C), Color(0xFF785A28)],
      bentoDarkColors: [Color(0xFF272219), Color(0xFF574421), Color(0xFFB45309)],
      weatherLightColors: [Color(0xFF1C1917), Color(0xFF292524), Color(0xFF524023)],
      weatherDarkColors: [Color(0xFF1E1B18), Color(0xFF382F22), Color(0xFF1C1917)],
      navFabLightColors: [Color(0xFF18181B), Color(0xFF44403C)],
      navFabDarkColors: [Color(0xFFFBBF24), Color(0xFFD97706)],
      navFabIconDark: Color(0xFF1C1205),
      primaryBtnDarkText: Color(0xFF1C1205),
    ),
    AppPresetPalette(
      preset: AppThemePreset.royalAmethyst,
      name: 'Royal Amethyst',
      shortTitle: 'Royal',
      shortSub: 'Amethyst',
      accentLight: Color(0xFF6D28D9),
      bgLight: Color(0xFFF5F3FA),
      surfaceMutedLight: Color(0xFFEFEAF7),
      borderLight: Color(0xFFE4DDF2),
      accentDark: Color(0xFFA78BFA),
      bgDark: Color(0xFF0D0819),
      surfaceDark: Color(0xFF1A1230),
      surfaceElevatedDark: Color(0xFF231842),
      borderDark: Color(0xFF35245E),
      swatchColors: [Color(0xFF1E1B4B), Color(0xFF6D28D9), Color(0xFFA78BFA)],
      heroLightColors: [Color(0xFF140F33), Color(0xFF4C1D95), Color(0xFF7C3AED)],
      heroDarkColors: [Color(0xFF1B1140), Color(0xFF4C1D95), Color(0xFF7E22CE)],
      bentoLightColors: [Color(0xFF5B21B6), Color(0xFF7C3AED), Color(0xFF9333EA)],
      bentoDarkColors: [Color(0xFF5B21B6), Color(0xFF7C3AED), Color(0xFFA855F7)],
      weatherLightColors: [Color(0xFF1E1B4B), Color(0xFF4C1D95), Color(0xFF6D28D9)],
      weatherDarkColors: [Color(0xFF1E1345), Color(0xFF4C1D95), Color(0xFF2E1065)],
      navFabLightColors: [Color(0xFF1E1B4B), Color(0xFF6D28D9)],
      navFabDarkColors: [Color(0xFFA78BFA), Color(0xFF7C3AED)],
      navFabIconDark: Color(0xFF170C33),
      primaryBtnDarkText: Color(0xFF160926),
    ),
    AppPresetPalette(
      preset: AppThemePreset.crimsonRuby,
      name: 'Crimson Ruby',
      shortTitle: 'Crimson',
      shortSub: 'Ruby Rose',
      accentLight: Color(0xFFBE123C),
      bgLight: Color(0xFFFAF3F4),
      surfaceMutedLight: Color(0xFFF5E9EC),
      borderLight: Color(0xFFF0DCE0),
      accentDark: Color(0xFFFB7185),
      bgDark: Color(0xFF16070C),
      surfaceDark: Color(0xFF290F18),
      surfaceElevatedDark: Color(0xFF361420),
      borderDark: Color(0xFF4D1E2E),
      swatchColors: [Color(0xFF3B0A17), Color(0xFFBE123C), Color(0xFFFB7185)],
      heroLightColors: [Color(0xFF2E0713), Color(0xFF881337), Color(0xFFBE123C)],
      heroDarkColors: [Color(0xFF2E0914), Color(0xFF881337), Color(0xFFBE123C)],
      bentoLightColors: [Color(0xFF9F1239), Color(0xFFBE123C), Color(0xFFE11D48)],
      bentoDarkColors: [Color(0xFF881337), Color(0xFFBE123C), Color(0xFFF43F5E)],
      weatherLightColors: [Color(0xFF3B0A17), Color(0xFF881337), Color(0xFFBE123C)],
      weatherDarkColors: [Color(0xFF330B18), Color(0xFF7D1536), Color(0xFF2B0914)],
      navFabLightColors: [Color(0xFF3B0A17), Color(0xFFBE123C)],
      navFabDarkColors: [Color(0xFFFB7185), Color(0xFFE11D48)],
      navFabIconDark: Color(0xFF2A0610),
      primaryBtnDarkText: Color(0xFF2A0610),
    ),
    AppPresetPalette(
      preset: AppThemePreset.oceanArcticCyan,
      name: 'Ocean Arctic Cyan',
      shortTitle: 'Ocean',
      shortSub: 'Arctic Cyan',
      accentLight: Color(0xFF0284C7),
      bgLight: Color(0xFFF0F8FC),
      surfaceMutedLight: Color(0xFFE6F2F8),
      borderLight: Color(0xFFD5E9F3),
      accentDark: Color(0xFF38BDF8),
      bgDark: Color(0xFF05131C),
      surfaceDark: Color(0xFF0C2232),
      surfaceElevatedDark: Color(0xFF112E42),
      borderDark: Color(0xFF1C4159),
      swatchColors: [Color(0xFF082F49), Color(0xFF0284C7), Color(0xFF38BDF8)],
      heroLightColors: [Color(0xFF062133), Color(0xFF075985), Color(0xFF0284C7)],
      heroDarkColors: [Color(0xFF062133), Color(0xFF075985), Color(0xFF0891B2)],
      bentoLightColors: [Color(0xFF0369A1), Color(0xFF0284C7), Color(0xFF06B6D4)],
      bentoDarkColors: [Color(0xFF0369A1), Color(0xFF0284C7), Color(0xFF22D3EE)],
      weatherLightColors: [Color(0xFF082F49), Color(0xFF0369A1), Color(0xFF0891B2)],
      weatherDarkColors: [Color(0xFF082940), Color(0xFF075985), Color(0xFF072333)],
      navFabLightColors: [Color(0xFF082F49), Color(0xFF0284C7)],
      navFabDarkColors: [Color(0xFF38BDF8), Color(0xFF0284C7)],
      navFabIconDark: Color(0xFF041B29),
      primaryBtnDarkText: Color(0xFF041926),
    ),
  ];

  static AppPresetPalette paletteOf(AppThemePreset preset) {
    return presets.firstWhere(
      (p) => p.preset == preset,
      orElse: () => presets.first,
    );
  }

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
    return brightness == Brightness.dark ? _buildDark(p) : _buildLight(p);
  }

  static ThemeData _buildLight(AppPresetPalette p) {
    final colorScheme = ColorScheme.light(
      primary: p.accentLight,
      onPrimary: Colors.white,
      primaryContainer: p.accentLight.withValues(alpha: 0.13),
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
          fontSize: 21,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.lightSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 1.5,
        shadowColor: const Color(0x140F172A),
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: p.borderLight, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.lightSurface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: p.borderLight),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: p.borderLight),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: p.accentLight, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.violation),
        ),
        labelStyle: const TextStyle(color: AppColors.lightTextSecondary),
        hintStyle: const TextStyle(color: Color(0xFF94A3B8)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.navFabLightColors.first,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(48, 50),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.lightTextPrimary,
          backgroundColor: AppColors.lightSurface,
          minimumSize: const Size(48, 50),
          side: BorderSide(color: p.borderLight, width: 1.2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.accentLight,
          minimumSize: const Size(44, 40),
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
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.lightSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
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
      onPrimary: p.primaryBtnDarkText,
      primaryContainer: p.accentDark.withValues(alpha: 0.18),
      onPrimaryContainer: AppColors.darkTextPrimary,
      secondary: p.accentDark,
      onSecondary: p.primaryBtnDarkText,
      surface: p.surfaceDark,
      onSurface: AppColors.darkTextPrimary,
      error: AppColors.violationDark,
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
          fontSize: 21,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
        ),
      ),
      cardTheme: CardThemeData(
        color: p.surfaceDark,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: p.borderDark, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surfaceElevatedDark,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: p.borderDark),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: p.borderDark),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: p.accentDark, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.violationDark),
        ),
        labelStyle: const TextStyle(color: AppColors.darkTextSecondary),
        hintStyle: const TextStyle(color: Color(0xFF64748B)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.accentDark,
          foregroundColor: p.primaryBtnDarkText,
          elevation: 0,
          minimumSize: const Size(48, 50),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.darkTextPrimary,
          backgroundColor: p.surfaceElevatedDark,
          minimumSize: const Size(48, 50),
          side: BorderSide(color: p.borderDark, width: 1.2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.accentDark,
          minimumSize: const Size(44, 40),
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
          borderRadius: BorderRadius.circular(26),
          side: BorderSide(color: p.borderDark),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surfaceDark,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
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
