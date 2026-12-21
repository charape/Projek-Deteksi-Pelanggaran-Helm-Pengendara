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

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Segarkan otomatis saat pengguna kembali dari aplikasi Telegram agar badge ✅ langsung tampil
    if (state == AppLifecycleState.resumed && mounted) {
      context.read<AuthProvider>().refreshProfile();
    }
  }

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

  Future<void> _confirmUnlinkTelegram(BuildContext context) async {
    final token = context.read<AuthProvider>().accessToken;
    if (token == null || token.isEmpty) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Putuskan Tautan Telegram?'),
        content: const Text(
          'Bot Telegram tidak akan lagi mengakses riwayat dan profil Anda sampai ditautkan kembali.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.violation),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Putuskan'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    try {
      await ProfileService().unlinkTelegram(token);
      if (!context.mounted) return;
      await context.read<AuthProvider>().refreshProfile();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tautan Telegram berhasil diputuskan.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal memutuskan tautan: $e'),
          backgroundColor: AppColors.violation,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _showLinkTelegramDialog(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    final token = auth.accessToken;
    if (token == null || token.isEmpty) return;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final details = await ProfileService().generateTelegramLinkDetails(token);
      if (!context.mounted) return;
      Navigator.of(context).pop();

      final code = details['code'] ?? '';
      final botUsername = details['bot_username'] ?? 'DeteksiPelanggaran_bot';
      final deepLink = details['deep_link_url'] ?? 'https://t.me/$botUsername?start=$code';
      final commandText = '/hubungkan $code';

      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Hubungkan & Verifikasi Telegram'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Tautkan akun Anda ke @$botUsername (kode berlaku 5 menit):',
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                decoration: BoxDecoration(
                  color: Theme.of(ctx).colorScheme.primaryContainer.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: SelectableText(
                  code,
                  textAlign: TextAlign.center,
                  style: Theme.of(ctx).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: 5,
                      ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Cara cepat 1-klik: salin tautan verifikasi di bawah lalu buka di Telegram dan tekan Start, atau kirim:\n$commandText',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              SelectableText(
                deepLink,
                style: Theme.of(ctx).textTheme.labelSmall?.copyWith(
                      color: Theme.of(ctx).colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: deepLink));
                if (!ctx.mounted) return;
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(
                    content: Text('Tautan 1-klik Telegram berhasil disalin.'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              },
              child: const Text('Salin Tautan'),
            ),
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
              child: const Text('Salin Kode'),
            ),
            FilledButton(
              onPressed: () async {
                Navigator.of(ctx).pop();
                await auth.refreshProfile();
              },
              child: const Text('Cek Status ✅'),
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

  void _showSetPasswordDialog(BuildContext context) {
    final auth = context.read<AuthProvider>();
    final hasPassword = auth.user?.hasPassword == true;
    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool submitting = false;
    bool obscureNew = true;
    String? dialogError;

    showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: Text(hasPassword ? 'Ubah Kata Sandi' : 'Atur Kata Sandi Manual'),
              content: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasPassword
                          ? 'Masukkan kata sandi saat ini dan kata sandi baru (minimal 8 karakter).'
                          : 'Buat kata sandi manual agar akun Google Anda juga bisa masuk menggunakan email dan kata sandi.',
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
                    if (dialogError != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        dialogError!,
                        style: const TextStyle(
                          color: AppColors.violation,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    if (hasPassword) ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: currentCtrl,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Kata Sandi Saat Ini',
                          prefixIcon: Icon(LucideIcons.lockKeyhole),
                        ),
                        validator: (v) =>
                            (v ?? '').isEmpty ? 'Wajib diisi' : null,
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: newCtrl,
                      obscureText: obscureNew,
                      decoration: InputDecoration(
                        labelText: 'Kata Sandi Baru',
                        hintText: 'Minimal 8 karakter',
                        prefixIcon: const Icon(LucideIcons.lock),
                        suffixIcon: IconButton(
                          onPressed: () =>
                              setDialogState(() => obscureNew = !obscureNew),
                          icon: Icon(
                            obscureNew ? LucideIcons.eye : LucideIcons.eyeOff,
                          ),
                        ),
                      ),
                      validator: (v) => (v ?? '').length < 8
                          ? 'Minimal 8 karakter'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: confirmCtrl,
                      obscureText: obscureNew,
                      decoration: const InputDecoration(
                        labelText: 'Konfirmasi Kata Sandi',
                        prefixIcon: Icon(LucideIcons.checkCheck),
                      ),
                      validator: (v) => v != newCtrl.text
                          ? 'Konfirmasi kata sandi tidak cocok'
                          : null,
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: submitting ? null : () => Navigator.of(ctx).pop(),
                  child: const Text('Batal'),
                ),
                FilledButton(
                  onPressed: submitting
                      ? null
                      : () async {
                          if (!(formKey.currentState?.validate() ?? false)) return;
                          setDialogState(() {
                            submitting = true;
                            dialogError = null;
                          });
                          final ok = await auth.setPassword(
                            newPassword: newCtrl.text,
                            currentPassword: hasPassword ? currentCtrl.text : null,
                          );
                          if (!ctx.mounted) return;
                          if (ok) {
                            Navigator.of(ctx).pop();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    hasPassword
                                        ? 'Kata sandi berhasil diperbarui.'
                                        : 'Kata sandi manual berhasil diaktifkan. Anda sekarang bisa masuk dengan email & kata sandi.',
                                  ),
                                  backgroundColor: AppColors.compliant,
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            }
                          } else {
                            setDialogState(() {
                              submitting = false;
                              dialogError = auth.errorMessage ?? 'Gagal menyimpan kata sandi.';
                            });
                          }
                        },
                  child: submitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Simpan'),
                ),
              ],
            );
          },
        );
      },
    );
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
              'CekHelm — Analisis Kepatuhan Helm, Plat Nomor & Spion',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            SizedBox(height: 8),
            Text('Versi 1.0.0'),
            SizedBox(height: 10),
            Text(
              'Aplikasi lapangan terintegrasi dengan Bot Telegram CekHelm untuk mendokumentasikan pemeriksaan pengendara secara cepat, akurat, dan rapi.',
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
    final isTgLinked = user?.telegramLinked == true;
    final tgHandle = (user?.telegramUsername ?? '').trim();

    return Scaffold(
      appBar: AppBar(title: const Text('Profil')),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => auth.refreshProfile(),
          child: ListView(
            physics: AppTheme.platformScrollPhysics,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 104),
            children: [
              // Kartu Header Profil Elegan
              Container(
                decoration: BoxDecoration(
                  gradient: isDark
                      ? AppColors.heroDarkGradient
                      : AppColors.heroLightGradient,
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.navy.withValues(alpha: isDark ? 0.35 : 0.18),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                padding: const EdgeInsets.all(22),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.45),
                          width: 2,
                        ),
                      ),
                      child: UserAvatar(
                        name: user?.name ?? 'Petugas',
                        avatarUrl: user?.avatarUrl ?? '',
                        radius: 40,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      user?.name ?? 'Petugas Lapangan',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${user?.role ?? 'Petugas Lapangan'} • ${user?.email ?? '-'}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Colors.white.withValues(alpha: 0.82),
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      alignment: WrapAlignment.center,
                      children: [
                        if ((user?.role ?? '').toLowerCase() == 'administrator')
                          _HeroBadgeChip(
                            label: 'Administrator ✅',
                            bgColor: AppColors.primaryBlue.withValues(alpha: 0.35),
                          ),
                        if (user?.isGoogleLinked == true)
                          _HeroBadgeChip(
                            label: user?.hasPassword == true
                                ? 'Google + Sandi ✅'
                                : 'Google Terhubung ✅',
                            bgColor: Colors.white.withValues(alpha: 0.16),
                          ),
                        _HeroBadgeChip(
                          label: isTgLinked
                              ? (tgHandle.isNotEmpty
                                  ? 'Telegram ✅ @$tgHandle'
                                  : 'Telegram ✅ Terverifikasi')
                              : 'Telegram Belum Tertaut',
                          bgColor: isTgLinked
                              ? AppColors.compliant.withValues(alpha: 0.28)
                              : Colors.white.withValues(alpha: 0.14),
                        ),
                      ],
                    ),
                  ],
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
                      leading: Icon(
                        LucideIcons.keyRound,
                        color: user?.hasPassword == true
                            ? AppColors.compliant
                            : AppColors.warning,
                      ),
                      title: Text(
                        user?.hasPassword == true
                            ? 'Ubah Kata Sandi'
                            : 'Atur Kata Sandi Manual',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        user?.hasPassword == true
                            ? 'Akun dapat masuk dengan kata sandi manual'
                            : 'Aktifkan login manual untuk akun Google Anda',
                      ),
                      trailing: const Icon(LucideIcons.chevronRight),
                      onTap: () => _showSetPasswordDialog(context),
                    ),
                    const Divider(indent: 16, endIndent: 16),
                    ListTile(
                      minVerticalPadding: 14,
                      leading: Icon(
                        LucideIcons.send,
                        color: isTgLinked ? AppColors.compliant : null,
                      ),
                      title: Row(
                        children: [
                          Flexible(
                            child: Text(
                              isTgLinked
                                  ? 'Telegram Terverifikasi ✅'
                                  : 'Hubungkan Telegram',
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                      subtitle: Text(
                        isTgLinked
                            ? (tgHandle.isNotEmpty
                                ? 'Terhubung dengan @$tgHandle • Ketuk untuk kelola'
                                : 'Akun terhubung & sinkron dengan bot • Ketuk untuk putuskan')
                            : 'Tautkan 1-klik atau kode 6 digit untuk @DeteksiPelanggaran_bot',
                      ),
                      trailing: isTgLinked
                          ? Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.compliant.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: const Text(
                                '✅ Aktif',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.compliant,
                                ),
                              ),
                            )
                          : const Icon(LucideIcons.chevronRight),
                      onTap: () => isTgLinked
                          ? _confirmUnlinkTelegram(context)
                          : _showLinkTelegramDialog(context),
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
                        themeProvider.isDarkMode
                            ? 'Mode Malam Elegan (Midnight Indigo)'
                            : 'Mode Cerah Elegan (Porcelain)',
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
      ),
    );
  }
}

class _HeroBadgeChip extends StatelessWidget {
  final String label;
  final Color bgColor;

  const _HeroBadgeChip({required this.label, required this.bgColor});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
