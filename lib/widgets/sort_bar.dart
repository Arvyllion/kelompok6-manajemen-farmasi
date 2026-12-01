import 'package:flutter/material.dart';

/// Opsi kategori untuk [CategorizedSortBar].
class SortOption<T> {
  const SortOption({required this.value, required this.label});

  final T value;
  final String label;
}

/// Bar pengurutan 2-selektor:
/// - Selektor 1: Pilih kategori urutan (Dropdown)
/// - Selektor 2: Pilih arah urutan (Naik / Turun)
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
                  height: 38,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: colorScheme.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: colorScheme.outline.withValues(alpha: 0.7),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.sort_rounded,
                        size: 16,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<T>(
                            value: selectedCategory,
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
              const SizedBox(width: 8),

              // ── Selector 2: Naik / Turun ─────────────────────────────
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => onDirectionChanged(!ascending),
                child: Container(
                  height: 38,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: colorScheme.primary.withValues(alpha: 0.25),
                    ),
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
                      const SizedBox(width: 4),
                      Text(
                        ascending ? 'Naik' : 'Turun',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: colorScheme.primary,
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
