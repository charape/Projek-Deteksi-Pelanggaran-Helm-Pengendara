import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:helmet_plate_detector/core/theme/app_theme.dart';
import 'package:helmet_plate_detector/core/utils/plate_region_helper.dart';
import 'package:helmet_plate_detector/models/detection_model.dart';
import 'package:helmet_plate_detector/providers/auth_provider.dart';
import 'package:helmet_plate_detector/providers/detection_provider.dart';
import 'package:helmet_plate_detector/screens/detect_screen.dart';
import 'package:helmet_plate_detector/screens/login_screen.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

class _FakeAuthProvider extends AuthProvider {
  @override
  String? get accessToken => 'fake-test-token';
}

class _FakeDetectionProvider extends DetectionProvider {
  int detectCallCount = 0;

  @override
  Future<bool> runDetection({
    required String token,
    required Uint8List imageBytes,
    String filename = 'capture.jpg',
    String location = '',
  }) async {
    detectCallCount++;
    return true;
  }
}

class _FakeImagePicker extends ImagePicker {
  final List<ImageSource> calledSources = [];
  PlatformException? exceptionToThrow;

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    calledSources.add(source);
    if (exceptionToThrow != null) {
      throw exceptionToThrow!;
    }
    return XFile.fromData(
      Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]),
      name: 'mock.jpg',
    );
  }
}

void main() {
  testWidgets('Halaman Login menampilkan form masuk, Google Sign-In, dan tautan Daftar',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>(
        create: (_) => AuthProvider(),
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const LoginScreen(),
        ),
      ),
    );

    expect(find.text('Masuk ke Akun'), findsOneWidget);
    expect(find.text('Masuk'), findsOneWidget);
    expect(find.text('Masuk dengan Google'), findsOneWidget);
    expect(find.text('Belum punya akun? '), findsOneWidget);
    expect(find.text('Daftar'), findsOneWidget);
  });

  test('DetectionRecord.fromJson mem-parse payload backend v1 dengan benar', () {
    final json = {
      'id': 'rec-001',
      'status': 'success',
      'image_url': '/uploads/detections/sample.jpg',
      'image_width': 800,
      'image_height': 600,
      'helmet_status': 'without_helmet',
      'helmet_detected': false,
      'rider_count': 1,
      'helmet_count': 0,
      'without_helmet_count': 1,
      'plate_number': 'N 1234 ABC',
      'plate_region': 'Malang Raya, Pasuruan, Probolinggo, Lumajang',
      'plate_numbers': ['N 1234 ABC'],
      'processing_time_ms': 123.4,
      'boxes': [
        {
          'label': 'without_helmet',
          'confidence': 0.91,
          'bbox': {'x1': 10, 'y1': 20, 'x2': 100, 'y2': 120},
          'plate_text': null,
        },
        {
          'label': 'number_plate',
          'confidence': 0.87,
          'bbox': {'x1': 200, 'y1': 300, 'x2': 350, 'y2': 360},
          'plate_text': 'N 1234 ABC',
        },
      ],
    };

    final parsed = DetectionRecord.fromJson(json);
    expect(parsed.id, 'rec-001');
    expect(parsed.imageWidth, 800);
    expect(parsed.isViolation, true);
    expect(parsed.plateNumber, 'N 1234 ABC');
    expect(parsed.boxes.length, 2);
    expect(parsed.boxes[1].displayLabel, 'Plat: N 1234 ABC');
  });

  test('PlateRegionHelper memetakan kode TNKB Indonesia dengan akurat', () {
    expect(
      PlateRegionHelper.getRegion('N 4567 XYZ'),
      'Malang Raya, Pasuruan, Probolinggo, Lumajang',
    );
    expect(
      PlateRegionHelper.getRegion('B 1234 ABC'),
      'DKI Jakarta, Depok, Bekasi, Tangerang',
    );
    expect(
      PlateRegionHelper.getRegion('L 9999 ZZ'),
      'Surabaya',
    );
    expect(
      PlateRegionHelper.getRegion('BZ 1234 XY'),
      'Wilayah Tidak Diketahui',
    );
    expect(
      PlateRegionHelper.getRegion('DK 8899 AA'),
      'Bali',
    );
  });

  testWidgets(
      'DetectScreen memanggil ImagePicker dengan ImageSource yang benar untuk Ambil Foto dan Pilih Galeri',
      (WidgetTester tester) async {
    final fakePicker = _FakeImagePicker();
    final fakeAuth = _FakeAuthProvider();
    final fakeDetection = _FakeDetectionProvider();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: fakeAuth),
          ChangeNotifierProvider<DetectionProvider>.value(value: fakeDetection),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: DetectScreen(
            imagePicker: fakePicker,
            requestPermission: (_) async => PermissionStatus.granted,
          ),
        ),
      ),
    );

    await tester.ensureVisible(find.text('Ambil Foto'));
    await tester.tap(find.text('Ambil Foto'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Pilih Galeri'));
    await tester.tap(find.text('Pilih Galeri'));
    await tester.pumpAndSettle();

    expect(fakePicker.calledSources, [ImageSource.camera, ImageSource.gallery]);
    expect(fakeDetection.detectCallCount, 2);
  });

  testWidgets(
      'DetectScreen menampilkan dialog izin Bahasa Indonesia saat izin kamera ditolak',
      (WidgetTester tester) async {
    final fakePicker = _FakeImagePicker();
    final fakeAuth = _FakeAuthProvider();
    final fakeDetection = _FakeDetectionProvider();
    var openedSettings = false;

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: fakeAuth),
          ChangeNotifierProvider<DetectionProvider>.value(value: fakeDetection),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: DetectScreen(
            imagePicker: fakePicker,
            requestPermission: (_) async => PermissionStatus.denied,
            openSettings: () async {
              openedSettings = true;
              return true;
            },
          ),
        ),
      ),
    );

    await tester.ensureVisible(find.text('Ambil Foto'));
    await tester.tap(find.text('Ambil Foto'));
    await tester.pumpAndSettle();

    expect(find.text('Izin Kamera Diperlukan'), findsOneWidget);
    expect(find.text('Buka Pengaturan'), findsOneWidget);

    await tester.tap(find.text('Buka Pengaturan'));
    await tester.pumpAndSettle();

    expect(openedSettings, true);
    expect(fakePicker.calledSources, isEmpty);
  });
}
