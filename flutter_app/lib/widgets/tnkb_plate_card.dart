import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme/app_theme.dart';

/// Kartu visualisasi Plat Nomor TNKB Indonesia (latar putih berbingkai hitam rapi).
class TnkbPlateCard extends StatelessWidget {
  final String plateNumber;
  final String plateRegion;
  final VoidCallback? onEditPressed;

  const TnkbPlateCard({
    super.key,
    required this.plateNumber,
    required this.plateRegion,
    this.onEditPressed,
  });

  @override
  Widget build(BuildContext context) {
    final hasPlate = plateNumber.trim().isNotEmpty;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  LucideIcons.bike,
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  'Plat Nomor Kendaraan (TNKB)',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Center(
              child: Container(
                constraints: const BoxConstraints(minWidth: 210),
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF0F172A), width: 2.5),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      hasPlate ? plateNumber : 'TIDAK TERBACA',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: hasPlate ? const Color(0xFF0F172A) : const Color(0xFF64748B),
                        fontSize: hasPlate ? 24 : 15,
                        fontWeight: FontWeight.w800,
                        letterSpacing: hasPlate ? 2.4 : 1.0,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      width: 68,
                      height: 2,
                      color: const Color(0xFF0F172A).withValues(alpha: 0.2),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.darkBackground
                    : AppColors.lightBackground,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    LucideIcons.mapPin,
                    size: 18,
                    color: AppColors.lightTextSecondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Wilayah Kendaraan',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: isDark
                                ? AppColors.darkTextSecondary
                                : AppColors.lightTextSecondary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          hasPlate ? plateRegion : 'Belum dapat menentukan wilayah',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: hasPlate
                        ? () async {
                            await Clipboard.setData(ClipboardData(text: plateNumber));
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Plat "$plateNumber" disalin.'),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            }
                          }
                        : null,
                    icon: const Icon(LucideIcons.copy, size: 18),
                    label: const Text('Salin'),
                  ),
                ),
                if (onEditPressed != null) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: onEditPressed,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(48, 52),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(LucideIcons.pencil, size: 18),
                      label: const Text('Ubah Plat'),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
