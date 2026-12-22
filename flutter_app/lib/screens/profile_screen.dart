import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../providers/auth_provider.dart';
import '../providers/detection_provider.dart';
import '../providers/locale_provider.dart';
import '../providers/theme_provider.dart';
import '../services/profile_service.dart';
import '../widgets/user_avatar.dart';
import 'edit_profile_screen.dart';
import 'login_screen.dart';
import 'view_profile_screen.dart';

/// Evaluasi skor kekuatan kata sandi (0..4) untuk indikator visual real-time.
int evaluatePasswordStrength(String password) {
  if (password.isEmpty) return 0;
  var score = 0;
  if (password.length >= 8) score++;
  if (password.length >= 12) score++;
  if (RegExp(r'[A-Z]').hasMatch(password) && RegExp(r'[a-z]').hasMatch(password)) {
    score++;
  }
  if (RegExp(r'[0-9]').hasMatch(password) ||
      RegExp(r'[^A-Za-z0-9]').hasMatch(password)) {
    score++;
  }
  return score.clamp(1, 4);
}

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with WidgetsBindingObserver {
  String _appVersion = '';

  String get _versionLabel =>
      _appVersion.isNotEmpty ? 'Versi $_appVersion' : 'Versi 1.0.1';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadAppVersion();
  }

  Future<void> _loadAppVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted || info.version.trim().isEmpty) return;
      setState(() => _appVersion = info.version.trim());
    } catch (_) {
      // Aman saat dijalankan di environment test tanpa platform channel.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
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
      final deepLink =
          details['deep_link_url'] ?? 'https://t.me/$botUsername?start=$code';

      await showDialog<void>(
        context: context,
        builder: (ctx) => _TelegramOtpCountdownDialog(
          code: code,
          botUsername: botUsername,
          deepLink: deepLink,
          onCheckStatus: () async {
            Navigator.of(ctx).pop();
            await auth.refreshProfile();
          },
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
            final strength = evaluatePasswordStrength(newCtrl.text);
            final strengthColor = switch (strength) {
              1 => AppColors.violation,
              2 => AppColors.warning,
              3 => const Color(0xFF0EA5E9),
              4 => AppColors.compliant,
              _ => Colors.grey,
            };
            final strengthLabel = switch (strength) {
              1 => 'Lemah',
              2 => 'Cukup',
              3 => 'Kuat',
              4 => 'Sangat Kuat',
              _ => 'Belum diisi',
            };

            return AlertDialog(
              title: Text(
                hasPassword ? 'Ubah Kata Sandi' : 'Atur Kata Sandi Manual',
              ),
              content: SingleChildScrollView(
                child: Form(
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
                        onChanged: (_) => setDialogState(() {}),
                        decoration: InputDecoration(
                          labelText: 'Kata Sandi Baru',
                          hintText: 'Minimal 8 karakter',
                          prefixIcon: const Icon(LucideIcons.lock),
                          suffixIcon: IconButton(
                            onPressed: () => setDialogState(
                              () => obscureNew = !obscureNew,
                            ),
                            icon: Icon(
                              obscureNew ? LucideIcons.eye : LucideIcons.eyeOff,
                            ),
                          ),
                        ),
                        validator: (v) => (v ?? '').length < 8
                            ? 'Minimal 8 karakter'
                            : null,
                      ),
                      const SizedBox(height: 10),
                      // Indikator Kekuatan Kata Sandi (4 segmen)
                      Row(
                        children: [
                          for (var i = 1; i <= 4; i++)
                            Expanded(
                              child: Container(
                                height: 5,
                                margin: EdgeInsets.only(right: i < 4 ? 5 : 0),
                                decoration: BoxDecoration(
                                  color: i <= strength
                                      ? strengthColor
                                      : Colors.grey.withValues(alpha: 0.25),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        'Kekuatan Sandi: $strengthLabel',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: strength > 0 ? strengthColor : Colors.grey,
                        ),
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
                          if (!(formKey.currentState?.validate() ?? false)) {
                            return;
                          }
                          setDialogState(() {
                            submitting = true;
                            dialogError = null;
                          });
                          final ok = await auth.setPassword(
                            newPassword: newCtrl.text,
                            currentPassword:
                                hasPassword ? currentCtrl.text : null,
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
                              dialogError = auth.errorMessage ??
                                  'Gagal menyimpan kata sandi.';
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
    final versionText = _versionLabel;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tentang Aplikasi'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Image.asset(
                'assets/icons/motocheck_logo.png',
                width: 96,
                height: 96,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'MotoCheck • CekHelm',
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            const SizedBox(height: 4),
            Text(
              'Traffic Safety & Enforcement • $versionText',
              textAlign: TextAlign.center,
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            const Text(
              'Aplikasi lapangan AI YOLOv11 terintegrasi dengan Bot Telegram @DeteksiPelanggaran_bot untuk pencatatan kepatuhan helm, plat nomor TNKB, boncengan, dan spion secara akurat.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          FilledButton(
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
    final strings = AppStrings.of(context);
    LocaleProvider? localeProvider;
    try {
      localeProvider = context.watch<LocaleProvider>();
    } catch (_) {
      localeProvider = null;
    }

    final user = auth.user;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final palette = themeProvider.palette;
    final isTgLinked = user?.telegramLinked == true;
    final tgHandle = (user?.telegramUsername ?? '').trim();

    return Scaffold(
      appBar: AppBar(title: Text(strings.profileTitle)),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => auth.refreshProfile(),
          child: ListView(
            physics: AppTheme.platformScrollPhysics,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 120),
            children: [
              // Kartu Header Profil Elegan mengikuti Preset Tema Aktif
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 420),
                curve: Curves.easeOutCubic,
                builder: (context, value, child) => Opacity(
                  opacity: value,
                  child: Transform.translate(
                    offset: Offset(0, 12 * (1 - value)),
                    child: child,
                  ),
                ),
                child: Container(
                  decoration: BoxDecoration(
                    gradient: isDark
                        ? palette.heroDarkGradient
                        : palette.heroLightGradient,
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [
                      BoxShadow(
                        color: palette.accentLight
                            .withValues(alpha: isDark ? 0.3 : 0.2),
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
                          if ((user?.role ?? '').toLowerCase() ==
                              'administrator')
                            _HeroBadgeChip(
                              label: 'Administrator',
                              icon: LucideIcons.badgeCheck,
                              iconColor: const Color(0xFF6EE7B7),
                              bgColor:
                                  palette.accentLight.withValues(alpha: 0.35),
                            ),
                          if (user?.isGoogleLinked == true)
                            _HeroBadgeChip(
                              label: user?.hasPassword == true
                                  ? 'Google + Sandi'
                                  : 'Google Terhubung',
                              icon: LucideIcons.badgeCheck,
                              iconColor: const Color(0xFF6EE7B7),
                              bgColor: Colors.white.withValues(alpha: 0.16),
                            ),
                          _HeroBadgeChip(
                            label: isTgLinked
                                ? (tgHandle.isNotEmpty
                                    ? 'Telegram Terverifikasi • @$tgHandle'
                                    : 'Telegram Terverifikasi')
                                : 'Telegram Belum Tertaut',
                            icon: isTgLinked ? LucideIcons.badgeCheck : null,
                            iconColor:
                                isTgLinked ? const Color(0xFF6EE7B7) : null,
                            bgColor: isTgLinked
                                ? AppColors.compliant.withValues(alpha: 0.28)
                                : Colors.white.withValues(alpha: 0.14),
                          ),
                        ],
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
                      title: Text(
                        strings.viewProfile,
                        style: const TextStyle(fontWeight: FontWeight.w600),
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
                      title: Text(
                        strings.editProfile,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle:
                          const Text('Ganti foto profil dan perbarui data diri'),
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
                            ? strings.changePassword
                            : strings.setManualPassword,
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
                                  ? 'Telegram Terverifikasi'
                                  : 'Hubungkan Telegram',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                          if (isTgLinked) ...[
                            const SizedBox(width: 6),
                            const Icon(
                              LucideIcons.badgeCheck,
                              size: 16,
                              color: AppColors.compliant,
                            ),
                          ],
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
                                color:
                                    AppColors.compliant.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    LucideIcons.badgeCheck,
                                    size: 14,
                                    color: AppColors.compliant,
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'Aktif',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.compliant,
                                    ),
                                  ),
                                ],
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

              // Pengaturan Tema (Light/Dark + 6 Preset Warna + 3 Animasi Transisi)
              Card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SwitchListTile(
                      secondary: Icon(
                        themeProvider.isDarkMode
                            ? LucideIcons.moon
                            : LucideIcons.sun,
                      ),
                      title: Text(
                        strings.themeSettings,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        '${themeProvider.isDarkMode ? strings.darkMode : strings.lightMode} • ${palette.name}',
                      ),
                      value: themeProvider.isDarkMode,
                      onChanged: (val) => themeProvider.toggleDarkMode(val),
                    ),
                    const Divider(indent: 16, endIndent: 16),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                      child: Text(
                        strings.colorPreset,
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: AppTheme.presets.map((item) {
                          final selected = themeProvider.preset == item.preset;
                          final dotColor =
                              isDark ? item.accentDark : item.accentLight;
                          return ChoiceChip(
                            selected: selected,
                            showCheckmark: false,
                            avatar: Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                color: dotColor,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 1.5,
                                ),
                              ),
                            ),
                            label: Text(
                              item.name,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: selected
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                              ),
                            ),
                            onSelected: (_) =>
                                themeProvider.setPreset(item.preset),
                          );
                        }).toList(),
                      ),
                    ),
                    const Divider(indent: 16, endIndent: 16),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                      child: Text(
                        strings.transitionAnimation,
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _AnimStyleChip(
                            label: 'Diagonal Slash',
                            selected: themeProvider.transitionStyle ==
                                ThemeTransitionStyle.diagonalSlash,
                            onTap: () => themeProvider.setTransitionStyle(
                              ThemeTransitionStyle.diagonalSlash,
                            ),
                          ),
                          _AnimStyleChip(
                            label: 'Radial Wave',
                            selected: themeProvider.transitionStyle ==
                                ThemeTransitionStyle.radialWave,
                            onTap: () => themeProvider.setTransitionStyle(
                              ThemeTransitionStyle.radialWave,
                            ),
                          ),
                          _AnimStyleChip(
                            label: 'Silk Aurora',
                            selected: themeProvider.transitionStyle ==
                                ThemeTransitionStyle.silkAurora,
                            onTap: () => themeProvider.setTransitionStyle(
                              ThemeTransitionStyle.silkAurora,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Pilihan Bahasa (Indonesia / English) & Tentang Aplikasi
              Card(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Row(
                        children: [
                          const Icon(LucideIcons.languages, size: 22),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              strings.languageLabel,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                          SegmentedButton<String>(
                            style: SegmentedButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                            ),
                            segments: const [
                              ButtonSegment(value: 'id', label: Text('ID')),
                              ButtonSegment(value: 'en', label: Text('EN')),
                            ],
                            selected: {localeProvider?.localeCode ?? 'id'},
                            onSelectionChanged: (s) {
                              localeProvider?.setLocale(s.first);
                            },
                          ),
                        ],
                      ),
                    ),
                    const Divider(indent: 16, endIndent: 16),
                    ListTile(
                      minVerticalPadding: 14,
                      leading: const Icon(LucideIcons.info),
                      title: Text(
                        strings.aboutApp,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text('MotoCheck • $_versionLabel'),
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
                  title: Text(
                    strings.logout,
                    style: const TextStyle(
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

class _AnimStyleChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _AnimStyleChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      selected: selected,
      label: Text(label, style: const TextStyle(fontSize: 12)),
      onSelected: (_) => onTap(),
    );
  }
}

class _TelegramOtpCountdownDialog extends StatefulWidget {
  final String code;
  final String botUsername;
  final String deepLink;
  final VoidCallback onCheckStatus;

  const _TelegramOtpCountdownDialog({
    required this.code,
    required this.botUsername,
    required this.deepLink,
    required this.onCheckStatus,
  });

  @override
  State<_TelegramOtpCountdownDialog> createState() =>
      _TelegramOtpCountdownDialogState();
}

class _TelegramOtpCountdownDialogState
    extends State<_TelegramOtpCountdownDialog> {
  static const int _initialSeconds = 300;
  int _remaining = _initialSeconds;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_remaining <= 1) {
        t.cancel();
        setState(() => _remaining = 0);
      } else {
        setState(() => _remaining--);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String get _formattedCountdown {
    final m = (_remaining ~/ 60).toString().padLeft(2, '0');
    final s = (_remaining % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final commandText = '/hubungkan ${widget.code}';
    final expired = _remaining == 0;

    return AlertDialog(
      title: const Text('Hubungkan & Verifikasi Telegram'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Tautkan ke @${widget.botUsername}:',
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: (expired ? AppColors.violation : AppColors.compliant)
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  expired ? 'Kedaluwarsa' : _formattedCountdown,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                    color: expired ? AppColors.violation : AppColors.compliant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
            decoration: BoxDecoration(
              color: Theme.of(context)
                  .colorScheme
                  .primaryContainer
                  .withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(14),
            ),
            child: SelectableText(
              widget.code,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: 5,
                  ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Cara cepat 1-klik: salin tautan verifikasi di bawah lalu buka di Telegram dan tekan Start, atau kirim:\n$commandText',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          SelectableText(
            widget.deepLink,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: widget.deepLink));
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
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
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Perintah /hubungkan berhasil disalin.'),
                behavior: SnackBarBehavior.floating,
              ),
            );
          },
          child: const Text('Salin Kode'),
        ),
        FilledButton.icon(
          onPressed: widget.onCheckStatus,
          icon: const Icon(LucideIcons.badgeCheck, size: 17),
          label: const Text('Cek Status'),
        ),
      ],
    );
  }
}

class _HeroBadgeChip extends StatelessWidget {
  final String label;
  final Color bgColor;
  final IconData? icon;
  final Color? iconColor;

  const _HeroBadgeChip({
    required this.label,
    required this.bgColor,
    this.icon,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (icon != null) ...[
            const SizedBox(width: 5),
            Icon(icon, size: 14, color: iconColor ?? Colors.white),
          ],
        ],
      ),
    );
  }
}
