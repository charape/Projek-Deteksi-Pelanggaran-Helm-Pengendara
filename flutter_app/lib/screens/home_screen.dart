import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../models/detection_model.dart';
import '../providers/auth_provider.dart';
import '../providers/detection_provider.dart';
import '../widgets/user_avatar.dart';
import 'view_profile_screen.dart';

class HomeScreen extends StatelessWidget {
  final VoidCallback onQuickCapture;
  final VoidCallback onQuickGallery;
  final VoidCallback onViewAllHistory;

  const HomeScreen({
    super.key,
    required this.onQuickCapture,
    required this.onQuickGallery,
    required this.onViewAllHistory,
  });

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final detection = context.watch<DetectionProvider>();
    final user = auth.user;
    final summary = detection.summary;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            final token = auth.accessToken;
            if (token != null) {
              await Future.wait([
                auth.refreshProfile(),
                detection.loadSummary(token),
              ]);
            }
          },
          child: ListView(
            physics: AppTheme.platformScrollPhysics,
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 104),
            children: [
              // Header Personal
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Halo, ${user?.firstName ?? 'Petugas'}',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Icon(
                              LucideIcons.mapPin,
                              size: 15,
                              color: isDark
                                  ? AppColors.darkTextSecondary
                                  : AppColors.lightTextSecondary,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                (user?.location.trim().isNotEmpty ?? false)
                                    ? user!.location
                                    : 'Lokasi tugas belum diatur',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: isDark
                                      ? AppColors.darkTextSecondary
                                      : AppColors.lightTextSecondary,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  InkWell(
                    borderRadius: BorderRadius.circular(28),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const ViewProfileScreen(),
                        ),
                      );
                    },
                    child: Tooltip(
                      message: 'Lihat Profil',
                      child: UserAvatar(
                        name: user?.name ?? 'Petugas',
                        avatarUrl: user?.avatarUrl ?? '',
                        radius: 24,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Kartu Ringkasan Hari Ini (Hero Gradient Elegan)
              Container(
                decoration: BoxDecoration(
                  gradient: isDark
                      ? AppColors.heroDarkGradient
                      : AppColors.heroLightGradient,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.navy.withValues(alpha: isDark ? 0.35 : 0.16),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Ringkasan Hari Ini',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            DateFormat('d MMM yyyy').format(DateTime.now()),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: _StatMetricTile(
                            label: 'Total Diperiksa',
                            value: summary.todayTotal,
                            color: Colors.white,
                            onDarkGradient: true,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _StatMetricTile(
                            label: 'Memakai Helm',
                            value: summary.todayCompliant,
                            color: const Color(0xFF6EE7B7),
                            onDarkGradient: true,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _StatMetricTile(
                            label: 'Tanpa Helm',
                            value: summary.todayViolation,
                            color: const Color(0xFFFDA4AF),
                            onDarkGradient: true,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Kartu Aksi Cepat
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Aksi Cepat',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: onQuickCapture,
                          icon: const Icon(LucideIcons.camera),
                          label: const Text('Ambil Foto Pemeriksaan'),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: onQuickGallery,
                          icon: const Icon(LucideIcons.images),
                          label: const Text('Pilih dari Galeri'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 22),

              // Pemeriksaan Terbaru
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Pemeriksaan Terbaru',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  TextButton(
                    onPressed: onViewAllHistory,
                    child: const Text('Lihat semua'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (detection.isLoadingSummary && summary.recentItems.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
                )
              else if (detection.errorMessage != null &&
                  summary.recentItems.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 24,
                    ),
                    child: Column(
                      children: [
                        const Icon(
                          LucideIcons.wifiOff,
                          size: 36,
                          color: AppColors.violation,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          detection.errorMessage!,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: () {
                            final token = auth.accessToken;
                            if (token != null) {
                              detection.loadSummary(token);
                            }
                          },
                          icon: const Icon(LucideIcons.refreshCw, size: 16),
                          label: const Text('Coba lagi'),
                        ),
                      ],
                    ),
                  ),
                )
              else if (summary.recentItems.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 28),
                    child: Column(
                      children: [
                        Icon(
                          LucideIcons.clipboardCheck,
                          size: 40,
                          color: isDark
                              ? AppColors.darkTextSecondary
                              : AppColors.lightTextSecondary,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Belum ada pemeriksaan tercatat',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Ambil foto pengendara atau pilih dari galeri untuk mulai mencatat.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: isDark
                                ? AppColors.darkTextSecondary
                                : AppColors.lightTextSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                ...summary.recentItems.take(4).map(
                      (item) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _RecentInspectionTile(
                          record: item,
                          onTap: onViewAllHistory,
                        ),
                      ),
                    ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatMetricTile extends StatelessWidget {
  final String label;
  final int value;
  final Color color;
  final bool onDarkGradient;

  const _StatMetricTile({
    required this.label,
    required this.value,
    required this.color,
    this.onDarkGradient = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: onDarkGradient
            ? Colors.white.withValues(alpha: 0.12)
            : color.withValues(alpha: isDark ? 0.14 : 0.08),
        borderRadius: BorderRadius.circular(14),
        border: onDarkGradient
            ? Border.all(color: Colors.white.withValues(alpha: 0.16))
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$value',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: onDarkGradient
                      ? Colors.white.withValues(alpha: 0.85)
                      : (isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.lightTextSecondary),
                  fontWeight: FontWeight.w600,
                ),
            maxLines: 2,
          ),
        ],
      ),
    );
  }
}

class _RecentInspectionTile extends StatelessWidget {
  final DetectionRecord record;
  final VoidCallback onTap;

  const _RecentInspectionTile({
    required this.record,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final statusColor = record.isViolation
        ? AppColors.violation
        : (record.isCompliant ? AppColors.compliant : AppColors.warning);
    final statusBg = record.isViolation
        ? (isDark ? AppColors.violationSoftDark : AppColors.violationSoftLight)
        : (record.isCompliant
            ? (isDark ? AppColors.compliantSoftDark : AppColors.compliantSoftLight)
            : AppColors.warning.withValues(alpha: 0.15));
    final statusText = record.isViolation
        ? 'Pelanggaran'
        : (record.isCompliant ? 'Patuh' : 'Belum Jelas');

    final timeStr = record.createdAt != null
        ? DateFormat('HH:mm • d MMM').format(record.createdAt!.toLocal())
        : '-';

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  record.isViolation
                      ? LucideIcons.triangleAlert
                      : LucideIcons.badgeCheck,
                  color: statusColor,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      record.plateNumber.isNotEmpty
                          ? record.plateNumber
                          : 'Plat Tidak Terbaca',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${record.location.isNotEmpty ? record.location : 'Pos Tugas'} • $timeStr',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isDark
                            ? AppColors.darkTextSecondary
                            : AppColors.lightTextSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  statusText,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
