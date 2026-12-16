import 'package:flutter/material.dart';
import 'package:pharmadex/theme/app_colors.dart';

/// Format angka rupiah Indonesia (mis. 1500000 -> "Rp 1.500.000") tanpa
/// bergantung pada locale intl yang harus diinisialisasi.
String formatRupiah(int amount) {
  final isNegative = amount < 0;
  final digits = amount.abs().toString();
  final buffer = StringBuffer();
  for (int i = 0; i < digits.length; i++) {
    final posFromRight = digits.length - i;
    buffer.write(digits[i]);
    if (posFromRight > 1 && posFromRight % 3 == 1) {
      buffer.write('.');
    }
  }
  return '${isNegative ? '-' : ''}Rp ${buffer.toString()}';
}

/// Format angka ribuan Indonesia (mis. 12480 -> "12.480").
String formatNumber(int value) {
  final isNegative = value < 0;
  final digits = value.abs().toString();
  final buffer = StringBuffer();
  for (int i = 0; i < digits.length; i++) {
    final posFromRight = digits.length - i;
    buffer.write(digits[i]);
    if (posFromRight > 1 && posFromRight % 3 == 1) {
      buffer.write('.');
    }
  }
  return '${isNegative ? '-' : ''}${buffer.toString()}';
}

/// Ambil 1–2 huruf inisial nama pengguna (mis. "Budi Santoso" -> "BS").
String userInitials(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return 'P';
  if (parts.length == 1) {
    final w = parts.first;
    return w.length >= 2 ? w.substring(0, 2).toUpperCase() : w[0].toUpperCase();
  }
  return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
}

/// Kartu Hero Gradien Biru khas Figma Pharmadex (Dashboard & Panel Manajer).
class HeroBlueCard extends StatelessWidget {
  const HeroBlueCard({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? const [Color(0xFF1D4ED8), Color(0xFF1E3A8A)]
              : const [AppColors.primary, Color(0xFF1D4ED8)],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: isDark ? 0.22 : 0.28),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Kotak ikon berwarna lembut (40x40 rounded 12px) khas Figma Pharmadex.
class TintedIconBox extends StatelessWidget {
  const TintedIconBox({
    super.key,
    required this.icon,
    required this.color,
    required this.backgroundColor,
    this.size = 42,
    this.iconSize = 20,
    this.radius = 12,
  });

  final IconData icon;
  final Color color;
  final Color backgroundColor;
  final double size;
  final double iconSize;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Icon(icon, color: color, size: iconSize),
    );
  }
}

/// Pill status badge (mis. "Aman", "Hampir Expired", "Expired", "Stok Kritis", "Selesai").
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    required this.foregroundColor,
    required this.backgroundColor,
    this.icon,
    this.showDot = false,
  });

  final String label;
  final Color foregroundColor;
  final Color backgroundColor;
  final IconData? icon;
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: foregroundColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
          ] else if (icon != null) ...[
            Icon(icon, size: 12, color: foregroundColor),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              color: foregroundColor,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Kartu putih/gelap elevated dengan soft shadow dan opsional garis aksen kiri (4px).
class AccentCard extends StatelessWidget {
  const AccentCard({
    super.key,
    required this.child,
    this.accentColor,
    this.onTap,
    this.padding = const EdgeInsets.all(14),
    this.margin,
    this.borderRadius = 18,
  });

  final Widget child;
  final Color? accentColor;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: colorScheme.outline.withValues(alpha: isDark ? 0.45 : 0.4),
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.05),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius - 1),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (accentColor != null)
                    Container(width: 4, color: accentColor),
                  Expanded(
                    child: Padding(padding: padding, child: child),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Kolom pencarian rounded elevated khas desain Figma terbaru.
class SearchInputBar extends StatelessWidget {
  const SearchInputBar({
    super.key,
    required this.hintText,
    required this.onChanged,
    this.controller,
    this.trailing,
  });

  final String hintText;
  final ValueChanged<String> onChanged;
  final TextEditingController? controller;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: colorScheme.outline.withValues(alpha: isDark ? 0.5 : 0.45),
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.045),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        decoration: InputDecoration(
          filled: false,
          hintText: hintText,
          prefixIcon: Icon(
            Icons.search_rounded,
            size: 20,
            color: colorScheme.onSurfaceVariant,
          ),
          suffixIcon: trailing,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 13,
          ),
        ),
      ),
    );
  }
}

/// Kartu Ekspor Laporan (PDF / Excel) – mendukung pilihan format dan indikator proses.
class ExportReportCard extends StatefulWidget {
  const ExportReportCard({
    super.key,
    required this.onExportPressed,
    this.isExporting = false,
    this.buttonLabelPrefix = 'Ekspor Laporan',
    this.trailingToggle,
  });

  final ValueChanged<String> onExportPressed;
  final bool isExporting;
  final String buttonLabelPrefix;
  final Widget? trailingToggle;

  @override
  State<ExportReportCard> createState() => _ExportReportCardState();
}

class _ExportReportCardState extends State<ExportReportCard> {
  String _selectedFormat = 'PDF';

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark
            ? colorScheme.primaryContainer.withValues(alpha: 0.35)
            : const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: colorScheme.primary.withValues(alpha: isDark ? 0.35 : 0.18),
        ),
      ),
      child: Column(
        children: [
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              onPressed: widget.isExporting
                  ? null
                  : () => widget.onExportPressed(_selectedFormat),
              style: FilledButton.styleFrom(
                backgroundColor: isDark
                    ? colorScheme.primary.withValues(alpha: 0.25)
                    : const Color(0xFFDBEAFE),
                foregroundColor: isDark
                    ? const Color(0xFF93C5FD)
                    : AppColors.primaryDeep,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              icon: widget.isExporting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.download_rounded, size: 18),
              label: Text(
                widget.isExporting
                    ? 'Menyiapkan $_selectedFormat...'
                    : '${widget.buttonLabelPrefix} ($_selectedFormat)',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                'FORMAT',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(width: 10),
              _formatPill(context, 'PDF'),
              const SizedBox(width: 8),
              _formatPill(context, 'Excel'),
              if (widget.trailingToggle != null) ...[
                const Spacer(),
                widget.trailingToggle!,
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _formatPill(BuildContext context, String format) {
    final selected = _selectedFormat == format;
    final colorScheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: () => setState(() => _selectedFormat = format),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? colorScheme.primary : colorScheme.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected
                ? colorScheme.primary
                : colorScheme.primary.withValues(alpha: 0.45),
          ),
        ),
        child: Text(
          format,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : colorScheme.primary,
          ),
        ),
      ),
    );
  }
}

/// Tombol FAB pil biru lembut khas desain Figma terbaru ("+ Tambah Obat", "+ Tambah Pemasok").
class SoftBlueFab extends StatelessWidget {
  const SoftBlueFab({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon = Icons.add_rounded,
    this.heroTag,
  });

  final String label;
  final VoidCallback onPressed;
  final IconData icon;
  final Object? heroTag;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return FloatingActionButton.extended(
      heroTag: heroTag,
      onPressed: onPressed,
      elevation: 3,
      backgroundColor: isDark
          ? const Color(0xFF1E3A8A)
          : const Color(0xFFDBEAFE),
      foregroundColor: isDark ? const Color(0xFFDBEAFE) : AppColors.primaryDeep,
      shape: const StadiumBorder(),
      icon: Icon(icon, size: 20),
      label: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
    );
  }
}

/// Field pemilih tanggal yang terintegrasi dengan `Form` Flutter, sehingga
/// otomatis menampilkan border merah dan pesan error merah di bawahnya bila tidak valid.
class DatePickerFormField extends FormField<DateTime> {
  DatePickerFormField({
    super.key,
    required DateTime? value,
    required String displayText,
    required VoidCallback onTap,
    String? labelText,
    IconData icon = Icons.calendar_today_outlined,
    bool isPlaceholder = false,
    super.validator,
    super.autovalidateMode,
  }) : super(
         initialValue: value,
         builder: (FormFieldState<DateTime> state) {
           final context = state.context;
           final colorScheme = Theme.of(context).colorScheme;
           final hasError = state.hasError;

           return InkWell(
             borderRadius: BorderRadius.circular(12),
             onTap: onTap,
             child: InputDecorator(
               decoration: InputDecoration(
                 labelText: labelText,
                 isDense: true,
                 errorText: state.errorText,
                 suffixIcon: Icon(
                   icon,
                   size: 16,
                   color: hasError
                       ? AppColors.danger
                       : colorScheme.onSurfaceVariant,
                 ),
               ),
               child: Text(
                 displayText,
                 maxLines: 1,
                 overflow: TextOverflow.ellipsis,
                 style: TextStyle(
                   fontSize: 13,
                   color: isPlaceholder
                       ? colorScheme.onSurfaceVariant
                       : colorScheme.onSurface,
                 ),
               ),
             ),
           );
         },
       );
}
