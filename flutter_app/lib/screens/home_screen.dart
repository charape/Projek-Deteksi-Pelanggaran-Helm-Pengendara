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
import '../widgets/compliance_trend_chart.dart';
import '../widgets/malang_weather_card.dart';
import '../widgets/skeleton_card.dart';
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

    final greeting = strings.greetingForHour(DateTime.now().hour);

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
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
            children: [
              // Header Sapaan Dinamis + Badge Verifikasi Meta + MotoCheck Logo
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.asset(
                      'assets/icons/motocheck_logo.png',
                      width: 42,
                      height: 42,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                '$greeting, ${user?.firstName ?? 'Petugas'}',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 5),
                            // Badge Verifikasi Meta
                            const Icon(
                              LucideIcons.badgeCheck,
                              size: 18,
                              color: Color(0xFF1D9BF0),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Icon(
                              LucideIcons.mapPin,
                              size: 14,
                              color: isDark
                                  ? AppColors.darkTextSecondary
                                  : AppColors.lightTextSecondary,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                (user?.location.trim().isNotEmpty ?? false)
                                    ? user!.location
                                    : 'Malang, Jawa Timur',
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
                  const SizedBox(width: 10),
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
                      message: strings.viewProfile,
                      child: UserAvatar(
                        name: user?.name ?? 'Petugas',
                        avatarUrl: user?.avatarUrl ?? '',
                        radius: 22,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Widget Cuaca Malang (Expandable Prakiraan Per Jam)
              const MalangWeatherCard(),
              const SizedBox(height: 14),

              // Hero Ringkasan Hari Ini (Gradien Preset Aktif)
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 400),
                curve: Curves.easeOutCubic,
                builder: (context, value, child) => Opacity(
                  opacity: value,
                  child: Transform.translate(
                    offset: Offset(0, 10 * (1 - value)),
                    child: child,
                  ),
                ),
                child: Container(
                  decoration: BoxDecoration(
                    gradient: isDark
                        ? palette.heroDarkGradient
                        : palette.heroLightGradient,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: palette.accentLight
                            .withValues(alpha: isDark ? 0.28 : 0.22),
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
                        children: [
                          Expanded(
                            child: Text(
                              strings.todaySummary,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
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
                              label: strings.totalChecked,
                              value: summary.todayTotal,
                              color: Colors.white,
                              onDarkGradient: true,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _StatMetricTile(
                              label: strings.compliant,
                              value: summary.todayCompliant,
                              color: const Color(0xFF6EE7B7),
                              onDarkGradient: true,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _StatMetricTile(
                              label: strings.violations,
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
              ),
              const SizedBox(height: 14),

              // 2×2 Bento Grid (Kartu Patuh, Kartu Pelanggaran + Grafik Tren Beranimasi)
              Row(
                children: [
                  Expanded(
                    child: _BentoKpiCard(
                      title: strings.compliant,
                      value: summary.compliantCount,
                      subtitle: '+${summary.todayCompliant} hari ini',
                      icon: LucideIcons.shieldCheck,
                      color: AppColors.compliant,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _BentoKpiCard(
                      title: strings.violations,
                      value: summary.violationCount,
                      subtitle: '+${summary.todayViolation} hari ini',
                      icon: LucideIcons.octagonAlert,
                      color: AppColors.violation,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ComplianceTrendChart(
                recentItems: summary.recentItems,
                todayCompliant: summary.todayCompliant,
                todayViolation: summary.todayViolation,
                title: strings.trendChartTitle,
                compliantLabel: strings.compliant,
                violationLabel: strings.violations,
              ),
              const SizedBox(height: 14),

              // Strip Cepat Bot Telegram (@DeteksiPelanggaran_bot)
              Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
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
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: const Color(0xFF2AABEE).withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            LucideIcons.send,
                            color: Color(0xFF2AABEE),
                            size: 19,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      strings.telegramBotStripTitle,
                                      style: theme.textTheme.labelLarge?.copyWith(
                                        fontWeight: FontWeight.w800,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (user?.telegramLinked == true) ...[
                                    const SizedBox(width: 4),
                                    const Icon(
                                      LucideIcons.badgeCheck,
                                      size: 15,
                                      color: AppColors.compliant,
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                strings.telegramBotStripSub,
                                style: theme.textTheme.labelSmall?.copyWith(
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
                        const Icon(LucideIcons.copy, size: 17),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Kartu Aksi Cepat
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        strings.quickActions,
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
                          label: Text(strings.takePhoto),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: onQuickGallery,
                          icon: const Icon(LucideIcons.images),
                          label: Text(strings.pickGallery),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Timeline Pemeriksaan Terbaru
              Row(
                children: [
                  Expanded(
                    child: Text(
                      strings.recentInspections,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: onViewAllHistory,
                    child: Text(strings.viewAll),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (detection.isLoadingSummary && summary.recentItems.isEmpty)
                const SkeletonCardList(count: 3, cardHeight: 74)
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 28,
                    ),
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

class _BentoKpiCard extends StatelessWidget {
  final String title;
  final int value;
  final String subtitle;
  final IconData icon;
  final Color color;

  const _BentoKpiCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: isDark ? 0.2 : 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: color, size: 18),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '$value',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              title,
              style: theme.textTheme.bodySmall?.copyWith(
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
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
