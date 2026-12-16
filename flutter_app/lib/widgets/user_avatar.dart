import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/constants/api_config.dart';
import '../core/theme/app_theme.dart';

class UserAvatar extends StatelessWidget {
  final String name;
  final String avatarUrl;
  final Uint8List? localBytes;
  final double radius;

  const UserAvatar({
    super.key,
    required this.name,
    this.avatarUrl = '',
    this.localBytes,
    this.radius = 24,
  });

  String get _initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (parts.isEmpty) return 'P';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts[1][0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final resolvedUrl = ApiConfig.resolveMediaUrl(avatarUrl);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? AppColors.primaryBlueDark.withValues(alpha: 0.25) : AppColors.navy.withValues(alpha: 0.1);
    final fgColor = isDark ? const Color(0xFF93C5FD) : AppColors.navy;

    ImageProvider? imageProvider;
    if (localBytes != null) {
      imageProvider = MemoryImage(localBytes!);
    } else if (resolvedUrl.isNotEmpty) {
      imageProvider = NetworkImage(resolvedUrl);
    }

    return CircleAvatar(
      radius: radius,
      backgroundColor: bgColor,
      backgroundImage: imageProvider,
      onBackgroundImageError: imageProvider != null ? (_, _) {} : null,
      child: imageProvider == null
          ? Text(
              _initials,
              style: TextStyle(
                color: fgColor,
                fontSize: radius * 0.72,
                fontWeight: FontWeight.w700,
              ),
            )
          : null,
    );
  }
}
