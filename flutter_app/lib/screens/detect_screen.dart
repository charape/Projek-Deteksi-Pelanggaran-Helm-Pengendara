import 'dart:async';
import 'dart:io' show Platform;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../models/detection_model.dart';
import '../providers/auth_provider.dart';
import '../providers/detection_provider.dart';
import '../widgets/bounding_box_painter.dart';
import '../widgets/scanning_laser_overlay.dart';
import '../widgets/tnkb_plate_card.dart';
import 'live_camera_screen.dart';

class DetectScreen extends StatefulWidget {
  final ImageSource? pendingSource;
  final int triggerNonce;
  final VoidCallback? onSourceHandled;
  final ImagePicker? imagePicker;
  final Future<PermissionStatus> Function(Permission permission)? requestPermission;
  final Future<bool> Function()? openSettings;
  final Future<List<CameraDescription>> Function()? listCameras;
  final Future<Uint8List?> Function(
    BuildContext context,
    List<CameraDescription> cameras,
  )? openLiveCamera;

  const DetectScreen({
    super.key,
    this.pendingSource,
    this.triggerNonce = 0,
    this.onSourceHandled,
    this.imagePicker,
    this.requestPermission,
    this.openSettings,
    this.listCameras,
    this.openLiveCamera,
  });

  @override
  State<DetectScreen> createState() => _DetectScreenState();
}

class _DetectScreenState extends State<DetectScreen> {
  late final ImagePicker _picker = widget.imagePicker ?? ImagePicker();
  bool _showBoxes = true;
  int _lastHandledNonce = 0;

  @override
  void initState() {
    super.initState();
    _checkPendingTrigger();
  }

  @override
  void didUpdateWidget(covariant DetectScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _checkPendingTrigger();
  }

  void _checkPendingTrigger() {
    if (widget.pendingSource != null && widget.triggerNonce != _lastHandledNonce) {
      _lastHandledNonce = widget.triggerNonce;
      final source = widget.pendingSource!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.onSourceHandled?.call();
        if (mounted) {
          _pickAndDetect(source);
        }
      });
    }
  }

  bool get _isDesktopOrWeb {
    if (kIsWeb) return true;
    return Platform.isWindows || Platform.isMacOS || Platform.isLinux;
  }

  bool get _isMobilePlatform {
    if (kIsWeb) return false;
    return Platform.isAndroid || Platform.isIOS;
  }

  void _showErrorSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.violation,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showInfoSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _showPermissionDeniedDialog({required bool isCamera}) async {
    if (!mounted) return;
    final title = isCamera ? 'Izin Kamera Diperlukan' : 'Izin Galeri Diperlukan';
    final description = isCamera
        ? 'Aplikasi memerlukan izin akses kamera untuk memotret pengendara secara langsung. Silakan aktifkan izin kamera di Pengaturan Aplikasi.'
        : 'Aplikasi memerlukan izin akses galeri foto untuk memilih gambar pemeriksaan. Silakan aktifkan izin foto di Pengaturan Aplikasi.';

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(description),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Tutup'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              final openSettingsFn = widget.openSettings ?? openAppSettings;
              await openSettingsFn();
            },
            child: const Text('Buka Pengaturan'),
          ),
        ],
      ),
    );
  }

  Future<bool> _ensureMobileCameraPermission() async {
    if (!_isMobilePlatform && widget.requestPermission == null) {
      return true;
    }
    final requestFn =
        widget.requestPermission ?? (Permission p) => p.request();
    final status = await requestFn(Permission.camera);
    if (status.isGranted || status.isLimited) {
      return true;
    }
    await _showPermissionDeniedDialog(isCamera: true);
    return false;
  }

  Future<void> _submitBytesForDetection(
    Uint8List bytes,
    String filename,
  ) async {
    if (!mounted) return;
    if (bytes.isEmpty) {
      _showErrorSnackBar(
        'File gambar rusak atau kosong. Silakan pilih atau ambil foto lain.',
      );
      return;
    }

    final auth = context.read<AuthProvider>();
    final token = auth.accessToken;
    if (token == null || token.isEmpty) return;

    final detProvider = context.read<DetectionProvider>();
    final ok = await detProvider.runDetection(
      token: token,
      imageBytes: bytes,
      filename: filename,
      location: auth.user?.location ?? '',
    );

    if (!mounted) return;
    if (!ok && detProvider.errorMessage != null) {
      _showErrorSnackBar(detProvider.errorMessage!);
    }
  }

  Future<void> _pickFromImagePicker(ImageSource source) async {
    final picked = await _picker
        .pickImage(
          source: source,
          preferredCameraDevice: CameraDevice.rear,
          imageQuality: 95,
          maxWidth: 2048,
        )
        .timeout(const Duration(seconds: 60));

    if (picked == null || !mounted) return;

    Uint8List bytes;
    try {
      bytes = await picked.readAsBytes();
    } catch (_) {
      _showErrorSnackBar(
        'File gambar tidak dapat dibaca atau rusak. Silakan pilih foto lain.',
      );
      return;
    }

    await _submitBytesForDetection(
      bytes,
      picked.name.isNotEmpty ? picked.name : 'capture.jpg',
    );
  }

  Future<void> _pickAndDetect(ImageSource source) async {
    final auth = context.read<AuthProvider>();
    final token = auth.accessToken;
    if (token == null || token.isEmpty) return;

    try {
      if (source == ImageSource.camera) {
        if (_isDesktopOrWeb && widget.imagePicker == null) {
          List<CameraDescription> cameras = const [];
          try {
            final listCamerasFn = widget.listCameras ?? availableCameras;
            cameras = await listCamerasFn();
          } catch (_) {
            cameras = const [];
          }

          if (!mounted) return;
          if (cameras.isNotEmpty) {
            final openLiveCameraFn = widget.openLiveCamera ??
                (BuildContext ctx, List<CameraDescription> cams) =>
                    Navigator.of(ctx).push<Uint8List>(
                      MaterialPageRoute(
                        builder: (_) => LiveCameraScreen(cameras: cams),
                      ),
                    );
            final capturedBytes = await openLiveCameraFn(context, cameras);
            if (capturedBytes == null || !mounted) return;
            await _submitBytesForDetection(capturedBytes, 'live_capture.jpg');
            return;
          }

          _showInfoSnackBar(
            kIsWeb
                ? 'Kamera browser tidak terdeteksi, menggunakan pengambilan file.'
                : 'Kamera perangkat tidak terdeteksi, menggunakan pengambilan file.',
          );
          await _pickFromImagePicker(ImageSource.gallery);
          return;
        }

        final allowed = await _ensureMobileCameraPermission();
        if (!allowed || !mounted) return;
      }

      await _pickFromImagePicker(source);
    } on PlatformException catch (e) {
      if (!mounted) return;
      if (e.code == 'camera_access_denied') {
        await _showPermissionDeniedDialog(isCamera: true);
      } else if (e.code == 'photo_access_denied') {
        await _showPermissionDeniedDialog(isCamera: false);
      } else if (e.code == 'camera_unavailable') {
        _showErrorSnackBar('Kamera tidak tersedia pada perangkat ini.');
      } else {
        final label = source == ImageSource.camera ? 'kamera' : 'galeri';
        _showErrorSnackBar(
          'Gagal mengakses $label: ${e.message ?? e.code}',
        );
      }
    } on TimeoutException {
      _showErrorSnackBar(
        'Pengambilan gambar melebihi batas waktu. Silakan coba lagi.',
      );
    } catch (e) {
      _showErrorSnackBar(
        'Gagal mengakses ${source == ImageSource.camera ? 'kamera' : 'galeri'}: $e',
      );
    }
  }

  void _openFullScreenImage(Uint8List imageBytes, DetectionRecord? record) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _FullScreenImageViewer(
          imageBytes: imageBytes,
          record: record,
          showBoxes: _showBoxes,
        ),
      ),
    );
  }

  Future<void> _showEditPlateDialog(DetectionRecord record) async {
    final plateCtrl = TextEditingController(text: record.plateNumber);
    final token = context.read<AuthProvider>().accessToken;
    if (token == null) return;

    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ubah Plat Nomor'),
        content: TextField(
          controller: plateCtrl,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: 'Nomor Plat',
            hintText: 'Contoh: N 1234 ABC',
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(plateCtrl.text.trim()),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );

    if (updated == null || !mounted) return;

    final res = await context.read<DetectionProvider>().updatePlateNumber(
          token: token,
          recordId: record.id,
          newPlateNumber: updated,
        );
    if (!mounted) return;
    if (res != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Plat nomor berhasil diperbarui.'),
          backgroundColor: AppColors.compliant,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final detection = context.watch<DetectionProvider>();
    final imageBytes = detection.selectedImageBytes;
    final record = detection.latestResult;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pemeriksaan'),
        actions: [
          if (record != null && record.boxes.isNotEmpty)
            TextButton.icon(
              onPressed: () => setState(() => _showBoxes = !_showBoxes),
              icon: Icon(
                _showBoxes
                    ? LucideIcons.scan
                    : LucideIcons.eyeOff,
                size: 18,
              ),
              label: Text(_showBoxes ? 'Kotak Aktif' : 'Kotak Mati'),
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: AppTheme.platformScrollPhysics,
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 104),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Area Pratinjau Foto 4:3
              AspectRatio(
                aspectRatio: 4 / 3,
                child: Container(
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: _buildPreviewContent(
                    context,
                    imageBytes: imageBytes,
                    record: record,
                    isDetecting: detection.isDetecting,
                  ),
                ),
              ),
              if (imageBytes != null && !detection.isDetecting) ...[
                const SizedBox(height: 6),
                Text(
                  'Ketuk foto untuk memperbesar tampilan',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.lightTextSecondary,
                  ),
                ),
              ],
              const SizedBox(height: 16),

              // Dua Tombol Utama Besar Ramah Ibu Jari
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: detection.isDetecting
                          ? null
                          : () => _pickAndDetect(ImageSource.camera),
                      icon: const Icon(LucideIcons.camera),
                      label: const Text('Ambil Foto'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: detection.isDetecting
                          ? null
                          : () => _pickAndDetect(ImageSource.gallery),
                      icon: const Icon(LucideIcons.images),
                      label: const Text('Pilih Galeri'),
                    ),
                  ),
                ],
              ),

              if (detection.isDetecting) ...[
                const SizedBox(height: 20),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                    child: Row(
                      children: [
                        const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2.6),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Memeriksa foto...',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Sedang memeriksa penggunaan helm dan membaca plat nomor.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: isDark
                                      ? AppColors.darkTextSecondary
                                      : AppColors.lightTextSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              if (record != null && !detection.isDetecting) ...[
                const SizedBox(height: 20),
                _StatusSummaryCard(record: record),
                if (record.riders.length > 1) ...[
                  const SizedBox(height: 14),
                  _MultiRiderSummaryCard(riders: record.riders),
                ],
                const SizedBox(height: 14),
                TnkbPlateCard(
                  plateNumber: record.plateNumber,
                  plateRegion: record.resolvedPlateRegion,
                  onEditPressed: record.id.isNotEmpty
                      ? () => _showEditPlateDialog(record)
                      : null,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPreviewContent(
    BuildContext context, {
    required Uint8List? imageBytes,
    required DetectionRecord? record,
    required bool isDetecting,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (imageBytes == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                LucideIcons.imagePlus,
                size: 46,
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary,
              ),
              const SizedBox(height: 12),
              Text(
                'Belum ada foto dipilih. Ambil foto pengendara atau pilih dari galeri.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.lightTextSecondary,
                    ),
              ),
            ],
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: isDetecting ? null : () => _openFullScreenImage(imageBytes, record),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (record != null &&
              _showBoxes &&
              record.boxes.isNotEmpty &&
              record.imageWidth > 0 &&
              record.imageHeight > 0)
            Center(
              child: AspectRatio(
                aspectRatio: record.imageWidth / record.imageHeight,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.memory(imageBytes, fit: BoxFit.fill),
                    CustomPaint(
                      painter: BoundingBoxPainter(
                        detections: record.boxes,
                        imageWidth: record.imageWidth,
                        imageHeight: record.imageHeight,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            Image.memory(imageBytes, fit: BoxFit.contain),
          if (isDetecting)
            ScanningLaserOverlay(
              laserColor: Theme.of(context).colorScheme.primary,
            ),
          if (!isDetecting)
            Positioned(
              right: 10,
              bottom: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.62),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.zoomIn, size: 16, color: Colors.white),
                    SizedBox(width: 4),
                    Text(
                      'Perbesar',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _StatusSummaryCard extends StatelessWidget {
  final DetectionRecord record;

  const _StatusSummaryCard({required this.record});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isViolation = record.isViolation;
    final isCompliant = record.isCompliant;

    final badgeColor = isViolation
        ? AppColors.violation
        : (isCompliant ? AppColors.compliant : AppColors.warning);
    final softBg = isViolation
        ? (isDark ? AppColors.violationSoftDark : AppColors.violationSoftLight)
        : (isCompliant
            ? (isDark ? AppColors.compliantSoftDark : AppColors.compliantSoftLight)
            : AppColors.warning.withValues(alpha: 0.14));

    final statusTitle = isViolation
        ? 'TIDAK MEMAKAI HELM'
        : (isCompliant ? 'PATUH HELM' : 'STATUS BELUM TERDETEKSI');

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: softBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: badgeColor.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  Icon(
                    isViolation
                        ? LucideIcons.octagonAlert
                        : (isCompliant
                            ? LucideIcons.badgeCheck
                            : LucideIcons.circleQuestionMark),
                    color: badgeColor,
                    size: 26,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          statusTitle,
                          style: TextStyle(
                            color: badgeColor,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isViolation
                              ? 'Terdeteksi pengendara tanpa helm.'
                              : (isCompliant
                                  ? 'Pengendara terdeteksi mengenakan helm.'
                                  : 'Coba ambil ulang foto dari sudut yang lebih jelas.'),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: isDark
                                ? AppColors.darkTextSecondary
                                : AppColors.lightTextSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _CountChip(
                    label: 'Pengendara',
                    value: '${record.riderCount}',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _CountChip(
                    label: 'Pakai Helm',
                    value: '${record.helmetCount}',
                    valueColor: AppColors.compliant,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _CountChip(
                    label: 'Tanpa Helm',
                    value: '${record.withoutHelmetCount}',
                    valueColor: AppColors.violation,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _CountChip(
                    label: 'Boncengan',
                    value: record.isPillion
                        ? 'Ya (${record.pillionCount})'
                        : 'Tidak',
                    valueColor: record.isPillion ? AppColors.primaryBlue : null,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _CountChip(
                    label: 'Spion',
                    value: '${record.mirrorCount}',
                    valueColor: record.mirrorCount >= 2
                        ? AppColors.compliant
                        : AppColors.accentViolet,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _CountChip(
                    label: 'Pelanggaran',
                    value: '${record.violationsCount}',
                    valueColor: record.violationsCount > 0
                        ? AppColors.violation
                        : AppColors.compliant,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MultiRiderSummaryCard extends StatelessWidget {
  final List<RiderSummaryModel> riders;

  const _MultiRiderSummaryCard({required this.riders});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Ringkasan Per Pengendara (${riders.length})',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            for (int i = 0; i < riders.length; i++) ...[
              if (i > 0) const Divider(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          i == 0 ? 'Pengemudi' : 'Boncengan #$i',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          riders[i].plate != null && riders[i].plate!.text.isNotEmpty
                              ? 'Plat: ${riders[i].plate!.text}'
                              : 'Plat tidak terdeteksi',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: isDark
                                ? AppColors.darkTextSecondary
                                : AppColors.lightTextSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: riders[i].isViolation
                          ? AppColors.violation.withValues(alpha: 0.14)
                          : (riders[i].isCompliant
                              ? AppColors.compliant.withValues(alpha: 0.14)
                              : AppColors.warning.withValues(alpha: 0.14)),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      riders[i].isViolation
                          ? 'Tanpa Helm'
                          : (riders[i].isCompliant ? 'Patuh Helm' : 'Belum Jelas'),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: riders[i].isViolation
                            ? AppColors.violation
                            : (riders[i].isCompliant
                                ? AppColors.compliant
                                : AppColors.warning),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CountChip extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _CountChip({
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkBackground : AppColors.lightBackground,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: valueColor,
                ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: isDark
                      ? AppColors.darkTextSecondary
                      : AppColors.lightTextSecondary,
                ),
          ),
        ],
      ),
    );
  }
}

class _FullScreenImageViewer extends StatelessWidget {
  final Uint8List imageBytes;
  final DetectionRecord? record;
  final bool showBoxes;

  const _FullScreenImageViewer({
    required this.imageBytes,
    required this.record,
    required this.showBoxes,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text(
          'Foto Pemeriksaan',
          style: TextStyle(color: Colors.white),
        ),
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 1.0,
          maxScale: 4.0,
          child: (record != null &&
                  showBoxes &&
                  record!.boxes.isNotEmpty &&
                  record!.imageWidth > 0 &&
                  record!.imageHeight > 0)
              ? AspectRatio(
                  aspectRatio: record!.imageWidth / record!.imageHeight,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.memory(imageBytes, fit: BoxFit.fill),
                      CustomPaint(
                        painter: BoundingBoxPainter(
                          detections: record!.boxes,
                          imageWidth: record!.imageWidth,
                          imageHeight: record!.imageHeight,
                        ),
                      ),
                    ],
                  ),
                )
              : Image.memory(imageBytes, fit: BoxFit.contain),
        ),
      ),
    );
  }
}
