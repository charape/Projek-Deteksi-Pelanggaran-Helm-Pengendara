import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../models/detection_model.dart';
import '../providers/auth_provider.dart';
import '../providers/detection_provider.dart';
import '../providers/locale_provider.dart';
import '../providers/theme_provider.dart';
import '../widgets/brand_logos.dart';
import '../widgets/compliance_trend_chart.dart';
import '../widgets/malang_weather_card.dart';
import '../widgets/skeleton_card.dart';
import '../widgets/user_avatar.dart';
import 'view_profile_screen.dart';

/// Halaman Beranda — 1:1 selaras template HTML CekHelm (Sapaan + Meta Verified + Cuaca Malang + 2x2 Bento + Telegram Strip + Timeline).
class HomeScreen extends StatelessWidget {
  final VoidCallback onQuickCapture;
  final VoidCallback onQuickGallery;
  final VoidCallback onViewAllHistory;
  final VoidCallback? onOpenProfile;

  const HomeScreen({
    super.key,
    required this.onQuickCapture,
    required this.onQuickGallery,
    required this.onViewAllHistory,
    this.onOpenProfile,
  });

  String _greetingEmoji(int hour) {
    if (hour >= 3 && hour < 6) return '🌅';
    if (hour >= 6 && hour < 11) return '☀️';
    if (hour >= 11 && hour < 15) return '🌤️';
    if (hour >= 15 && hour < 18) return '🌇';
    return '🌙';
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final detection = context.watch<DetectionProvider>();
    final strings = AppStrings.of(context);
    final user = auth.user;
    final summary = detection.summary;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    AppPresetPalette palette;
    try {
      palette = context.watch<ThemeProvider>().palette;
    } catch (_) {
      palette = AppTheme.paletteOf(AppThemePreset.emeraldPorcelain);
    }

    final nowHour = DateTime.now().hour;
    final greeting = '${strings.greetingForHour(nowHour)} ${_greetingEmoji(nowHour)}';

    final totalAll = summary.compliantCount + summary.violationCount;
    final patuhPct = totalAll > 0
        ? ((summary.compliantCount / totalAll) * 100).round()
        : 100;
    final pelPct = totalAll > 0
        ? ((summary.violationCount / totalAll) * 100).round()
        : 0;

    final accentColor = isDark ? palette.accentDark : palette.accentLight;
    final monthLabels = strings.isEn
        ? const ['Apr', 'May', 'Jun', 'Jul', 'Dec']
        : const ['Apr', 'Mei', 'Jun', 'Jul', 'Des'];
    final dayLabels = strings.isEn
        ? const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri']
        : const ['Sen', 'Sel', 'Rab', 'Kam', 'Jum'];

    final patuhSeries = <double>[
      2,
      4,
      3,
      6,
      math.max(3, summary.compliantCount + 2).toDouble(),
    ];
    final pelSeries = <double>[
      1,
      2,
      1,
      3,
      math.max(1, summary.violationCount + 1).toDouble(),
    ];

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
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 118),
            children: [
              // 1. Header Sapaan + Meta Verified + Bell Notifikasi + Avatar
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          greeting,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: isDark
                                ? AppColors.darkTextSecondary
                                : AppColors.lightTextSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                user?.name ?? 'Petugas Lapangan',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.35,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            const MetaVerifiedBadge(size: 18),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Tombol Notifikasi Bell dengan titik merah
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            strings.isEn
                                ? 'All notifications have been read.'
                                : 'Semua notifikasi telah dibaca.',
                          ),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: theme.colorScheme.outline),
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Icon(
                            LucideIcons.bell,
                            size: 18,
                            color: theme.colorScheme.onSurface,
                          ),
                          Positioned(
                            top: 8,
                            right: 9,
                            child: Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: const Color(0xFFF43F5E),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: theme.scaffoldBackgroundColor,
                                  width: 1.5,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Avatar berbingkai warna aksen
                  InkWell(
                    borderRadius: BorderRadius.circular(99),
                    onTap: () {
                      if (onOpenProfile != null) {
                        onOpenProfile!();
                      } else {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const ViewProfileScreen(),
                          ),
                        );
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: accentColor, width: 2),
                      ),
                      child: UserAvatar(
                        name: user?.name ?? 'Petugas',
                        avatarUrl: user?.avatarUrl ?? '',
                        radius: 17,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // 2. Widget Cuaca Malang (Gradient Card + Kota ↻ + Expandable 5 jam)
              const MalangWeatherCard(),
              const SizedBox(height: 14),

              // 3. 2×2 Bento Grid — 1:1 Template HTML
              Row(
                children: [
                  // Bento Card 1: Patuh (Hero Gradient + Watermark Helm)
                  Expanded(
                    child: _HeroPatuhBentoCard(
                      label: strings.compliant,
                      count: summary.compliantCount,
                      percent: patuhPct,
                      gradient: palette.bentoGradient(isDark),
                      onTap: onViewAllHistory,
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Bento Card 2: Pelanggaran (Surface + Watermark Segitiga)
                  Expanded(
                    child: _PelanggaranBentoCard(
                      label: strings.violations,
                      count: summary.violationCount,
                      percent: pelPct,
                      onTap: onViewAllHistory,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  // Bento Card 3: Animated Area Line Chart (Status Patuh)
                  Expanded(
                    child: AnimatedAreaTrendCard(
                      title: strings.isEn ? 'Compliance' : 'Status Patuh',
                      values: patuhSeries,
                      labels: monthLabels,
                      strokeColor: accentColor,
                      trailingBadge: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? AppColors.compliantSoftDark
                              : AppColors.compliantSoftLight,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '+$patuhPct%',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            color: isDark
                                ? AppColors.compliantDark
                                : AppColors.compliant,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Bento Card 4: Animated Area Line Chart (Pelanggaran)
                  Expanded(
                    child: AnimatedAreaTrendCard(
                      title: strings.violations,
                      values: pelSeries,
                      labels: dayLabels,
                      strokeColor: palette.swatchColors.last,
                      delayMs: 140,
                      trailingBadge: Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : palette.surfaceMutedLight,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Center(
                          child: Text(
                            '▸',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: accentColor,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // 4. Telegram Integration Quick Strip (Official Telegram Logo)
              Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(22),
                  onTap: () async {
                    await Clipboard.setData(
                      const ClipboardData(
                        text: 'https://t.me/DeteksiPelanggaran_bot',
                      ),
                    );
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Tautan @DeteksiPelanggaran_bot disalin ke papan klip.',
                        ),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    child: Row(
                      children: [
                        const TelegramBrandLogo(size: 30),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Bot Telegram CekHelm',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelLarge?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                '@DeteksiPelanggaran_bot',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: isDark
                                      ? AppColors.darkTextSecondary
                                      : AppColors.lightTextSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: user?.telegramLinked == true
                                ? const Color(0xFF0095F6).withValues(alpha: 0.12)
                                : (isDark
                                    ? Colors.white.withValues(alpha: 0.06)
                                    : palette.surfaceMutedLight),
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(
                              color: user?.telegramLinked == true
                                  ? const Color(0xFF0095F6)
                                      .withValues(alpha: 0.28)
                                  : theme.colorScheme.outline,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                user?.telegramLinked == true
                                    ? (strings.isEn ? 'Active' : 'Aktif')
                                    : (strings.isEn
                                        ? 'Not Linked'
                                        : 'Belum Tertaut'),
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: user?.telegramLinked == true
                                      ? const Color(0xFF0088F5)
                                      : (isDark
                                          ? AppColors.darkTextSecondary
                                          : AppColors.lightTextSecondary),
                                ),
                              ),
                              if (user?.telegramLinked == true) ...[
                                const SizedBox(width: 4),
                                const MetaVerifiedBadge(size: 13),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // 5. Tombol Aksi Cepat Pemeriksaan (Kamera & Galeri)
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: onQuickCapture,
                      icon: const Icon(LucideIcons.camera, size: 17),
                      label: Text(
                        strings.captureBtn,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onQuickGallery,
                      icon: const Icon(LucideIcons.images, size: 17),
                      label: Text(
                        strings.galleryBtn,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // 6. Pemeriksaan Terbaru (Timeline Card dengan Garis Putus-putus & Pill Detail)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      strings.recentInspections,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: onViewAllHistory,
                    child: Text(
                      strings.viewAll,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              if (detection.isLoadingSummary && summary.recentItems.isEmpty)
                const SkeletonCardList(count: 3, cardHeight: 68)
              else if (detection.errorMessage != null &&
                  summary.recentItems.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 22,
                    ),
                    child: Column(
                      children: [
                        const Icon(
                          LucideIcons.wifiOff,
                          size: 32,
                          color: AppColors.violation,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          detection.errorMessage!,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: () {
                            final token = auth.accessToken;
                            if (token != null) detection.loadSummary(token);
                          },
                          icon: const Icon(LucideIcons.refreshCw, size: 15),
                          label: const Text('Coba lagi'),
                        ),
                      ],
                    ),
                  ),
                )
              else if (summary.recentItems.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 24,
                    ),
                    child: Text(
                      strings.isEn
                          ? 'No inspections recorded yet.'
                          : 'Belum ada pemeriksaan tercatat.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isDark
                            ? AppColors.darkTextSecondary
                            : AppColors.lightTextSecondary,
                      ),
                    ),
                  ),
                )
              else
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (var i = 0;
                          i < math.min(4, summary.recentItems.length);
                          i++)
                        _TimelineInspectionRow(
                          record: summary.recentItems[i],
                          isLast:
                              i == math.min(4, summary.recentItems.length) - 1,
                          showDetailPill: i != 1,
                          detailLabel: strings.isEn ? 'Details' : 'Detail',
                          onTap: onViewAllHistory,
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroPatuhBentoCard extends StatelessWidget {
  final String label;
  final int count;
  final int percent;
  final LinearGradient gradient;
  final VoidCallback onTap;

  const _HeroPatuhBentoCard({
    required this.label,
    required this.count,
    required this.percent,
    required this.gradient,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: gradient,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: gradient.colors.last.withValues(alpha: 0.34),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            children: [
              // Watermark icon di sudut kanan bawah
              Positioned(
                right: -12,
                bottom: -14,
                child: Icon(
                  LucideIcons.hardHat,
                  size: 76,
                  color: Colors.white.withValues(alpha: 0.14),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: const Icon(
                        LucideIcons.circleCheck,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.92),
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          '$count',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            height: 1.0,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '$percent%',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PelanggaranBentoCard extends StatelessWidget {
  final String label;
  final int count;
  final int percent;
  final VoidCallback onTap;

  const _PelanggaranBentoCard({
    required this.label,
    required this.count,
    required this.percent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final danger = isDark ? AppColors.violationDark : AppColors.violation;
    final dangerBg =
        isDark ? AppColors.violationSoftDark : AppColors.violationSoftLight;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          children: [
            Positioned(
              right: -12,
              bottom: -14,
              child: Icon(
                LucideIcons.triangleAlert,
                size: 76,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.06),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: dangerBg,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      LucideIcons.triangleAlert,
                      color: danger,
                      size: 18,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.lightTextSecondary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        '$count',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          height: 1.0,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: dangerBg,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '$percent%',
                          style: TextStyle(
                            color: danger,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimelineInspectionRow extends StatelessWidget {
  final DetectionRecord record;
  final bool isLast;
  final bool showDetailPill;
  final String detailLabel;
  final VoidCallback onTap;

  const _TimelineInspectionRow({
    required this.record,
    required this.isLast,
    required this.showDetailPill,
    required this.detailLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isViol = record.isViolation;
    final statusColor = isViol
        ? (isDark ? AppColors.violationDark : AppColors.violation)
        : (isDark ? AppColors.compliantDark : AppColors.compliant);
    final statusBg = isViol
        ? (isDark ? AppColors.violationSoftDark : AppColors.violationSoftLight)
        : (isDark ? AppColors.compliantSoftDark : AppColors.compliantSoftLight);
    final timeStr = record.createdAt != null
        ? DateFormat('d MMM, HH:mm').format(record.createdAt!.toLocal())
        : '-';

    return InkWell(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          border: isLast
              ? null
              : Border(bottom: BorderSide(color: theme.colorScheme.outline)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            SizedBox(
              width: 36,
              child: Column(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: statusBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      isViol
                          ? LucideIcons.triangleAlert
                          : LucideIcons.circleCheck,
                      color: statusColor,
                      size: 17,
                    ),
                  ),
                  if (!isLast)
                    Container(
                      margin: const EdgeInsets.only(top: 3),
                      width: 1.5,
                      height: 8,
                      color: theme.colorScheme.outline,
                    ),
                ],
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
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$timeStr${record.location.isNotEmpty ? ' • ${record.location}' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.lightTextSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (showDetailPill)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: theme.colorScheme.primary.withValues(alpha: 0.28),
                  ),
                ),
                child: Text(
                  detailLabel,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.primary,
                  ),
                ),
              )
            else
              Icon(
                LucideIcons.chevronRight,
                size: 16,
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary,
              ),
          ],
        ),
      ),
    );
  }
}
