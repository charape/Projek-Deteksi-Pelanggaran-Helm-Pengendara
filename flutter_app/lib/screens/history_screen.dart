import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../core/constants/api_config.dart';
import '../core/theme/app_theme.dart';
import '../models/detection_model.dart';
import '../providers/auth_provider.dart';
import '../providers/detection_provider.dart';
import '../widgets/tnkb_plate_card.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _reload({String? status, String? search}) async {
    final token = context.read<AuthProvider>().accessToken;
    if (token == null || token.isEmpty) return;
    await context.read<DetectionProvider>().loadHistory(
          token,
          status: status,
          search: search,
        );
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      _reload(search: value);
    });
  }

  Future<bool> _confirmAndDelete(DetectionRecord record) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Riwayat?'),
        content: Text(
          'Catatan pemeriksaan ${record.plateNumber.isNotEmpty ? record.plateNumber : 'ini'} akan dihapus secara permanen.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.violation),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return false;

    final token = context.read<AuthProvider>().accessToken;
    if (token == null) return false;
    final ok = await context.read<DetectionProvider>().deleteRecord(
          token: token,
          recordId: record.id,
        );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ok ? 'Riwayat dihapus.' : 'Gagal menghapus riwayat.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
    return ok;
  }

  Future<void> _showEditPlateDialog(DetectionRecord record) async {
    final plateCtrl = TextEditingController(text: record.plateNumber);
    final token = context.read<AuthProvider>().accessToken;
    if (token == null) return;

    final newPlate = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ubah Plat Nomor'),
        content: TextField(
          controller: plateCtrl,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: 'Nomor Plat',
            hintText: 'Contoh: N 1234 ABC',
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(plateCtrl.text.trim()),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (newPlate == null || !mounted) return;

    final res = await context.read<DetectionProvider>().updatePlateNumber(
          token: token,
          recordId: record.id,
          newPlateNumber: newPlate,
        );
    if (mounted && res != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Plat nomor berhasil diperbarui.'),
          backgroundColor: AppColors.compliant,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _openDetailSheet(DetectionRecord initialRecord) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return Consumer<DetectionProvider>(
          builder: (ctx, detProvider, _) {
            final record = detProvider.history.firstWhere(
              (r) => r.id == initialRecord.id,
              orElse: () => initialRecord,
            );
            final token = ctx.read<AuthProvider>().accessToken;
            final imgUrl = ApiConfig.resolveMediaUrl(record.imageUrl);
            final imgHeaders = (token != null && token.isNotEmpty)
                ? {'Authorization': 'Bearer $token'}
                : null;
            final timeStr = record.createdAt != null
                ? DateFormat('d MMM yyyy, HH:mm').format(record.createdAt!.toLocal())
                : '-';

            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.85,
              maxChildSize: 0.95,
              minChildSize: 0.5,
              builder: (_, scrollController) {
                return ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade400,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Detail Pemeriksaan',
                          style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        IconButton(
                          onPressed: () async {
                            Navigator.of(ctx).pop();
                            await _confirmAndDelete(record);
                          },
                          icon: const Icon(
                            LucideIcons.trash2,
                            color: AppColors.violation,
                          ),
                          tooltip: 'Hapus',
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (imgUrl.isNotEmpty)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: AspectRatio(
                          aspectRatio: 4 / 3,
                          child: InteractiveViewer(
                            minScale: 1,
                            maxScale: 3.5,
                            child: Image.network(
                              imgUrl,
                              headers: imgHeaders,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => Container(
                                color: Colors.grey.shade200,
                                child: const Center(
                                  child: Icon(LucideIcons.imageOff, size: 36),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 14),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          children: [
                            _DetailRow(
                              label: 'Status',
                              value: record.isViolation
                                  ? 'Pelanggaran (Tanpa Helm)'
                                  : (record.isCompliant
                                      ? 'Patuh (Memakai Helm)'
                                      : 'Tidak Terdeteksi'),
                              valueColor: record.isViolation
                                  ? AppColors.violation
                                  : AppColors.compliant,
                            ),
                            const Divider(height: 20),
                            _DetailRow(label: 'Waktu', value: timeStr),
                            const Divider(height: 20),
                            _DetailRow(
                              label: 'Lokasi',
                              value: record.location.isNotEmpty
                                  ? record.location
                                  : '-',
                            ),
                            const Divider(height: 20),
                            _DetailRow(
                              label: 'Pengendara / Helm',
                              value:
                                  '${record.riderCount} orang • ${record.helmetCount} pakai helm • ${record.withoutHelmetCount} tanpa helm',
                            ),
                            const Divider(height: 20),
                            _DetailRow(
                              label: 'Boncengan / Spion',
                              value:
                                  '${record.isPillion ? 'Boncengan (${record.pillionCount})' : 'Sendiri'} • ${record.mirrorStatus}',
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TnkbPlateCard(
                      plateNumber: record.plateNumber,
                      plateRegion: record.resolvedPlateRegion,
                      onEditPressed: () => _showEditPlateDialog(record),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final detection = context.watch<DetectionProvider>();
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Riwayat Pemeriksaan'),
        actions: [
          IconButton(
            onPressed: detection.history.isEmpty
                ? null
                : () async {
                    try {
                      await detection.exportHistoryCsv();
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Gagal mengekspor CSV: $e'),
                            backgroundColor: AppColors.violation,
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      }
                    }
                  },
            icon: const Icon(LucideIcons.download),
            tooltip: 'Ekspor CSV',
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Kolom Pencarian
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
              child: TextField(
                controller: _searchCtrl,
                onChanged: _onSearchChanged,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Cari plat nomor atau lokasi...',
                  prefixIcon: const Icon(LucideIcons.search),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() {});
                            _reload(search: '');
                          },
                          icon: const Icon(LucideIcons.x),
                        )
                      : null,
                ),
              ),
            ),

            // Chip Filter Horizontal
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: [
                  _FilterChipItem(
                    label: 'Semua',
                    selected: detection.activeFilter == 'semua',
                    onTap: () => _reload(status: 'semua'),
                  ),
                  const SizedBox(width: 8),
                  _FilterChipItem(
                    label: 'Patuh',
                    selected: detection.activeFilter == 'patuh',
                    onTap: () => _reload(status: 'patuh'),
                  ),
                  const SizedBox(width: 8),
                  _FilterChipItem(
                    label: 'Pelanggaran',
                    selected: detection.activeFilter == 'pelanggaran',
                    onTap: () => _reload(status: 'pelanggaran'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),

            // Daftar Riwayat
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => _reload(),
                child: detection.isLoadingHistory && detection.history.isEmpty
                    ? const Center(child: CircularProgressIndicator(strokeWidth: 2.5))
                    : detection.errorMessage != null && detection.history.isEmpty
                        ? ListView(
                            physics: AppTheme.platformScrollPhysics,
                            children: [
                              const SizedBox(height: 80),
                              const Icon(
                                LucideIcons.wifiOff,
                                size: 44,
                                color: AppColors.violation,
                              ),
                              const SizedBox(height: 12),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 24),
                                child: Text(
                                  detection.errorMessage!,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                              Center(
                                child: OutlinedButton.icon(
                                  onPressed: () => _reload(),
                                  icon: const Icon(LucideIcons.refreshCw, size: 16),
                                  label: const Text('Coba lagi'),
                                ),
                              ),
                            ],
                          )
                        : detection.history.isEmpty
                        ? ListView(
                            physics: AppTheme.platformScrollPhysics,
                            children: [
                              const SizedBox(height: 80),
                              Icon(
                                LucideIcons.receiptText,
                                size: 48,
                                color: isDark
                                    ? AppColors.darkTextSecondary
                                    : AppColors.lightTextSecondary,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'Belum ada data riwayat',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Hasil pemeriksaan akan muncul otomatis di sini.',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: isDark
                                      ? AppColors.darkTextSecondary
                                      : AppColors.lightTextSecondary,
                                ),
                              ),
                            ],
                          )
                        : ListView.separated(
                            physics: AppTheme.platformScrollPhysics,
                            padding: const EdgeInsets.fromLTRB(20, 4, 20, 104),
                            itemCount: detection.history.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final item = detection.history[index];
                              return Dismissible(
                                key: ValueKey(item.id),
                                direction: DismissDirection.endToStart,
                                confirmDismiss: (_) => _confirmAndDelete(item),
                                background: Container(
                                  alignment: Alignment.centerRight,
                                  padding: const EdgeInsets.only(right: 20),
                                  decoration: BoxDecoration(
                                    color: AppColors.violation,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: const Icon(
                                    LucideIcons.trash2,
                                    color: Colors.white,
                                  ),
                                ),
                                child: _HistoryCard(
                                  record: item,
                                  onTap: () => _openDetailSheet(item),
                                  onDelete: () => _confirmAndDelete(item),
                                ),
                              );
                            },
                          ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterChipItem extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChipItem({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: theme.colorScheme.primary,
      labelStyle: TextStyle(
        color: selected ? Colors.white : theme.colorScheme.onSurface,
        fontWeight: FontWeight.w600,
      ),
      showCheckmark: false,
    );
  }
}

class _HistoryCard extends StatelessWidget {
  final DetectionRecord record;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _HistoryCard({
    required this.record,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final token = context.watch<AuthProvider>().accessToken;
    final imgUrl = ApiConfig.resolveMediaUrl(record.imageUrl);
    final imgHeaders = (token != null && token.isNotEmpty)
        ? {'Authorization': 'Bearer $token'}
        : null;
    final statusColor = record.isViolation
        ? AppColors.violation
        : (record.isCompliant ? AppColors.compliant : AppColors.warning);
    final statusBg = record.isViolation
        ? (isDark ? AppColors.violationSoftDark : AppColors.violationSoftLight)
        : (record.isCompliant
            ? (isDark ? AppColors.compliantSoftDark : AppColors.compliantSoftLight)
            : AppColors.warning.withValues(alpha: 0.14));
    final statusLabel = record.isViolation
        ? 'Pelanggaran'
        : (record.isCompliant ? 'Patuh' : 'Belum Jelas');
    final timeStr = record.createdAt != null
        ? DateFormat('d MMM, HH:mm').format(record.createdAt!.toLocal())
        : '-';

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 64,
                  height: 64,
                  child: imgUrl.isNotEmpty
                      ? Image.network(
                          imgUrl,
                          headers: imgHeaders,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Container(
                            color: isDark
                                ? AppColors.darkBackground
                                : AppColors.lightBackground,
                            child: const Icon(LucideIcons.image, size: 26),
                          ),
                        )
                      : Container(
                          color: isDark
                              ? AppColors.darkBackground
                              : AppColors.lightBackground,
                          child: const Icon(LucideIcons.image, size: 26),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            record.plateNumber.isNotEmpty
                                ? record.plateNumber
                                : 'Plat Tidak Terbaca',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: statusBg,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            statusLabel,
                            style: TextStyle(
                              color: statusColor,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      record.resolvedPlateRegion,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isDark
                            ? AppColors.darkTextSecondary
                            : AppColors.lightTextSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '$timeStr${record.location.isNotEmpty ? ' • ${record.location}' : ''}',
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
              IconButton(
                onPressed: onDelete,
                icon: Icon(
                  LucideIcons.trash2,
                  size: 20,
                  color: isDark
                      ? AppColors.darkTextSecondary
                      : AppColors.lightTextSecondary,
                ),
                tooltip: 'Hapus',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _DetailRow({
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 116,
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: isDark
                      ? AppColors.darkTextSecondary
                      : AppColors.lightTextSecondary,
                ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: valueColor,
                ),
          ),
        ),
      ],
    );
  }
}
