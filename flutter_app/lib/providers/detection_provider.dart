import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/detection_model.dart';
import '../services/detection_service.dart';

class DetectionProvider extends ChangeNotifier {
  final DetectionService _detectionService;

  DashboardSummary _summary = const DashboardSummary();
  List<DetectionRecord> _history = [];
  DetectionRecord? _latestResult;
  Uint8List? _selectedImageBytes;

  bool _isDetecting = false;
  bool _isLoadingSummary = false;
  bool _isLoadingHistory = false;
  String? _errorMessage;

  String _activeFilter = 'semua'; // semua | patuh | pelanggaran
  String _searchQuery = '';

  DetectionProvider({DetectionService? detectionService})
      : _detectionService = detectionService ?? DetectionService();

  DashboardSummary get summary => _summary;
  List<DetectionRecord> get history => _history;
  DetectionRecord? get latestResult => _latestResult;
  Uint8List? get selectedImageBytes => _selectedImageBytes;
  bool get isDetecting => _isDetecting;
  bool get isLoadingSummary => _isLoadingSummary;
  bool get isLoadingHistory => _isLoadingHistory;
  String? get errorMessage => _errorMessage;
  String get activeFilter => _activeFilter;
  String get searchQuery => _searchQuery;

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  void clearStateOnLogout() {
    _summary = const DashboardSummary();
    _history = [];
    _latestResult = null;
    _selectedImageBytes = null;
    _errorMessage = null;
    _activeFilter = 'semua';
    _searchQuery = '';
    notifyListeners();
  }

  Future<void> loadSummary(String token) async {
    _isLoadingSummary = true;
    notifyListeners();
    try {
      _summary = await _detectionService.fetchSummary(token);
      _errorMessage = null;
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoadingSummary = false;
      notifyListeners();
    }
  }

  Future<void> loadHistory(
    String token, {
    String? status,
    String? search,
  }) async {
    if (status != null) _activeFilter = status;
    if (search != null) _searchQuery = search;
    _isLoadingHistory = true;
    notifyListeners();
    try {
      _history = await _detectionService.fetchHistory(
        token,
        status: _activeFilter,
        search: _searchQuery,
      );
      _errorMessage = null;
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoadingHistory = false;
      notifyListeners();
    }
  }

  Future<bool> runDetection({
    required String token,
    required Uint8List imageBytes,
    String filename = 'capture.jpg',
    String location = '',
  }) async {
    _selectedImageBytes = imageBytes;
    _latestResult = null;
    _isDetecting = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final result = await _detectionService.detectImage(
        token,
        imageBytes,
        filename: filename,
        location: location,
      );
      _latestResult = result;
      _history = [result, ..._history];
      unawaitedRefresh(token);
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      return false;
    } finally {
      _isDetecting = false;
      notifyListeners();
    }
  }

  void unawaitedRefresh(String token) {
    loadSummary(token);
  }

  Future<DetectionRecord?> updatePlateNumber({
    required String token,
    required String recordId,
    required String newPlateNumber,
    String? location,
  }) async {
    try {
      final updated = await _detectionService.updateHistory(
        token,
        recordId,
        plateNumber: newPlateNumber,
        location: location,
      );
      if (_latestResult?.id == recordId) {
        _latestResult = updated;
      }
      _history = _history.map((item) => item.id == recordId ? updated : item).toList();
      final updatedRecent = _summary.recentItems
          .map((item) => item.id == recordId ? updated : item)
          .toList();
      _summary = DashboardSummary(
        totalInspections: _summary.totalInspections,
        compliantCount: _summary.compliantCount,
        violationCount: _summary.violationCount,
        todayTotal: _summary.todayTotal,
        todayCompliant: _summary.todayCompliant,
        todayViolation: _summary.todayViolation,
        recentItems: updatedRecent,
      );
      notifyListeners();
      return updated;
    } catch (e) {
      _errorMessage = e.toString();
      notifyListeners();
      return null;
    }
  }

  Future<bool> deleteRecord({
    required String token,
    required String recordId,
  }) async {
    try {
      await _detectionService.deleteHistory(token, recordId);
      _history.removeWhere((item) => item.id == recordId);
      if (_latestResult?.id == recordId) {
        _latestResult = null;
      }
      notifyListeners();
      await loadSummary(token);
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<void> exportHistoryCsv() async {
    if (_history.isEmpty) return;
    final dateFmt = DateFormat('yyyy-MM-dd HH:mm');
    final buffer = StringBuffer();
    buffer.writeln('Waktu,Status,Plat Nomor,Wilayah,Pengendara,Pakai Helm,Lokasi');

    String escapeCsv(String v) => '"${v.replaceAll('"', '""')}"';

    for (final item in _history) {
      final ts = item.createdAt != null
          ? dateFmt.format(item.createdAt!.toLocal())
          : '-';
      final statusLabel = item.isViolation
          ? 'Pelanggaran'
          : (item.isCompliant ? 'Patuh' : 'Tidak Terdeteksi');
      buffer.writeln([
        escapeCsv(ts),
        escapeCsv(statusLabel),
        escapeCsv(item.plateNumber.isEmpty ? '-' : item.plateNumber),
        escapeCsv(item.resolvedPlateRegion),
        item.riderCount,
        item.helmetCount,
        escapeCsv(item.location.isEmpty ? '-' : item.location),
      ].join(','));
    }

    final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    final filename = 'riwayat_pemeriksaan_helm_$stamp.csv';

    if (kIsWeb) {
      final bytes = Uint8List.fromList(utf8.encode(buffer.toString()));
      await Share.shareXFiles(
        [XFile.fromData(bytes, name: filename, mimeType: 'text/csv')],
        subject: 'Laporan Riwayat Pemeriksaan Helm',
      );
      return;
    }

    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$filename');
    await file.writeAsString(buffer.toString());

    await Share.shareXFiles(
      [XFile(file.path)],
      subject: 'Laporan Riwayat Pemeriksaan Helm',
    );
  }
}
