import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme/app_theme.dart';

/// Halaman pratinjau kamera langsung (terutama untuk Web dan Desktop)
/// agar tombol "Ambil Foto" membuka kamera sungguhan, bukan sekadar file picker.
class LiveCameraScreen extends StatefulWidget {
  final List<CameraDescription> cameras;

  const LiveCameraScreen({super.key, required this.cameras});

  @override
  State<LiveCameraScreen> createState() => _LiveCameraScreenState();
}

class _LiveCameraScreenState extends State<LiveCameraScreen> {
  CameraController? _controller;
  int _selectedCameraIndex = 0;
  bool _isInitializing = true;
  bool _isCapturing = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _initCamera(_selectedCameraIndex);
  }

  Future<void> _initCamera(int index) async {
    setState(() {
      _isInitializing = true;
      _errorMessage = null;
    });

    final oldController = _controller;
    _controller = null;
    await oldController?.dispose();

    if (widget.cameras.isEmpty) {
      if (!mounted) return;
      setState(() {
        _isInitializing = false;
        _errorMessage = 'Tidak ada kamera yang tersedia pada perangkat ini.';
      });
      return;
    }

    final controller = CameraController(
      widget.cameras[index],
      ResolutionPreset.high,
      enableAudio: false,
    );

    try {
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _isInitializing = false;
      });
    } catch (e) {
      await controller.dispose();
      if (!mounted) return;
      setState(() {
        _isInitializing = false;
        _errorMessage = 'Gagal membuka kamera: $e';
      });
    }
  }

  Future<void> _capturePhoto() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized || _isCapturing) {
      return;
    }

    setState(() => _isCapturing = true);
    try {
      final file = await controller.takePicture();
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      if (bytes.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Hasil foto kamera kosong. Silakan coba lagi.'),
            backgroundColor: AppColors.violation,
          ),
        );
        setState(() => _isCapturing = false);
        return;
      }
      Navigator.of(context).pop<Uint8List>(bytes);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isCapturing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mengambil foto dari kamera: $e'),
          backgroundColor: AppColors.violation,
        ),
      );
    }
  }

  void _switchCamera() {
    if (widget.cameras.length <= 1 || _isInitializing || _isCapturing) return;
    _selectedCameraIndex = (_selectedCameraIndex + 1) % widget.cameras.length;
    _initCamera(_selectedCameraIndex);
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text(
          'Kamera Langsung',
          style: TextStyle(color: Colors.white),
        ),
        actions: [
          if (widget.cameras.length > 1)
            IconButton(
              onPressed: _switchCamera,
              icon: const Icon(LucideIcons.switchCamera, color: Colors.white),
              tooltip: 'Ganti Kamera',
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: _buildPreview(),
              ),
            ),
            Container(
              color: Colors.black,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  TextButton(
                    onPressed: _isCapturing
                        ? null
                        : () => Navigator.of(context).pop<Uint8List?>(null),
                    child: const Text(
                      'Batal',
                      style: TextStyle(color: Colors.white70, fontSize: 16),
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: (_isInitializing ||
                            _isCapturing ||
                            _errorMessage != null ||
                            _controller == null)
                        ? null
                        : _capturePhoto,
                    icon: _isCapturing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(LucideIcons.camera),
                    label: Text(_isCapturing ? 'Menyimpan...' : 'Ambil Foto'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreview() {
    if (_isInitializing) {
      return const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(color: Colors.white),
          SizedBox(height: 12),
          Text(
            'Menyiapkan kamera...',
            style: TextStyle(color: Colors.white70),
          ),
        ],
      );
    }

    if (_errorMessage != null || _controller == null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              LucideIcons.videoOff,
              size: 48,
              color: Colors.white54,
            ),
            const SizedBox(height: 12),
            Text(
              _errorMessage ?? 'Kamera tidak tersedia.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70),
            ),
          ],
        ),
      );
    }

    return CameraPreview(_controller!);
  }
}
