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
import '../widgets/brand_logos.dart';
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
    } catch (_) {}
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
              _ => 'Min. 8',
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
                          const SizedBox(width: 8),
                          Text(
                            strengthLabel,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: strength > 0 ? strengthColor : Colors.grey,
                            ),
                          ),
                        ],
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
                                        : 'Kata sandi manual berhasil diaktifkan.',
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
                width: 92,
                height: 92,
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
              'Aplikasi lapangan AI YOLOv11 terintegrasi dengan Bot Telegram @DeteksiPelanggaran_bot untuk mendokumentasikan pemeriksaan pengendara secara cepat, akurat, dan rapi.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 14),
            const Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                _AboutBrandChip(
                  icon: TelegramBrandLogo(size: 14),
                  label: 'Telegram Bot',
                ),
                _AboutBrandChip(
                  icon: YouTubeBrandLogo(size: 16),
                  label: 'Musik YouTube',
                ),
              ],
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
    final mutedBg = isDark
        ? Colors.white.withValues(alpha: 0.065)
        : palette.surfaceMutedLight;

    return Scaffold(
      appBar: AppBar(title: Text(strings.profileTitle)),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => auth.refreshProfile(),
          child: ListView(
            physics: AppTheme.platformScrollPhysics,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 118),
            children: [
              // 1. Hero Card Petugas (1:1 template HTML: radius 26 + orbs + Meta Verified)
              Container(
                decoration: BoxDecoration(
                  gradient: isDark
                      ? palette.heroDarkGradient
                      : palette.heroLightGradient,
                  borderRadius: BorderRadius.circular(26),
                  boxShadow: [
                    BoxShadow(
                      color: palette.heroLightColors[1].withValues(alpha: 0.42),
                      blurRadius: 28,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  children: [
                    Positioned(
                      top: -42,
                      right: -42,
                      child: Container(
                        width: 136,
                        height: 136,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.10),
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: -36,
                      left: -36,
                      child: Container(
                        width: 108,
                        height: 108,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.06),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(3.5),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white.withValues(alpha: 0.24),
                            ),
                            child: UserAvatar(
                              name: user?.name ?? 'Petugas',
                              avatarUrl: user?.avatarUrl ?? '',
                              radius: 38,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Flexible(
                                child: Text(
                                  user?.name ?? 'Petugas Lapangan',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              const MetaVerifiedBadge(size: 17),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${user?.role ?? 'Petugas Lapangan'} • ${user?.email ?? '-'}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: Colors.white.withValues(alpha: 0.85),
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            alignment: WrapAlignment.center,
                            children: [
                              if ((user?.role ?? '').toLowerCase() ==
                                  'administrator')
                                const _HeroBadgeChip(
                                  label: 'Administrator',
                                  trailing: MetaVerifiedBadge(size: 13),
                                ),
                              if (user?.isGoogleLinked == true)
                                _HeroBadgeChip(
                                  label: user?.hasPassword == true
                                      ? 'Google + Sandi'
                                      : 'Google Terhubung',
                                  trailing: const Icon(
                                    LucideIcons.badgeCheck,
                                    size: 14,
                                    color: Color(0xFF6EE7B7),
                                  ),
                                ),
                              _HeroBadgeChip(
                                leading: const TelegramBrandLogo(size: 14),
                                label: isTgLinked
                                    ? (tgHandle.isNotEmpty
                                        ? 'Telegram Terverifikasi • @$tgHandle'
                                        : 'Telegram Terverifikasi')
                                    : 'Telegram Belum Tertaut',
                                trailing: isTgLinked
                                    ? const Icon(
                                        LucideIcons.badgeCheck,
                                        size: 14,
                                        color: Color(0xFF6EE7B7),
                                      )
                                    : null,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // 2. Menu Group 1 (Lihat Profil, Ubah Profil, Ubah Kata Sandi, Hubungkan Telegram)
              Card(
                child: Column(
                  children: [
                    _ProfileMenuRow(
                      iconBox: _IconBadge(
                        bg: mutedBg,
                        child: Icon(
                          LucideIcons.idCard,
                          size: 18,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      title: strings.viewProfile,
                      subtitle: strings.isEn
                          ? 'Officer identity & inspection summary'
                          : 'Identitas petugas dan ringkasan tugas',
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const ViewProfileScreen(),
                          ),
                        );
                      },
                    ),
                    const Divider(indent: 16, endIndent: 16),
                    _ProfileMenuRow(
                      iconBox: _IconBadge(
                        bg: mutedBg,
                        child: Icon(
                          LucideIcons.pencil,
                          size: 17,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      title: strings.editProfile,
                      subtitle: strings.isEn
                          ? 'Change photo and update details'
                          : 'Ganti foto profil dan perbarui data diri',
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const EditProfileScreen(),
                          ),
                        );
                      },
                    ),
                    const Divider(indent: 16, endIndent: 16),
                    _ProfileMenuRow(
                      iconBox: _IconBadge(
                        bg: theme.colorScheme.primary.withValues(alpha: 0.14),
                        child: Icon(
                          LucideIcons.keyRound,
                          size: 17,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      title: user?.hasPassword == true
                          ? strings.changePassword
                          : strings.setManualPassword,
                      subtitle: user?.hasPassword == true
                          ? (strings.isEn
                              ? 'Sign in manually with a password'
                              : 'Akun dapat masuk dengan kata sandi manual')
                          : 'Aktifkan login manual untuk akun Google Anda',
                      onTap: () => _showSetPasswordDialog(context),
                    ),
                    const Divider(indent: 16, endIndent: 16),
                    _ProfileMenuRow(
                      iconBox: _IconBadge(
                        bg: const Color(0xFF229ED9).withValues(alpha: 0.14),
                        child: const TelegramBrandLogo(size: 22),
                      ),
                      title: isTgLinked
                          ? 'Telegram Terverifikasi'
                          : (strings.isEn
                              ? 'Connect Telegram'
                              : 'Hubungkan Telegram'),
                      subtitle: isTgLinked
                          ? (tgHandle.isNotEmpty
                              ? 'Terhubung dengan @$tgHandle • Ketuk untuk kelola'
                              : 'Akun terhubung & sinkron dengan bot • Ketuk untuk putuskan')
                          : 'Tautkan 1-klik atau kode 6 digit untuk @DeteksiPelanggaran_bot',
                      trailing: isTgLinked
                          ? Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.compliant.withValues(alpha: 0.16),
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
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.compliant,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : null,
                      onTap: () => isTgLinked
                          ? _confirmUnlinkTelegram(context)
                          : _showLinkTelegramDialog(context),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // 3. Menu Group 2 (Ubah Tema + 3x2 Swatch Grid + Animasi + Bahasa ID/EN + Tentang)
              Card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Baris Ubah Tema + Animated Sun/Moon Pill Switch
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                      child: Row(
                        children: [
                          _IconBadge(
                            bg: themeProvider.isDarkMode
                                ? theme.colorScheme.primary
                                    .withValues(alpha: 0.15)
                                : AppColors.warningSoftLight,
                            child: Icon(
                              themeProvider.isDarkMode
                                  ? LucideIcons.moon
                                  : LucideIcons.sun,
                              size: 18,
                              color: themeProvider.isDarkMode
                                  ? theme.colorScheme.primary
                                  : AppColors.warning,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  strings.isEn ? 'Change Theme' : 'Ubah Tema',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  '${palette.shortTitle} • ${palette.shortSub}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: isDark
                                        ? AppColors.darkTextSecondary
                                        : AppColors.lightTextSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          _AnimatedThemePillSwitch(
                            isDark: themeProvider.isDarkMode,
                            onChanged: (v) => themeProvider.toggleDarkMode(v),
                          ),
                        ],
                      ),
                    ),

                    // 3x2 Grid 6 Pilihan Warna Elegan (.inapp-preset-card)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Divider(height: 1),
                          const SizedBox(height: 10),
                          Text(
                            strings.isEn ? 'COLOR THEME' : 'PILIHAN WARNA',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                              color: isDark
                                  ? AppColors.darkTextSecondary
                                  : AppColors.lightTextSecondary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: AppTheme.presets.length,
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              mainAxisSpacing: 8,
                              crossAxisSpacing: 8,
                              mainAxisExtent: 68,
                            ),
                            itemBuilder: (context, idx) {
                              final item = AppTheme.presets[idx];
                              final selected =
                                  themeProvider.preset == item.preset;
                              return InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () =>
                                    themeProvider.setPreset(item.preset),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? theme.colorScheme.surface
                                        : mutedBg,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: selected
                                          ? theme.colorScheme.primary
                                          : theme.colorScheme.outline,
                                      width: selected ? 1.6 : 1,
                                    ),
                                    boxShadow: selected
                                        ? [
                                            BoxShadow(
                                              color: theme.colorScheme.primary
                                                  .withValues(alpha: 0.18),
                                              spreadRadius: 2,
                                            ),
                                          ]
                                        : null,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Container(
                                        height: 9,
                                        width: double.infinity,
                                        decoration: BoxDecoration(
                                          gradient: item.swatchGradient,
                                          borderRadius:
                                              BorderRadius.circular(99),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        item.shortTitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          height: 1.1,
                                        ),
                                      ),
                                      Text(
                                        item.shortSub,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 8.8,
                                          height: 1.2,
                                          color: isDark
                                              ? AppColors.darkTextSecondary
                                              : AppColors.lightTextSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 12),
                          Text(
                            strings.isEn
                                ? 'THEME TRANSITION ANIMATION'
                                : 'ANIMASI SAPUAN TEMA',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                              color: isDark
                                  ? AppColors.darkTextSecondary
                                  : AppColors.lightTextSecondary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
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
                        ],
                      ),
                    ),
                    const Divider(indent: 16, endIndent: 16),

                    // Bahasa Aplikasi (Segmented 2-kolom Indonesia / English + Bendera)
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              _IconBadge(
                                bg: theme.colorScheme.primary
                                    .withValues(alpha: 0.14),
                                child: Icon(
                                  LucideIcons.globe,
                                  size: 18,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      strings.isEn
                                          ? 'App Language'
                                          : 'Bahasa Aplikasi',
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      strings.isEn
                                          ? 'English (EN)'
                                          : 'Bahasa Indonesia (ID)',
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: isDark
                                            ? AppColors.darkTextSecondary
                                            : AppColors.lightTextSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: mutedBg,
                              borderRadius: BorderRadius.circular(14),
                              border:
                                  Border.all(color: theme.colorScheme.outline),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: _LangSegmentBtn(
                                    label: 'Indonesia',
                                    isEnglishFlag: false,
                                    selected:
                                        (localeProvider?.localeCode ?? 'id') !=
                                            'en',
                                    onTap: () =>
                                        localeProvider?.setLocale('id'),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: _LangSegmentBtn(
                                    label: 'English',
                                    isEnglishFlag: true,
                                    selected:
                                        (localeProvider?.localeCode ?? 'id') ==
                                            'en',
                                    onTap: () =>
                                        localeProvider?.setLocale('en'),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(indent: 16, endIndent: 16),

                    // Bantuan & Tentang Aplikasi
                    _ProfileMenuRow(
                      iconBox: _IconBadge(
                        bg: mutedBg,
                        child: Icon(
                          LucideIcons.info,
                          size: 18,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      title: strings.aboutApp,
                      subtitle: 'MotoCheck • $_versionLabel',
                      onTap: () => _showAboutDialog(context),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // 4. Keluar Akun (standalone card dengan soft red icon box)
              Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(22),
                  onTap: () => _confirmLogout(context),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        _IconBadge(
                          bg: isDark
                              ? AppColors.violationSoftDark
                              : AppColors.violationSoftLight,
                          child: Icon(
                            LucideIcons.logOut,
                            size: 18,
                            color: isDark
                                ? AppColors.violationDark
                                : AppColors.violation,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          strings.logout,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: isDark
                                ? AppColors.violationDark
                                : AppColors.violation,
                          ),
                        ),
                      ],
                    ),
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

class _IconBadge extends StatelessWidget {
  final Color bg;
  final Widget child;

  const _IconBadge({required this.bg, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Center(child: child),
    );
  }
}

class _ProfileMenuRow extends StatelessWidget {
  final Widget iconBox;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback onTap;

  const _ProfileMenuRow({
    required this.iconBox,
    required this.title,
    required this.subtitle,
    this.trailing,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            iconBox,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 2,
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
            trailing ??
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

class _AnimatedThemePillSwitch extends StatelessWidget {
  final bool isDark;
  final ValueChanged<bool> onChanged;

  const _AnimatedThemePillSwitch({
    required this.isDark,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => onChanged(!isDark),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 280),
        width: 52,
        height: 30,
        padding: const EdgeInsets.all(2.5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(99),
          gradient: isDark
              ? const LinearGradient(
                  colors: [Color(0xFF059669), Color(0xFF0D9488)],
                )
              : null,
          color: isDark ? null : const Color(0xFFE2E8F0),
          border: isDark
              ? null
              : Border.all(color: Colors.black.withValues(alpha: 0.1)),
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 300),
          curve: const Cubic(0.34, 1.45, 0.64, 1.0),
          alignment: isDark ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.2),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Icon(
              isDark ? LucideIcons.moon : LucideIcons.sun,
              size: 13,
              color: isDark ? const Color(0xFF059669) : const Color(0xFFD97706),
            ),
          ),
        ),
      ),
    );
  }
}

class _LangSegmentBtn extends StatelessWidget {
  final String label;
  final bool isEnglishFlag;
  final bool selected;
  final VoidCallback onTap;

  const _LangSegmentBtn({
    required this.label,
    required this.isEnglishFlag,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
        decoration: BoxDecoration(
          color: selected ? theme.colorScheme.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: selected
              ? Border.all(color: theme.colorScheme.outline)
              : null,
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            LanguageFlagIcon(isEnglish: isEnglishFlag),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ),
          ],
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
      label: Text(label, style: const TextStyle(fontSize: 11.5)),
      onSelected: (_) => onTap(),
    );
  }
}

class _AboutBrandChip extends StatelessWidget {
  final Widget icon;
  final String label;

  const _AboutBrandChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: theme.colorScheme.outline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          icon,
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
          ),
        ],
      ),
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
      title: const Row(
        children: [
          TelegramBrandLogo(size: 26),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Hubungkan & Verifikasi Telegram',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('Tautkan ke @${widget.botUsername}:')),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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
                  .withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(16),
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
            'Cara cepat 1-klik: salin tautan verifikasi lalu buka di Telegram dan tekan Start, atau kirim:\n$commandText',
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
  final Widget? leading;
  final Widget? trailing;

  const _HeroBadgeChip({
    required this.label,
    this.leading,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 5),
            trailing!,
          ],
        ],
      ),
    );
  }
}
