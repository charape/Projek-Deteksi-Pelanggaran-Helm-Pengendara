import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../providers/auth_provider.dart';
import '../providers/detection_provider.dart';
import '../providers/theme_provider.dart';
import '../services/profile_service.dart';
import '../widgets/user_avatar.dart';
import 'edit_profile_screen.dart';
import 'login_screen.dart';
import 'view_profile_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keluar Akun?'),
        content: const Text(
          'Anda perlu masuk kembali untuk melanjutkan pencatatan pemeriksaan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.violation),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    await context.read<AuthProvider>().logout();
    if (!context.mounted) return;
    context.read<DetectionProvider>().clearStateOnLogout();

    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  Future<void> _showLinkTelegramDialog(BuildContext context) async {
    final token = context.read<AuthProvider>().accessToken;
    if (token == null || token.isEmpty) return;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final code = await ProfileService().generateTelegramLinkCode(token);
      if (!context.mounted) return;
      Navigator.of(context).pop();

      final commandText = '/hubungkan $code';
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Hubungkan Telegram'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Gunakan kode berikut untuk menautkan akun CekHelm ke @DeteksiPelanggaran_bot (berlaku 5 menit):',
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                decoration: BoxDecoration(
                  color: Theme.of(ctx).colorScheme.primaryContainer.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SelectableText(
                  code,
                  textAlign: TextAlign.center,
                  style: Theme.of(ctx).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: 4,
                      ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Kirim perintah berikut di chat bot:\n$commandText',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: commandText));
                if (!ctx.mounted) return;
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(
                    content: Text('Perintah /hubungkan berhasil disalin.'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              },
              child: const Text('Salin Perintah'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Tutup'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal membuat kode Telegram: $e'),
          backgroundColor: AppColors.violation,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _showAboutDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tentang Aplikasi'),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'CekHelm — Pencatatan Kepatuhan Helm & Plat Nomor',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            SizedBox(height: 8),
            Text('Versi 1.0.0'),
            SizedBox(height: 10),
            Text(
              'Aplikasi lapangan untuk membantu petugas mendokumentasikan pemeriksaan penggunaan helm serta pembacaan plat nomor kendaraan secara cepat dan rapi.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final themeProvider = context.watch<ThemeProvider>();
    final user = auth.user;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(title: const Text('Profil')),
      body: SafeArea(
        child: ListView(
          physics: AppTheme.platformScrollPhysics,
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          children: [
            // Kartu Header Profil
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    UserAvatar(
                      name: user?.name ?? 'Petugas',
                      avatarUrl: user?.avatarUrl ?? '',
                      radius: 42,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      user?.name ?? 'Petugas Lapangan',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      user?.role ?? 'Petugas Lapangan',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      user?.email ?? '-',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isDark
                            ? AppColors.darkTextSecondary
                            : AppColors.lightTextSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),

            // Menu Akun
            Card(
              child: Column(
                children: [
                  ListTile(
                    minVerticalPadding: 14,
                    leading: const Icon(LucideIcons.idCard),
                    title: const Text(
                      'Lihat Profil',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text('Identitas petugas dan ringkasan tugas'),
                    trailing: const Icon(LucideIcons.chevronRight),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const ViewProfileScreen(),
                        ),
                      );
                    },
                  ),
                  const Divider(indent: 16, endIndent: 16),
                  ListTile(
                    minVerticalPadding: 14,
                    leading: const Icon(LucideIcons.pencil),
                    title: const Text(
                      'Ubah Profil',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text('Ganti foto profil dan perbarui data diri'),
                    trailing: const Icon(LucideIcons.chevronRight),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const EditProfileScreen(),
                        ),
                      );
                    },
                  ),
                  const Divider(indent: 16, endIndent: 16),
                  ListTile(
                    minVerticalPadding: 14,
                    leading: const Icon(LucideIcons.send),
                    title: const Text(
                      'Hubungkan Telegram',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'Buat kode 6 digit untuk @DeteksiPelanggaran_bot',
                    ),
                    trailing: const Icon(LucideIcons.chevronRight),
                    onTap: () => _showLinkTelegramDialog(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Pengaturan Aplikasi
            Card(
              child: Column(
                children: [
                  SwitchListTile(
                    secondary: Icon(
                      themeProvider.isDarkMode
                          ? LucideIcons.moon
                          : LucideIcons.sun,
                    ),
                    title: const Text(
                      'Tampilan Aplikasi',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      themeProvider.isDarkMode ? 'Mode Gelap' : 'Mode Terang',
                    ),
                    value: themeProvider.isDarkMode,
                    onChanged: (val) => themeProvider.toggleDarkMode(val),
                  ),
                  const Divider(indent: 16, endIndent: 16),
                  ListTile(
                    minVerticalPadding: 14,
                    leading: const Icon(LucideIcons.info),
                    title: const Text(
                      'Bantuan & Tentang Aplikasi',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text('Versi 1.0.0'),
                    trailing: const Icon(LucideIcons.chevronRight),
                    onTap: () => _showAboutDialog(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Keluar Akun
            Card(
              child: ListTile(
                minVerticalPadding: 14,
                leading: const Icon(
                  LucideIcons.logOut,
                  color: AppColors.violation,
                ),
                title: const Text(
                  'Keluar Akun',
                  style: TextStyle(
                    color: AppColors.violation,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onTap: () => _confirmLogout(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
