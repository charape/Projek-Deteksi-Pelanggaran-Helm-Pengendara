import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/storage_service.dart';

class LocaleProvider extends ChangeNotifier {
  final StorageService _storageService;
  String _localeCode = 'id';

  LocaleProvider({StorageService? storageService})
      : _storageService = storageService ?? StorageService();

  String get localeCode => _localeCode;
  bool get isEnglish => _localeCode == 'en';
  bool get isIndonesian => _localeCode != 'en';

  Future<void> loadLocale() async {
    final saved = await _storageService.getLocaleCode();
    _localeCode = saved == 'en' ? 'en' : 'id';
    notifyListeners();
  }

  Future<void> setLocale(String code) async {
    final normalized = code == 'en' ? 'en' : 'id';
    if (normalized == _localeCode) return;
    _localeCode = normalized;
    notifyListeners();
    await _storageService.saveLocaleCode(_localeCode);
  }
}

/// Kamus dwibahasa ringan (Indonesia / English) yang aman dipakai meski LocaleProvider tidak dipasang di test.
class AppStrings {
  final bool isEn;

  const AppStrings._(this.isEn);

  static AppStrings of(BuildContext context, {bool listen = true}) {
    try {
      final provider = Provider.of<LocaleProvider>(context, listen: listen);
      return AppStrings._(provider.isEnglish);
    } catch (_) {
      return const AppStrings._(false);
    }
  }

  static AppStrings fromCode(String code) => AppStrings._(code == 'en');

  // Navigation Tabs
  String get tabHome => isEn ? 'Home' : 'Beranda';
  String get tabDetect => isEn ? 'Detect' : 'Deteksi';
  String get tabHistory => isEn ? 'History' : 'Riwayat';
  String get tabYoutube => 'YouTube';
  String get tabProfile => isEn ? 'Profile' : 'Profil';

  // Dynamic Greeting
  String greetingForHour(int hour) {
    if (isEn) {
      if (hour < 12) return 'Good Morning';
      if (hour < 17) return 'Good Afternoon';
      if (hour < 20) return 'Good Evening';
      return 'Good Night';
    }
    if (hour < 11) return 'Selamat Pagi';
    if (hour < 15) return 'Selamat Siang';
    if (hour < 18) return 'Selamat Sore';
    return 'Selamat Malam';
  }

  // Home
  String get todaySummary => isEn ? "Today's Summary" : 'Ringkasan Hari Ini';
  String get totalChecked => isEn ? 'Checked' : 'Total Diperiksa';
  String get compliant => isEn ? 'Compliant' : 'Patuh';
  String get violations => isEn ? 'Violations' : 'Pelanggaran';
  String get trendChartTitle =>
      isEn ? 'Compliance & Violation Trend' : 'Tren Kepatuhan & Pelanggaran';
  String get quickActions => isEn ? 'Quick Actions' : 'Aksi Cepat';
  String get takePhoto => isEn ? 'Take Inspection Photo' : 'Ambil Foto Pemeriksaan';
  String get pickGallery => isEn ? 'Choose from Gallery' : 'Pilih dari Galeri';
  String get recentInspections =>
      isEn ? 'Recent Inspections' : 'Pemeriksaan Terbaru';
  String get viewAll => isEn ? 'View all' : 'Lihat semua';
  String get telegramBotStripTitle => 'Bot Telegram @DeteksiPelanggaran_bot';
  String get telegramBotStripSub => isEn
      ? 'Sync reports & inspect photos directly from Telegram'
      : 'Sinkron laporan & cek pelanggaran langsung lewat Telegram';

  // Detect
  String get inspectTitle => isEn ? 'Inspection' : 'Pemeriksaan';
  String get captureBtn => isEn ? 'Take Photo' : 'Ambil Foto';
  String get galleryBtn => isEn ? 'Gallery' : 'Pilih Galeri';
  String get scanningLabel =>
      isEn ? 'Analyzing photo with AI...' : 'Memeriksa foto dengan AI...';

  // History
  String get historyTitle => isEn ? 'Inspection History' : 'Riwayat Pemeriksaan';
  String get searchPlateHint =>
      isEn ? 'Search plate number or location...' : 'Cari plat nomor atau lokasi...';
  String get filterAll => isEn ? 'All' : 'Semua';

  // Profile & Settings
  String get profileTitle => isEn ? 'Profile' : 'Profil';
  String get viewProfile => isEn ? 'View Profile' : 'Lihat Profil';
  String get editProfile => isEn ? 'Edit Profile' : 'Ubah Profil';
  String get changePassword => isEn ? 'Change Password' : 'Ubah Kata Sandi';
  String get setManualPassword =>
      isEn ? 'Set Manual Password' : 'Atur Kata Sandi Manual';
  String get themeSettings => isEn ? 'Theme & Appearance' : 'Tema & Tampilan';
  String get darkMode => isEn ? 'Dark Mode' : 'Mode Gelap';
  String get lightMode => isEn ? 'Light Mode' : 'Mode Terang';
  String get colorPreset => isEn ? 'Color Palette (6 Presets)' : 'Preset Warna (6 Pilihan)';
  String get transitionAnimation =>
      isEn ? 'Theme Transition Animation' : 'Animasi Transisi Tema';
  String get languageLabel => isEn ? 'Language' : 'Pilihan Bahasa';
  String get aboutApp => isEn ? 'Help & About App' : 'Bantuan & Tentang Aplikasi';
  String get logout => isEn ? 'Sign Out' : 'Keluar Akun';

  // YouTube
  String get ytSearchHint => isEn
      ? 'Search song title or paste YouTube URL...'
      : 'Cari judul lagu atau tempel tautan YouTube...';
  String get ytExploreTab => isEn ? 'Explore' : 'Jelajah';
  String get ytDownloadsTab => isEn ? 'Downloads' : 'Unduhan';
  String get ytDownloadBtn => isEn ? 'Download MP3/MP4' : 'Unduh MP3/MP4';
  String get ytNoDownloads => isEn
      ? 'No downloaded files yet'
      : 'Belum ada file unduhan tersimpan';
}
