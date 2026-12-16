import 'package:flutter/material.dart';

/// Opsi kategori untuk [CategorizedSortBar].
class SortOption<T> {
  const SortOption({required this.value, required this.label});

  final T value;
  final String label;
}

/// Bar pengurutan 2-selektor bergaya pil elevated dari desain Figma terbaru:
/// - Selektor 1: Pilih kategori urutan (ikon filter biru + dropdown)
/// - Selektor 2: Pilih arah urutan (Naik ↑ / Turun ↓)
class CategorizedSortBar<T> extends StatelessWidget {
  const CategorizedSortBar({
    super.key,
    required this.options,
    required this.selectedCategory,
    required this.ascending,
    required this.onCategoryChanged,
    required this.onDirectionChanged,
    this.summaryText,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
  });

  final List<SortOption<T>> options;
  final T selectedCategory;
  final bool ascending;
  final ValueChanged<T> onCategoryChanged;
  final ValueChanged<bool> onDirectionChanged;
  final String? summaryText;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveValue = options.any((o) => o.value == selectedCategory)
        ? selectedCategory
        : (options.isNotEmpty ? options.first.value : selectedCategory);
    final boxShadows = isDark
        ? null
        : [
            BoxShadow(
              color: const Color(0xFF0F172A).withValues(alpha: 0.045),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ];

    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (summaryText != null) ...[
            Text(
              summaryText!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 6),
          ],
          Row(
            children: [
              // ── Selector 1: Kategori ─────────────────────────────────
              Expanded(
                child: Container(
                  height: 42,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: colorScheme.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: colorScheme.outline.withValues(
                        alpha: isDark ? 0.5 : 0.4,
                      ),
                    ),
                    boxShadow: boxShadows,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.filter_alt_rounded,
                        size: 16,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<T>(
                            value: effectiveValue,
                            isDense: true,
                            isExpanded: true,
                            icon: Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 18,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: colorScheme.onSurface,
                                ),
                            items: options
                                .map(
                                  (o) => DropdownMenuItem<T>(
                                    value: o.value,
                                    child: Text(
                                      o.label,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) {
                              if (v != null) onCategoryChanged(v);
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),

              // ── Selector 2: Naik / Turun ─────────────────────────────
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => onDirectionChanged(!ascending),
                child: Container(
                  height: 42,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: colorScheme.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: colorScheme.outline.withValues(
                        alpha: isDark ? 0.5 : 0.4,
                      ),
                    ),
                    boxShadow: boxShadows,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        ascending
                            ? Icons.arrow_upward_rounded
                            : Icons.arrow_downward_rounded,
                        size: 15,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        ascending ? 'Naik' : 'Turun',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
