import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../providers/auth_provider.dart';
import '../widgets/brand_logos.dart';
import '../widgets/user_avatar.dart';
import 'edit_profile_screen.dart';

class ViewProfileScreen extends StatefulWidget {
  const ViewProfileScreen({super.key});

  @override
  State<ViewProfileScreen> createState() => _ViewProfileScreenState();
}

class _ViewProfileScreenState extends State<ViewProfileScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<AuthProvider>().refreshProfile();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final joinedText = user?.createdAt != null
        ? DateFormat('d MMMM yyyy').format(user!.createdAt!.toLocal())
        : '-';

    final accountBadge = user?.isGoogleLinked == true
        ? 'Tertaut Google'
        : (user?.isAppleLinked == true ? 'Tertaut Apple' : 'Akun Terverifikasi');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Lihat Profil'),
        actions: [
          TextButton.icon(
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const EditProfileScreen()),
              );
            },
            icon: const Icon(LucideIcons.pencil, size: 18),
            label: const Text('Ubah Profil'),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          physics: AppTheme.platformScrollPhysics,
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          children: [
            // Kartu Identitas Petugas
            Card(
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                  children: [
                    UserAvatar(
                      name: user?.name ?? 'Petugas',
                      avatarUrl: user?.avatarUrl ?? '',
                      radius: 48,
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            user?.name ?? '-',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        const MetaVerifiedBadge(size: 20),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0088F5)
                            .withValues(alpha: isDark ? 0.16 : 0.10),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: const Color(0xFF0088F5)
                              .withValues(alpha: isDark ? 0.30 : 0.22),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const MetaVerifiedBadge(size: 14),
                          const SizedBox(width: 6),
                          Text(
                            accountBadge,
                            style: TextStyle(
                              color: isDark
                                  ? const Color(0xFF60A5FA)
                                  : const Color(0xFF0070D2),
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Ringkasan Pemeriksaan Petugas
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Ringkasan Pemeriksaan',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _ProfileStatBox(
                            label: 'Total',
                            value: '${user?.totalInspections ?? 0}',
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _ProfileStatBox(
                            label: 'Patuh',
                            value: '${user?.compliantCount ?? 0}',
                            color: AppColors.compliant,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _ProfileStatBox(
                            label: 'Pelanggaran',
                            value: '${user?.violationCount ?? 0}',
                            color: AppColors.violation,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Data Lengkap Petugas (Read-only)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Informasi Petugas',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 14),
                    _InfoFieldRow(
                      icon: LucideIcons.idCard,
                      label: 'NIP / ID Petugas',
                      value: (user?.nip.isNotEmpty ?? false) ? user!.nip : '-',
                    ),
                    const Divider(height: 22),
                    _InfoFieldRow(
                      icon: LucideIcons.mail,
                      label: 'Email',
                      value: user?.email ?? '-',
                    ),
                    const Divider(height: 22),
                    _InfoFieldRow(
                      icon: LucideIcons.phone,
                      label: 'Nomor HP',
                      value: (user?.phone.isNotEmpty ?? false) ? user!.phone : '-',
                    ),
                    const Divider(height: 22),
                    _InfoFieldRow(
                      icon: LucideIcons.briefcase,
                      label: 'Jabatan',
                      value: (user?.role.isNotEmpty ?? false)
                          ? user!.role
                          : 'Petugas Lapangan',
                    ),
                    const Divider(height: 22),
                    _InfoFieldRow(
                      icon: LucideIcons.mapPin,
                      label: 'Lokasi / Pos Tugas',
                      value: (user?.location.isNotEmpty ?? false)
                          ? user!.location
                          : '-',
                    ),
                    const Divider(height: 22),
                    _InfoFieldRow(
                      icon: LucideIcons.calendar,
                      label: 'Tanggal Bergabung',
                      value: joinedText,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const EditProfileScreen()),
                  );
                },
                icon: const Icon(LucideIcons.pencil),
                label: const Text('Ubah Profil'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileStatBox extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _ProfileStatBox({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.14 : 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: color,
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

class _InfoFieldRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoFieldRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          size: 20,
          color: isDark
              ? AppColors.darkTextSecondary
              : AppColors.lightTextSecondary,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.lightTextSecondary,
                    ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
