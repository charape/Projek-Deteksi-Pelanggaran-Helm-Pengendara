import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:helmet_plate_detector/core/theme/app_theme.dart';
import 'package:helmet_plate_detector/models/detection_model.dart';
import 'package:helmet_plate_detector/models/user_model.dart';
import 'package:helmet_plate_detector/providers/auth_provider.dart';
import 'package:helmet_plate_detector/providers/detection_provider.dart';
import 'package:helmet_plate_detector/providers/locale_provider.dart';
import 'package:helmet_plate_detector/providers/theme_provider.dart';
import 'package:helmet_plate_detector/providers/youtube_provider.dart';
import 'package:helmet_plate_detector/screens/main_navigation_screen.dart';
import 'package:helmet_plate_detector/screens/profile_screen.dart';
import 'package:helmet_plate_detector/services/storage_service.dart';
import 'package:helmet_plate_detector/services/youtube_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

class _MemStorage extends StorageService {
  ThemeMode mode = ThemeMode.light;
  String? preset;
  String? transition;
  String locale = 'id';
  String? ytDownloads;

  @override
  Future<void> saveThemeMode(ThemeMode m) async => mode = m;

  @override
  Future<ThemeMode> getThemeMode() async => mode;

  @override
  Future<void> saveThemePreset(String p) async => preset = p;

  @override
  Future<String?> getThemePreset() async => preset;

  @override
  Future<void> saveThemeTransitionStyle(String s) async => transition = s;

  @override
  Future<String?> getThemeTransitionStyle() async => transition;

  @override
  Future<void> saveLocaleCode(String c) async => locale = c;

  @override
  Future<String> getLocaleCode() async => locale;

  @override
  Future<void> saveYoutubeDownloadsJson(String raw) async => ytDownloads = raw;

  @override
  Future<String?> getYoutubeDownloadsJson() async => ytDownloads;
}

class _StubAuthProvider extends AuthProvider {
  final UserModel _user = UserModel.fromJson({
    'id': 'u-99',
    'name': 'Ilham Petugas',
    'email': 'ilham@cekhelm.id',
    'role': 'Administrator',
    'location': 'Malang Kota',
    'auth_provider': 'google,local',
    'has_password': true,
    'telegram_linked': true,
    'telegram_username': 'ilham_tg',
  });

  @override
  String? get accessToken => 'stub-jwt';

  @override
  UserModel? get user => _user;

  @override
  Future<void> refreshProfile() async {}
}

class _StubDetectionProvider extends DetectionProvider {
  @override
  DashboardSummary get summary => DashboardSummary(
        totalInspections: 12,
        compliantCount: 9,
        violationCount: 3,
        todayTotal: 4,
        todayCompliant: 3,
        todayViolation: 1,
        recentItems: [
          DetectionRecord.fromJson({
            'id': 'r-1',
            'helmet_status': 'with_helmet',
            'plate_number': 'N 1234 AB',
            'location': 'Alun-Alun Malang',
            'created_at': DateTime.now().toIso8601String(),
          }),
        ],
      );

  @override
  Future<void> loadSummary(String token) async {}

  @override
  Future<void> loadHistory(String token, {String? status, String? search}) async {}
}

void main() {
  group('Tema 6 Preset x 2 Mode, Transisi 60fps & Bahasa ID/EN', () {
    test('semua 6 preset membangun ThemeData Light & Dark sesuai hex spesifikasi', () {
      expect(AppTheme.presets.length, 6);
      final expectedLightBg = {
        AppThemePreset.emeraldPorcelain: const Color(0xFFF4F7F6),
        AppThemePreset.tacticalPolriNavy: const Color(0xFFF2F5FA),
        AppThemePreset.obsidianMinimalLux: const Color(0xFFF6F5F2),
        AppThemePreset.royalAmethyst: const Color(0xFFF5F3FA),
        AppThemePreset.crimsonRuby: const Color(0xFFFAF3F4),
        AppThemePreset.oceanArcticCyan: const Color(0xFFF0F8FC),
      };
      final expectedDarkBg = {
        AppThemePreset.emeraldPorcelain: const Color(0xFF071311),
        AppThemePreset.tacticalPolriNavy: const Color(0xFF060D1C),
        AppThemePreset.obsidianMinimalLux: const Color(0xFF0B0B0E),
        AppThemePreset.royalAmethyst: const Color(0xFF0D0819),
        AppThemePreset.crimsonRuby: const Color(0xFF16070C),
        AppThemePreset.oceanArcticCyan: const Color(0xFF05131C),
      };

      for (final preset in AppThemePreset.values) {
        final light = AppTheme.buildTheme(preset, Brightness.light);
        final dark = AppTheme.buildTheme(preset, Brightness.dark);
        expect(light.scaffoldBackgroundColor, expectedLightBg[preset]);
        expect(dark.scaffoldBackgroundColor, expectedDarkBg[preset]);
      }
    });

    test('ThemeProvider menyimpan preset, style animasi, dan memanggil arah transisi benar', () async {
      final storage = _MemStorage();
      final provider = ThemeProvider(storageService: storage);
      final captured = <(bool, ThemeTransitionStyle)>[];

      provider.attachTransitionRunner(({
        required bool toDark,
        required ThemeTransitionStyle style,
        required VoidCallback applyTheme,
      }) async {
        captured.add((toDark, style));
        applyTheme();
      });

      await provider.setTransitionStyle(ThemeTransitionStyle.silkAurora);
      await provider.toggleDarkMode(true);
      await provider.toggleDarkMode(false);
      await provider.setPreset(AppThemePreset.tacticalPolriNavy);

      expect(captured[0], (true, ThemeTransitionStyle.silkAurora));
      expect(captured[1], (false, ThemeTransitionStyle.silkAurora));
      expect(provider.preset, AppThemePreset.tacticalPolriNavy);
      expect(storage.preset, 'tacticalPolriNavy');
      expect(storage.transition, 'silkAurora');
    });

    test('LocaleProvider & AppStrings mendukung peralihan ID/EN dan evaluasi kekuatan sandi', () async {
      final storage = _MemStorage();
      final locale = LocaleProvider(storageService: storage);
      expect(locale.localeCode, 'id');
      expect(AppStrings.fromCode('id').greetingForHour(8), 'Selamat Pagi');
      expect(AppStrings.fromCode('en').greetingForHour(8), 'Good Morning');

      await locale.setLocale('en');
      expect(locale.isEnglish, isTrue);
      expect(storage.locale, 'en');

      expect(evaluatePasswordStrength(''), 0);
      expect(evaluatePasswordStrength('abc'), 1);
      expect(evaluatePasswordStrength('abcdefgh'), 1);
      expect(evaluatePasswordStrength('Abcdefgh1234!'), 4);
    });
  });

  group('YoutubeService — Live API Contract & Defensive Parsing', () {
    test('auto-detect query vs url dan mengirim header x-api-key: ilhams', () async {
      final capturedHeaders = <Map<String, String>>[];
      final capturedBodies = <Map<String, dynamic>>[];

      final mockClient = MockClient((req) async {
        expect(req.url.toString(), YoutubeService.endpointUrl);
        capturedHeaders.add(req.headers);
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        capturedBodies.add(body);

        if (body.containsKey('query')) {
          return http.Response(
            jsonEncode({
              'status': 'success',
              'data': {
                'query': body['query'],
                'results': [
                  {
                    'videoId': 'abc123',
                    'title': 'Lofi Chill Beats',
                    'channel': 'Lofi Girl',
                    'duration': '3:45',
                    'views': '1.2M views',
                    'thumbnail': 'https://i.ytimg.com/vi/abc123/hqdefault.jpg',
                    'url': 'https://www.youtube.com/watch?v=abc123',
                  },
                ],
              },
            }),
            200,
          );
        }

        return http.Response(
          jsonEncode({
            'status': 'success',
            'data': {
              'title': 'Lofi Chill Beats',
              'channel': 'Lofi Girl',
              'mp3': 'https://cdn.example.com/audio_128.mp3',
              'mp4': [
                {
                  'quality': '720p',
                  'url': 'https://cdn.example.com/video_720.mp4',
                  'size': '14 MB',
                },
              ],
            },
          }),
          200,
        );
      });

      final service = YoutubeService(client: mockClient);

      final searchRes = await service.searchOrExtract('lofi hip hop');
      expect(searchRes.isDirectUrl, isFalse);
      expect(searchRes.results.length, 1);
      expect(searchRes.results.first.title, 'Lofi Chill Beats');
      expect(capturedHeaders.first['x-api-key'], 'ilhams');
      expect(capturedBodies.first, {'query': 'lofi hip hop'});

      final urlRes = await service.searchOrExtract('https://youtu.be/abc123');
      expect(urlRes.isDirectUrl, isTrue);
      expect(capturedBodies.last, {'url': 'https://youtu.be/abc123'});
      expect(urlRes.extraction, isNotNull);
      expect(urlRes.extraction!.audioFormats.length, 1);
      expect(urlRes.extraction!.videoFormats.length, 1);
    });

    test('menangani HTTP 502 secara defensif tanpa crash', () async {
      final mockClient = MockClient(
        (_) async => http.Response('error code: 502', 502),
      );
      final service = YoutubeService(
        client: mockClient,
        retryBaseDelay: Duration.zero,
      );

      expect(
        () => service.searchOrExtract('https://www.youtube.com/watch?v=jNQXAC9IVRw'),
        throwsA(
          isA<YoutubeApiException>()
              .having((e) => e.statusCode, 'statusCode', 502)
              .having((e) => e.message, 'message', contains('Coba Lagi')),
        ),
      );
    });

    test('retry otomatis berhasil saat percobaan pertama HTTP 502 lalu HTTP 200',
        () async {
      var calls = 0;
      final retryEvents = <String>[];
      final mockClient = MockClient((_) async {
        calls++;
        if (calls == 1) {
          return http.Response(
            'The origin web server returned an invalid or incomplete response to Cloudflare.',
            520,
          );
        }
        return http.Response(
          jsonEncode({
            'status': 'success',
            'data': {
              'title': 'Fallback Sukses',
              'channel': 'MotoCheck',
              'mp3': 'https://cdn.example.com/ok.mp3',
            },
          }),
          200,
        );
      });

      final service = YoutubeService(
        client: mockClient,
        maxAttempts: 3,
        retryBaseDelay: Duration.zero,
      );

      final res = await service.searchOrExtract(
        'https://www.youtube.com/watch?v=fallback123',
        onRetry: (attempt, total) => retryEvents.add('$attempt/$total'),
      );

      expect(calls, 2);
      expect(retryEvents, ['2/3']);
      expect(res.extraction, isNotNull);
      expect(res.extraction!.audioUrl, 'https://cdn.example.com/ok.mp3');
    });

    test('pesan error Cloudflare 520 diterjemahkan ke Bahasa Indonesia yang ramah',
        () async {
      final mockClient = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'status': 'error',
            'message':
                'The origin web server returned an invalid or incomplete response to Cloudflare. This typically indicates the origin is overloaded or misconfigured.',
          }),
          520,
        ),
      );
      final service = YoutubeService(
        client: mockClient,
        maxAttempts: 2,
        retryBaseDelay: Duration.zero,
      );

      try {
        await service.searchOrExtract('https://www.youtube.com/watch?v=cf520');
        fail('Seharusnya melempar YoutubeApiException');
      } on YoutubeApiException catch (e) {
        expect(e.statusCode, 520);
        expect(e.message.toLowerCase(), contains('cloudflare'));
        expect(e.message, contains('Coba Lagi'));
        expect(e.message, isNot(contains('origin web server returned')));
      }
    });
  });

  group('Widget Tests — 5-Tab Curved Sliding Notch, Beranda, YouTube & Profil', () {
    testWidgets('MainNavigationScreen 5 tab bebas overflow pada layar sempit 360x640',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final themeProvider = ThemeProvider(storageService: _MemStorage());
      final localeProvider = LocaleProvider(storageService: _MemStorage());
      final ytProvider = YoutubeProvider(storageService: _MemStorage());

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<ThemeProvider>.value(value: themeProvider),
            ChangeNotifierProvider<LocaleProvider>.value(value: localeProvider),
            ChangeNotifierProvider<YoutubeProvider>.value(value: ytProvider),
            ChangeNotifierProvider<AuthProvider>(
              create: (_) => _StubAuthProvider(),
            ),
            ChangeNotifierProvider<DetectionProvider>(
              create: (_) => _StubDetectionProvider(),
            ),
          ],
          child: MaterialApp(
            theme: themeProvider.lightThemeData,
            home: const MainNavigationScreen(enableUpdateCheck: false),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Beranda tampil dengan cuaca Malang & strip Telegram (scroll pada layar pendek 640px)
      expect(find.textContaining('Malang'), findsWidgets);
      await tester.scrollUntilVisible(
        find.textContaining('@DeteksiPelanggaran_bot'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('@DeteksiPelanggaran_bot'), findsOneWidget);

      // Pindah ke tab YouTube (tab ke-4)
      await tester.tap(find.text('YouTube').last);
      await tester.pumpAndSettle();
      expect(find.text('Musik YouTube'), findsOneWidget);

      // Pindah ke tab Profil (tab ke-5) dan cek 6 preset tema + 3 gaya animasi + bahasa
      await tester.tap(find.text('Profil').last);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Emerald'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Emerald'), findsOneWidget);
      expect(find.text('Tactical'), findsOneWidget);
      expect(find.text('Ocean'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Silk Aurora'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Diagonal Slash'), findsOneWidget);
      expect(find.text('Silk Aurora'), findsOneWidget);
    });

    testWidgets('ProfileScreen dialog Tentang Aplikasi memuat logo MotoCheck',
        (WidgetTester tester) async {
      final themeProvider = ThemeProvider(storageService: _MemStorage());
      final localeProvider = LocaleProvider(storageService: _MemStorage());

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<ThemeProvider>.value(value: themeProvider),
            ChangeNotifierProvider<LocaleProvider>.value(value: localeProvider),
            ChangeNotifierProvider<AuthProvider>(
              create: (_) => _StubAuthProvider(),
            ),
          ],
          child: MaterialApp(
            theme: themeProvider.lightThemeData,
            home: const ProfileScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Bantuan & Tentang Aplikasi'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Bantuan & Tentang Aplikasi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bantuan & Tentang Aplikasi'));
      await tester.pumpAndSettle();

      expect(find.text('MotoCheck • CekHelm'), findsOneWidget);
      expect(find.byType(Image), findsWidgets);
    });
  });
}
