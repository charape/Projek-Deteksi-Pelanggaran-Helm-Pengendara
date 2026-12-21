import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:helmet_plate_detector/core/constants/api_config.dart';
import 'package:helmet_plate_detector/core/theme/app_theme.dart';
import 'package:helmet_plate_detector/core/utils/plate_region_helper.dart';
import 'package:helmet_plate_detector/models/detection_model.dart';
import 'package:helmet_plate_detector/models/user_model.dart';
import 'package:helmet_plate_detector/providers/auth_provider.dart';
import 'package:helmet_plate_detector/providers/detection_provider.dart';
import 'package:helmet_plate_detector/providers/theme_provider.dart';
import 'package:helmet_plate_detector/screens/history_screen.dart';
import 'package:helmet_plate_detector/screens/login_screen.dart';
import 'package:helmet_plate_detector/screens/main_navigation_screen.dart';
import 'package:helmet_plate_detector/screens/profile_screen.dart';
import 'package:helmet_plate_detector/screens/splash_screen.dart';
import 'package:helmet_plate_detector/services/auth_service.dart';
import 'package:helmet_plate_detector/services/detection_service.dart';
import 'package:helmet_plate_detector/services/profile_service.dart';
import 'package:helmet_plate_detector/services/storage_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

class _InMemoryStorageService extends StorageService {
  String? access;
  String? refresh;
  UserModel? cached;
  bool cleared = false;

  _InMemoryStorageService({this.access, this.refresh});

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    access = accessToken;
    refresh = refreshToken;
  }

  @override
  Future<String?> getAccessToken() async => access;

  @override
  Future<String?> getRefreshToken() async => refresh;

  @override
  Future<void> clearSession() async {
    cleared = true;
    access = null;
    refresh = null;
    cached = null;
  }

  @override
  Future<void> saveCachedUser(UserModel user) async {
    cached = user;
  }

  @override
  Future<UserModel?> getCachedUser() async => cached;
}

class _FakeResetAuthProvider extends AuthProvider {
  String? requestedEmail;
  String? submittedCode;
  String? submittedNewPassword;

  @override
  Future<String> requestPasswordReset(String email) async {
    requestedEmail = email;
    return 'Kode reset telah dikirim.';
  }

  @override
  Future<String> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    submittedCode = code;
    submittedNewPassword = newPassword;
    return 'Kata sandi berhasil diperbarui.';
  }
}

class _FakeHistoryAuthProvider extends AuthProvider {
  final UserModel? _fakeUser;

  _FakeHistoryAuthProvider({UserModel? user}) : _fakeUser = user;

  @override
  String? get accessToken => 'fake-jwt-token';

  @override
  UserModel? get user => _fakeUser;

  @override
  Future<void> refreshProfile() async {}
}

class _SpyDetectionProvider extends DetectionProvider {
  final List<String?> filterHistoryCalls = [];
  final List<String> deletedRecordIds = [];
  List<DetectionRecord> _items;

  _SpyDetectionProvider(this._items);

  @override
  List<DetectionRecord> get history => _items;

  @override
  Future<void> loadHistory(
    String token, {
    String? status,
    String? search,
  }) async {
    filterHistoryCalls.add(status);
  }

  @override
  Future<bool> deleteRecord({
    required String token,
    required String recordId,
  }) async {
    deletedRecordIds.add(recordId);
    _items = _items.where((e) => e.id != recordId).toList();
    notifyListeners();
    return true;
  }
}

Map<String, dynamic> _sampleUserJson() => {
      'id': 'u-1',
      'name': 'Petugas Uji',
      'nip': '19900101',
      'phone': '08123456789',
      'email': 'petugas@cekhelm.id',
      'role': 'Petugas Lapangan',
      'location': 'Pos Simpang Lima',
      'avatar_url': '',
      'auth_provider': 'email',
    };

Map<String, dynamic> _sampleDetectionJson({
  String id = 'det-1',
  String plate = 'B 1234 XYZ',
  String status = 'pelanggaran',
}) =>
    {
      'id': id,
      'rider_count': 1,
      'helmet_count': status == 'patuh' ? 1 : 0,
      'no_helmet_count': status == 'pelanggaran' ? 1 : 0,
      'violations_count': status == 'pelanggaran' ? 1 : 0,
      'status': status,
      'plate_number': plate,
      'plate_region': 'DKI Jakarta, Bekasi, Depok, Tangerang',
      'plate_confidence': 0.91,
      'location': 'Pos Utara',
      'notes': '',
      'image_url': '/api/v1/history/$id/image',
      'detections': const [],
      'riders': const [],
      'created_at': '2026-12-16T10:00:00Z',
    };

void main() {
  group('AuthService & 401 Refresh', () {
    test('login sukses mengembalikan token dan profil user', () async {
      final client = MockClient((req) async {
        expect(req.url.path, '/api/v1/auth/login');
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        expect(body['email'], 'petugas@cekhelm.id');
        return http.Response(
          jsonEncode({
            'access_token': 'acc-1',
            'refresh_token': 'ref-1',
            'user': _sampleUserJson(),
          }),
          200,
        );
      });

      final service = AuthService(client: client);
      final res = await service.login(
        email: ' petugas@cekhelm.id ',
        password: 'password123',
      );
      expect(res.accessToken, 'acc-1');
      expect(res.refreshToken, 'ref-1');
      expect(res.user.email, 'petugas@cekhelm.id');
    });

    test('login 401 melempar ApiException dengan pesan dari server', () async {
      final client = MockClient((_) async {
        return http.Response(
          jsonEncode({'detail': 'Email atau kata sandi salah.'}),
          401,
        );
      });
      final service = AuthService(client: client);
      expect(
        () => service.login(email: 'a@b.com', password: 'wrong'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 401)
              .having((e) => e.message, 'message', 'Email atau kata sandi salah.'),
        ),
      );
    });

    test('AuthProvider.checkSavedSession menyegarkan token saat profil 401', () async {
      final client = MockClient((req) async {
        if (req.url.path == '/api/v1/profile') {
          return http.Response(jsonEncode({'detail': 'Token kadaluarsa'}), 401);
        }
        if (req.url.path == '/api/v1/auth/refresh') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          expect(body['refresh_token'], 'ref-lama');
          return http.Response(
            jsonEncode({
              'access_token': 'acc-baru',
              'refresh_token': 'ref-baru',
              'user': _sampleUserJson(),
            }),
            200,
          );
        }
        return http.Response('Not found', 404);
      });

      final storage = _InMemoryStorageService(
        access: 'acc-lama',
        refresh: 'ref-lama',
      );
      final provider = AuthProvider(
        storageService: storage,
        authService: AuthService(client: client),
        profileService: ProfileService(client: client),
      );

      final ok = await provider.checkSavedSession();
      expect(ok, isTrue);
      expect(provider.accessToken, 'acc-baru');
      expect(storage.access, 'acc-baru');
      expect(storage.refresh, 'ref-baru');
    });

    test('gangguan ClientException diterjemahkan ke pesan Bahasa Indonesia', () async {
      final client = MockClient((_) async {
        throw http.ClientException('connection reset');
      });
      final service = AuthService(client: client);
      expect(
        () => service.login(email: 'a@b.com', password: 'password123'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            contains('Tidak dapat terhubung ke server'),
          ),
        ),
      );
    });
  });

  group('DetectionService & DetectionProvider', () {
    test('detectImage mengirim multipart POST dengan header Authorization Bearer', () async {
      late http.BaseRequest captured;
      final client = MockClient.streaming((req, bodyStream) async {
        captured = req;
        await bodyStream.drain<void>();
        final bytes = utf8.encode(jsonEncode(_sampleDetectionJson()));
        return http.StreamedResponse(Stream.value(bytes), 200);
      });

      final detectionService = DetectionService(client: client);
      final record = await detectionService.detectImage(
        'tok-xyz',
        Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]),
        filename: 'uji.jpg',
        location: 'Simpang 5',
      );
      expect(captured.method, 'POST');
      expect(captured.url.path, '/api/v1/detect');
      expect(captured.headers['Authorization'], 'Bearer tok-xyz');
      expect(record.id, 'det-1');
      expect(record.plateNumber, 'B 1234 XYZ');
    });

    test('DetectionProvider memperbarui filter, plat, dan menghapus riwayat', () async {
      final client = MockClient((req) async {
        if (req.url.path == '/api/v1/stats/summary') {
          return http.Response(
            jsonEncode({
              'total_inspections': 2,
              'compliant_count': 1,
              'violation_count': 1,
              'today_total': 2,
              'today_compliant': 1,
              'today_violation': 1,
              'recent_items': [_sampleDetectionJson()],
            }),
            200,
          );
        }
        if (req.url.path == '/api/v1/history') {
          return http.Response(
            jsonEncode({'items': [_sampleDetectionJson()]}),
            200,
          );
        }
        if (req.url.path == '/api/v1/history/det-1' && req.method == 'PATCH') {
          return http.Response(
            jsonEncode(_sampleDetectionJson(plate: 'D 9999 ABC')),
            200,
          );
        }
        if (req.url.path == '/api/v1/history/det-1' && req.method == 'DELETE') {
          return http.Response(jsonEncode({'ok': true}), 200);
        }
        return http.Response('Not found', 404);
      });

      final provider = DetectionProvider(
        detectionService: DetectionService(client: client),
      );

      await provider.loadSummary('tok');
      expect(provider.summary.todayViolation, 1);

      await provider.loadHistory('tok', status: 'pelanggaran');
      expect(provider.history, hasLength(1));

      final updated = await provider.updatePlateNumber(
        token: 'tok',
        recordId: 'det-1',
        newPlateNumber: 'D 9999 ABC',
      );
      expect(updated?.plateNumber, 'D 9999 ABC');
      expect(provider.history.first.plateNumber, 'D 9999 ABC');

      final deleted = await provider.deleteRecord(token: 'tok', recordId: 'det-1');
      expect(deleted, isTrue);
      expect(provider.history, isEmpty);
    });
  });

  group('PlateRegionHelper & ApiConfig Release Guard', () {
    test('paritas kode wilayah TNKB dengan backend termasuk prefiks 2-huruf tak dikenal', () {
      expect(PlateRegionHelper.getRegion('B 1234 XYZ'), 'DKI Jakarta, Depok, Bekasi, Tangerang');
      expect(PlateRegionHelper.getRegion('DK 4421 AA'), 'Bali');
      expect(PlateRegionHelper.getRegion('KB 8899 CD'), 'Kalimantan Barat');
      expect(PlateRegionHelper.getRegion('BZ 1234 AA'), 'Wilayah Tidak Diketahui');
      expect(PlateRegionHelper.getRegion('-'), 'Wilayah Tidak Diketahui');
      expect(PlateRegionHelper.getRegion('1234'), 'Wilayah Tidak Diketahui');
    });

    test('ApiConfig mendeteksi API_BASE_URL kosong pada mode release', () {
      expect(
        ApiConfig.isBaseUrlMissingForRelease(releaseMode: true, overrideBaseUrl: ''),
        isTrue,
      );
      expect(
        ApiConfig.isBaseUrlMissingForRelease(
          releaseMode: true,
          overrideBaseUrl: 'ISI_URL_BACKEND_PUBLIK',
        ),
        isTrue,
      );
      expect(
        ApiConfig.isBaseUrlMissingForRelease(
          releaseMode: true,
          overrideBaseUrl: 'https://api.cekhelm.id',
        ),
        isFalse,
      );
      expect(
        ApiConfig.isBaseUrlMissingForRelease(releaseMode: false, overrideBaseUrl: ''),
        isFalse,
      );
      expect(
        ApiConfig.isBaseUrlMissingForRelease(releaseMode: true),
        isFalse,
      );
      expect(ApiConfig.baseUrl, 'https://penilangan.ilhams.my.id');
      expect(const ReleaseConfigMissingScreen(), isNotNull);
    });
  });

  group('Widget Tests: History & Lupa Kata Sandi 2 Langkah', () {
    testWidgets('HistoryScreen filter chip & dialog hapus riwayat memanggil provider',
        (WidgetTester tester) async {
      final spy = _SpyDetectionProvider([
        DetectionRecord.fromJson(_sampleDetectionJson()),
      ]);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>(
              create: (_) => _FakeHistoryAuthProvider(),
            ),
            ChangeNotifierProvider<DetectionProvider>.value(value: spy),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const HistoryScreen(),
          ),
        ),
      );

      await tester.tap(find.text('Pelanggaran'));
      await tester.pump();
      expect(spy.filterHistoryCalls, contains('pelanggaran'));

      await tester.tap(find.text('B 1234 XYZ'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Hapus').last);
      await tester.pumpAndSettle();
      expect(find.text('Hapus Riwayat?'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Hapus'));
      await tester.pumpAndSettle();
      expect(spy.deletedRecordIds, ['det-1']);
    });

    testWidgets('LoginScreen menjalankan alur lupa kata sandi 2 langkah',
        (WidgetTester tester) async {
      final fakeAuth = _FakeResetAuthProvider();
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: fakeAuth,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const LoginScreen(),
          ),
        ),
      );

      await tester.tap(find.text('Lupa kata sandi?'));
      await tester.pumpAndSettle();
      expect(find.text('Reset Kata Sandi'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email').last,
        'petugas@cekhelm.id',
      );
      await tester.tap(find.text('Kirim Kode Reset'));
      await tester.pumpAndSettle();

      expect(fakeAuth.requestedEmail, 'petugas@cekhelm.id');
      expect(find.text('Masukkan Kode & Sandi Baru'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Kode Reset'),
        'A7K9M2',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Kata Sandi Baru'),
        'sandibaru123',
      );
      await tester.tap(find.text('Simpan Sandi Baru'));
      await tester.pumpAndSettle();

      expect(fakeAuth.submittedCode, 'A7K9M2');
      expect(fakeAuth.submittedNewPassword, 'sandibaru123');
    });
  });

  group('Upgrade Total: Model, Profil Verifikasi Telegram ✅ & Navigasi Animasi', () {
    test('UserModel dan DetectionRecord memparsing field Telegram & spion/boncengan', () {
      final user = UserModel.fromJson({
        ..._sampleUserJson(),
        'auth_provider': 'google',
        'telegram_linked': true,
        'telegram_username': 'petugas_uji',
        'telegram_chat_id': '777888',
        'telegram_linked_at': '2026-12-16T12:00:00Z',
      });
      expect(user.telegramLinked, isTrue);
      expect(user.telegramUsername, 'petugas_uji');
      expect(user.telegramChatId, '777888');
      expect(user.authProvider, 'google');

      final record = DetectionRecord.fromJson({
        ..._sampleDetectionJson(status: 'patuh'),
        'rider_count': 2,
        'vehicle_count': 1,
        'is_pillion': true,
        'pillion_count': 1,
        'helmet_count': 2,
        'no_helmet_count': 0,
        'plate_count': 1,
        'mirror_count': 2,
        'mirror_status': 'lengkap',
        'detections': const [
          {
            'label': 'spion',
            'confidence': 0.85,
            'bbox': {'x1': 10, 'y1': 20, 'x2': 40, 'y2': 50},
          },
        ],
      });
      expect(record.riderCount, 2);
      expect(record.vehicleCount, 1);
      expect(record.isPillion, isTrue);
      expect(record.pillionCount, 1);
      expect(record.mirrorCount, 2);
      expect(record.mirrorStatus, 'lengkap');
      expect(record.boxes.first.displayLabel, 'Spion');
    });

    testWidgets('ProfileScreen menampilkan badge Telegram Terverifikasi ✅ saat sudah terhubung',
        (WidgetTester tester) async {
      final verifiedUser = UserModel.fromJson({
        ..._sampleUserJson(),
        'auth_provider': 'google',
        'telegram_linked': true,
        'telegram_username': 'ilhams_officer',
        'telegram_chat_id': '999111',
      });

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>(
              create: (_) => _FakeHistoryAuthProvider(user: verifiedUser),
            ),
            ChangeNotifierProvider<ThemeProvider>(
              create: (_) => ThemeProvider(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            home: const ProfileScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Telegram Terverifikasi ✅'), findsWidgets);
      expect(find.textContaining('@ilhams_officer'), findsWidgets);
      expect(find.textContaining('Google Terhubung ✅'), findsOneWidget);
    });

    testWidgets('MainNavigationScreen berpindah antar 4 tab dengan animasi di mode gelap',
        (WidgetTester tester) async {
      final verifiedUser = UserModel.fromJson({
        ..._sampleUserJson(),
        'telegram_linked': true,
      });
      final spy = _SpyDetectionProvider([
        DetectionRecord.fromJson(_sampleDetectionJson()),
      ]);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>(
              create: (_) => _FakeHistoryAuthProvider(user: verifiedUser),
            ),
            ChangeNotifierProvider<DetectionProvider>.value(value: spy),
            ChangeNotifierProvider<ThemeProvider>(
              create: (_) => ThemeProvider(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: ThemeMode.dark,
            home: const MainNavigationScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Beranda'), findsWidgets);
      await tester.tap(find.text('Deteksi').last);
      await tester.pumpAndSettle();
      expect(find.text('Pemeriksaan'), findsOneWidget);

      await tester.tap(find.text('Riwayat').last);
      await tester.pumpAndSettle();
      expect(find.text('Riwayat Pemeriksaan'), findsOneWidget);

      await tester.tap(find.text('Profil').last);
      await tester.pumpAndSettle();
      expect(find.text('Petugas Uji'), findsOneWidget);
      expect(find.textContaining('Telegram Terverifikasi ✅'), findsWidgets);
    });

    testWidgets('LoginScreen menerima username admin tanpa error validasi email',
        (WidgetTester tester) async {
      String? capturedEmail;
      String? capturedPassword;
      final client = MockClient((req) async {
        if (req.url.path == '/api/v1/auth/login') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          capturedEmail = body['email'] as String?;
          capturedPassword = body['password'] as String?;
          return http.Response(
            jsonEncode({
              'access_token': 'acc-admin',
              'refresh_token': 'ref-admin',
              'user': {
                ..._sampleUserJson(),
                'name': 'Administrator',
                'email': 'admin@cekhelm.id',
                'role': 'Administrator',
              },
            }),
            200,
          );
        }
        return http.Response('Not found', 404);
      });

      final auth = AuthProvider(
        storageService: _InMemoryStorageService(),
        authService: AuthService(client: client),
        profileService: ProfileService(client: client),
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>.value(value: auth),
            ChangeNotifierProvider<DetectionProvider>(
              create: (_) => _SpyDetectionProvider(const []),
            ),
            ChangeNotifierProvider<ThemeProvider>(
              create: (_) => ThemeProvider(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const LoginScreen(),
          ),
        ),
      );

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email atau Username'),
        'admin',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Kata Sandi'),
        'admin123',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
      await tester.pumpAndSettle();

      expect(capturedEmail, 'admin');
      expect(capturedPassword, 'admin123');
      expect(auth.user?.role, 'Administrator');
    });

    test('UserModel mengenali multi-provider google,local dan has_password', () {
      final hybrid = UserModel.fromJson({
        ..._sampleUserJson(),
        'auth_provider': 'google,local',
        'has_password': true,
      });
      expect(hybrid.isGoogleLinked, isTrue);
      expect(hybrid.hasPassword, isTrue);

      final googleOnly = UserModel.fromJson({
        ..._sampleUserJson(),
        'auth_provider': 'google',
        'has_password': false,
      });
      expect(googleOnly.isGoogleLinked, isTrue);
      expect(googleOnly.hasPassword, isFalse);
    });

    testWidgets('ProfileScreen menampilkan menu Atur Kata Sandi Manual untuk akun Google tanpa sandi',
        (WidgetTester tester) async {
      final googleUser = UserModel.fromJson({
        ..._sampleUserJson(),
        'auth_provider': 'google',
        'has_password': false,
      });
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>(
              create: (_) => _FakeHistoryAuthProvider(user: googleUser),
            ),
            ChangeNotifierProvider<ThemeProvider>(
              create: (_) => ThemeProvider(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const ProfileScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Atur Kata Sandi Manual'), findsOneWidget);
      expect(find.text('Google Terhubung ✅'), findsOneWidget);
    });

    testWidgets('LoginScreen menawarkan tombol Atur Sandi bila akun Google belum punya kata sandi',
        (WidgetTester tester) async {
      final client = MockClient((req) async {
        if (req.url.path == '/api/v1/auth/login') {
          return http.Response(
            jsonEncode({
              'detail':
                  'Akun ini terhubung dengan Google/Apple dan belum memiliki kata sandi manual.',
            }),
            400,
          );
        }
        return http.Response('Not found', 404);
      });

      final auth = AuthProvider(
        storageService: _InMemoryStorageService(),
        authService: AuthService(client: client),
        profileService: ProfileService(client: client),
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>.value(value: auth),
            ChangeNotifierProvider<ThemeProvider>(
              create: (_) => ThemeProvider(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const LoginScreen(),
          ),
        ),
      );

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email atau Username'),
        'gaeshelo160@gmail.com',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Kata Sandi'),
        'begaganlimo',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
      await tester.pumpAndSettle();

      expect(find.text('Atur Sandi'), findsOneWidget);
    });
  });
}
