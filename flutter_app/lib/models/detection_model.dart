import '../core/utils/plate_region_helper.dart';

class BoundingBoxModel {
  final double x1;
  final double y1;
  final double x2;
  final double y2;

  const BoundingBoxModel({
    required this.x1,
    required this.y1,
    required this.x2,
    required this.y2,
  });

  factory BoundingBoxModel.fromJson(Map<String, dynamic> json) {
    return BoundingBoxModel(
      x1: (json['x1'] as num?)?.toDouble() ?? 0.0,
      y1: (json['y1'] as num?)?.toDouble() ?? 0.0,
      x2: (json['x2'] as num?)?.toDouble() ?? 0.0,
      y2: (json['y2'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class DetectionBox {
  final String label;
  final double confidence;
  final BoundingBoxModel bbox;
  final String? plateText;

  const DetectionBox({
    required this.label,
    required this.confidence,
    required this.bbox,
    this.plateText,
  });

  factory DetectionBox.fromJson(Map<String, dynamic> json) {
    return DetectionBox(
      label: (json['label'] ?? 'unknown').toString(),
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.0,
      bbox: BoundingBoxModel.fromJson(
        (json['bbox'] as Map<String, dynamic>?) ?? const {},
      ),
      plateText: json['plate_text']?.toString(),
    );
  }

  String get displayLabel {
    switch (label) {
      case 'with_helmet':
        return 'Pakai Helm';
      case 'without_helmet':
        return 'Tanpa Helm';
      case 'rider':
        return 'Pengendara';
      case 'number_plate':
        return plateText != null && plateText!.isNotEmpty
            ? 'Plat: $plateText'
            : 'Plat Nomor';
      case 'spion':
        return 'Spion';
      default:
        return label;
    }
  }
}

class RiderPlateModel {
  final String text;
  final double ocrConfidence;
  final bool valid;
  final String region;

  const RiderPlateModel({
    this.text = '',
    this.ocrConfidence = 0.0,
    this.valid = false,
    this.region = 'Wilayah Tidak Diketahui',
  });

  factory RiderPlateModel.fromJson(Map<String, dynamic> json) {
    return RiderPlateModel(
      text: (json['text'] ?? '').toString(),
      ocrConfidence: (json['ocr_confidence'] as num?)?.toDouble() ?? 0.0,
      valid: json['valid'] == true,
      region: (json['region'] ?? 'Wilayah Tidak Diketahui').toString(),
    );
  }
}

class RiderSummaryModel {
  final String helmetStatus;
  final double helmetConfidence;
  final RiderPlateModel? plate;
  final String plateAssociation;

  const RiderSummaryModel({
    required this.helmetStatus,
    this.helmetConfidence = 0.0,
    this.plate,
    this.plateAssociation = 'matched',
  });

  bool get isViolation => helmetStatus == 'without_helmet';
  bool get isCompliant => helmetStatus == 'with_helmet';

  factory RiderSummaryModel.fromJson(Map<String, dynamic> json) {
    final rawPlate = json['plate'];
    return RiderSummaryModel(
      helmetStatus: (json['helmet_status'] ?? 'unknown').toString(),
      helmetConfidence: (json['helmet_confidence'] as num?)?.toDouble() ?? 0.0,
      plate: rawPlate is Map<String, dynamic>
          ? RiderPlateModel.fromJson(rawPlate)
          : null,
      plateAssociation: (json['plate_association'] ?? 'matched').toString(),
    );
  }
}

class DetectionRecord {
  final String id;
  final String source;
  final String imageUrl;
  final int imageWidth;
  final int imageHeight;
  final String helmetStatus;
  final bool helmetDetected;
  final int riderCount;
  final int vehicleCount;
  final bool isPillion;
  final int pillionCount;
  final int helmetCount;
  final int withoutHelmetCount;
  final int plateCount;
  final int mirrorCount;
  final String mirrorStatus;
  final double helmetConfidence;
  final String plateNumber;
  final String plateRegion;
  final double plateConfidence;
  final List<String> plateNumbers;
  final List<DetectionBox> boxes;
  final List<RiderSummaryModel> riders;
  final int violationsCount;
  final String location;
  final String notes;
  final double processingTimeMs;
  final DateTime? createdAt;

  const DetectionRecord({
    required this.id,
    this.source = 'mobile',
    this.imageUrl = '',
    this.imageWidth = 0,
    this.imageHeight = 0,
    required this.helmetStatus,
    required this.helmetDetected,
    this.riderCount = 0,
    this.vehicleCount = 0,
    this.isPillion = false,
    this.pillionCount = 0,
    this.helmetCount = 0,
    this.withoutHelmetCount = 0,
    this.plateCount = 0,
    this.mirrorCount = 0,
    this.mirrorStatus = 'Tidak Terdeteksi',
    this.helmetConfidence = 0.0,
    this.plateNumber = '',
    this.plateRegion = '',
    this.plateConfidence = 0.0,
    this.plateNumbers = const [],
    this.boxes = const [],
    this.riders = const [],
    this.violationsCount = 0,
    this.location = '',
    this.notes = '',
    this.processingTimeMs = 0.0,
    this.createdAt,
  });

  bool get isViolation => helmetStatus == 'without_helmet';
  bool get isCompliant => helmetStatus == 'with_helmet';

  String get resolvedPlateRegion {
    if (plateRegion.trim().isNotEmpty) return plateRegion;
    if (plateNumber.trim().isEmpty) return 'Plat belum terbaca';
    return PlateRegionHelper.getRegion(plateNumber);
  }

  factory DetectionRecord.fromJson(Map<String, dynamic> json) {
    final rawBoxes = (json['boxes'] as List<dynamic>?) ??
        (json['detections'] as List<dynamic>?) ??
        const [];
    final rawRiders = (json['riders'] as List<dynamic>?) ?? const [];
    final rawPlates = (json['plate_numbers'] as List<dynamic>?) ?? const [];
    final plates = rawPlates.map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
    final plateNumber = (json['plate_number'] ?? (plates.isNotEmpty ? plates.first : '')).toString();
    final helmetStatus = (json['helmet_status'] ?? 'unknown').toString();

    return DetectionRecord(
      id: (json['id'] ?? '').toString(),
      source: (json['source'] ?? 'mobile').toString(),
      imageUrl: (json['image_url'] ?? '').toString(),
      imageWidth: (json['image_width'] as num?)?.toInt() ?? 0,
      imageHeight: (json['image_height'] as num?)?.toInt() ?? 0,
      helmetStatus: helmetStatus,
      helmetDetected: json['helmet_detected'] == true || helmetStatus == 'with_helmet',
      riderCount: (json['rider_count'] as num?)?.toInt() ?? 0,
      vehicleCount: (json['vehicle_count'] as num?)?.toInt() ?? 0,
      isPillion: json['is_pillion'] == true || json['is_pillion'] == 1,
      pillionCount: (json['pillion_count'] as num?)?.toInt() ?? 0,
      helmetCount: (json['helmet_count'] as num?)?.toInt() ?? 0,
      withoutHelmetCount: (json['without_helmet_count'] as num?)?.toInt() ?? 0,
      plateCount: (json['plate_count'] as num?)?.toInt() ?? 0,
      mirrorCount: (json['mirror_count'] as num?)?.toInt() ?? 0,
      mirrorStatus: (json['mirror_status'] ?? 'Tidak Terdeteksi').toString(),
      violationsCount: (json['violations_count'] as num?)?.toInt() ?? 0,
      helmetConfidence: (json['helmet_confidence'] as num?)?.toDouble() ?? 0.0,
      plateNumber: plateNumber,
      plateRegion: (json['plate_region'] ?? '').toString(),
      plateConfidence: (json['plate_confidence'] as num?)?.toDouble() ?? 0.0,
      plateNumbers: plates,
      boxes: rawBoxes
          .whereType<Map<String, dynamic>>()
          .map(DetectionBox.fromJson)
          .toList(),
      riders: rawRiders
          .whereType<Map<String, dynamic>>()
          .map(RiderSummaryModel.fromJson)
          .toList(),
      location: (json['location'] ?? '').toString(),
      notes: (json['notes'] ?? '').toString(),
      processingTimeMs: (json['processing_time_ms'] as num?)?.toDouble() ?? 0.0,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
    );
  }

  DetectionRecord copyWith({
    String? plateNumber,
    String? plateRegion,
    String? location,
    String? notes,
  }) {
    final nextPlate = plateNumber ?? this.plateNumber;
    return DetectionRecord(
      id: id,
      source: source,
      imageUrl: imageUrl,
      imageWidth: imageWidth,
      imageHeight: imageHeight,
      helmetStatus: helmetStatus,
      helmetDetected: helmetDetected,
      riderCount: riderCount,
      vehicleCount: vehicleCount,
      isPillion: isPillion,
      pillionCount: pillionCount,
      helmetCount: helmetCount,
      withoutHelmetCount: withoutHelmetCount,
      plateCount: plateCount,
      mirrorCount: mirrorCount,
      mirrorStatus: mirrorStatus,
      helmetConfidence: helmetConfidence,
      plateNumber: nextPlate,
      plateRegion: plateRegion ??
          (plateNumber != null ? PlateRegionHelper.getRegion(nextPlate) : this.plateRegion),
      plateConfidence: plateConfidence,
      plateNumbers: plateNumber != null ? (nextPlate.isNotEmpty ? [nextPlate] : []) : plateNumbers,
      boxes: boxes,
      riders: riders,
      violationsCount: violationsCount,
      location: location ?? this.location,
      notes: notes ?? this.notes,
      processingTimeMs: processingTimeMs,
      createdAt: createdAt,
    );
  }
}

class DashboardSummary {
  final int totalInspections;
  final int compliantCount;
  final int violationCount;
  final int todayTotal;
  final int todayCompliant;
  final int todayViolation;
  final List<DetectionRecord> recentItems;

  const DashboardSummary({
    this.totalInspections = 0,
    this.compliantCount = 0,
    this.violationCount = 0,
    this.todayTotal = 0,
    this.todayCompliant = 0,
    this.todayViolation = 0,
    this.recentItems = const [],
  });

  factory DashboardSummary.fromJson(Map<String, dynamic> json) {
    final rawRecent = (json['recent_items'] as List<dynamic>?) ?? const [];
    return DashboardSummary(
      totalInspections: (json['total_inspections'] as num?)?.toInt() ?? 0,
      compliantCount: (json['compliant_count'] as num?)?.toInt() ?? 0,
      violationCount: (json['violation_count'] as num?)?.toInt() ?? 0,
      todayTotal: (json['today_total'] as num?)?.toInt() ?? 0,
      todayCompliant: (json['today_compliant'] as num?)?.toInt() ?? 0,
      todayViolation: (json['today_violation'] as num?)?.toInt() ?? 0,
      recentItems: rawRecent
          .whereType<Map<String, dynamic>>()
          .map(DetectionRecord.fromJson)
          .toList(),
    );
  }
}
