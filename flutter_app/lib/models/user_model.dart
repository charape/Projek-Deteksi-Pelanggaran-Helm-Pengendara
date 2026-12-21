class UserModel {
  final String id;
  final String name;
  final String email;
  final String nip;
  final String phone;
  final String role;
  final String location;
  final String avatarUrl;
  final String authProvider;
  final bool hasPassword;
  final bool isVerified;
  final bool telegramLinked;
  final String telegramUsername;
  final String telegramChatId;
  final String telegramLinkedAt;
  final DateTime? createdAt;
  final int totalInspections;
  final int compliantCount;
  final int violationCount;

  const UserModel({
    required this.id,
    required this.name,
    required this.email,
    this.nip = '',
    this.phone = '',
    this.role = 'Petugas Lapangan',
    this.location = '',
    this.avatarUrl = '',
    this.authProvider = 'email',
    this.hasPassword = false,
    this.isVerified = true,
    this.telegramLinked = false,
    this.telegramUsername = '',
    this.telegramChatId = '',
    this.telegramLinkedAt = '',
    this.createdAt,
    this.totalInspections = 0,
    this.compliantCount = 0,
    this.violationCount = 0,
  });

  bool get isGoogleLinked => authProvider
      .toLowerCase()
      .split(',')
      .map((e) => e.trim())
      .contains('google');
  bool get isAppleLinked => authProvider
      .toLowerCase()
      .split(',')
      .map((e) => e.trim())
      .contains('apple');

  String get firstName {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'Petugas';
    return trimmed.split(RegExp(r'\s+')).first;
  }

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (parts.isEmpty) return 'P';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts[1][0]}'.toUpperCase();
  }

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? 'Petugas').toString(),
      email: (json['email'] ?? '').toString(),
      nip: (json['nip'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
      role: (json['role'] ?? 'Petugas Lapangan').toString(),
      location: (json['location'] ?? '').toString(),
      avatarUrl: (json['avatar_url'] ?? '').toString(),
      authProvider: (json['auth_provider'] ?? 'email').toString(),
      hasPassword: json['has_password'] == true || json['has_password'] == 1,
      isVerified: json['is_verified'] == true || json['is_verified'] == 1,
      telegramLinked: json['telegram_linked'] == true || json['telegram_linked'] == 1,
      telegramUsername: (json['telegram_username'] ?? '').toString(),
      telegramChatId: (json['telegram_chat_id'] ?? '').toString(),
      telegramLinkedAt: (json['telegram_linked_at'] ?? '').toString(),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
      totalInspections: (json['total_inspections'] as num?)?.toInt() ?? 0,
      compliantCount: (json['compliant_count'] as num?)?.toInt() ?? 0,
      violationCount: (json['violation_count'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'nip': nip,
        'phone': phone,
        'role': role,
        'location': location,
        'avatar_url': avatarUrl,
        'auth_provider': authProvider,
        'has_password': hasPassword,
        'is_verified': isVerified,
        'telegram_linked': telegramLinked,
        'telegram_username': telegramUsername,
        'telegram_chat_id': telegramChatId,
        'telegram_linked_at': telegramLinkedAt,
        'created_at': createdAt?.toIso8601String(),
        'total_inspections': totalInspections,
        'compliant_count': compliantCount,
        'violation_count': violationCount,
      };

  UserModel copyWith({
    String? name,
    String? email,
    String? nip,
    String? phone,
    String? role,
    String? location,
    String? avatarUrl,
    String? authProvider,
    bool? hasPassword,
    bool? isVerified,
    bool? telegramLinked,
    String? telegramUsername,
    String? telegramChatId,
    String? telegramLinkedAt,
    DateTime? createdAt,
    int? totalInspections,
    int? compliantCount,
    int? violationCount,
  }) {
    return UserModel(
      id: id,
      name: name ?? this.name,
      email: email ?? this.email,
      nip: nip ?? this.nip,
      phone: phone ?? this.phone,
      role: role ?? this.role,
      location: location ?? this.location,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      authProvider: authProvider ?? this.authProvider,
      hasPassword: hasPassword ?? this.hasPassword,
      isVerified: isVerified ?? this.isVerified,
      telegramLinked: telegramLinked ?? this.telegramLinked,
      telegramUsername: telegramUsername ?? this.telegramUsername,
      telegramChatId: telegramChatId ?? this.telegramChatId,
      telegramLinkedAt: telegramLinkedAt ?? this.telegramLinkedAt,
      createdAt: createdAt ?? this.createdAt,
      totalInspections: totalInspections ?? this.totalInspections,
      compliantCount: compliantCount ?? this.compliantCount,
      violationCount: violationCount ?? this.violationCount,
    );
  }
}
