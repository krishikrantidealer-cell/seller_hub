import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/models/admin_brand.dart';

class MultiBrandSelectorField extends StatelessWidget {
  final List<AdminBrand> availableBrands;
  final bool isLoadingBrands;
  final List<String> selectedBrandIds;
  final List<String> selectedBrandNames;
  final ValueChanged<({List<String> ids, List<String> names})> onChanged;
  final bool enabled;
  final String label;

  const MultiBrandSelectorField({
    super.key,
    required this.availableBrands,
    required this.isLoadingBrands,
    required this.selectedBrandIds,
    required this.selectedBrandNames,
    required this.onChanged,
    this.enabled = true,
    this.label = 'Brands (Multi-Select)',
  });

  List<AdminBrand> _resolvedSelectedBrands() {
    final result = <AdminBrand>[];
    final seenIds = <String>{};
    for (final id in selectedBrandIds) {
      final match = availableBrands.where((b) => b.id == id).firstOrNull;
      if (match != null && seenIds.add(match.id)) {
        result.add(match);
      }
    }
    for (final name in selectedBrandNames) {
      final lower = name.trim().toLowerCase();
      if (lower.isEmpty) continue;
      final match = availableBrands
          .where((b) => b.name.trim().toLowerCase() == lower)
          .firstOrNull;
      if (match != null && seenIds.add(match.id)) {
        result.add(match);
      }
    }
    return result;
  }

  List<String> _displayNames() {
    final resolved = _resolvedSelectedBrands();
    final names = <String>[];
    final seenLower = <String>{};
    for (final b in resolved) {
      if (seenLower.add(b.name.trim().toLowerCase())) {
        names.add(b.name.trim());
      }
    }
    for (final raw in selectedBrandNames) {
      final t = raw.trim();
      if (t.isNotEmpty && seenLower.add(t.toLowerCase())) {
        names.add(t);
      }
    }
    return names;
  }

  Future<void> _openPicker(BuildContext context) async {
    if (!enabled) return;
    final currentIds = <String>{...selectedBrandIds};
    final currentNames = <String>{
      ...selectedBrandNames.map((n) => n.trim()).where((n) => n.isNotEmpty),
    };

    // Sync any name-only selections to matching IDs
    for (final b in availableBrands) {
      if (currentNames.any((n) => n.toLowerCase() == b.name.trim().toLowerCase())) {
        currentIds.add(b.id);
      }
    }

    String query = '';

    final result = await showDialog<({List<String> ids, List<String> names})>(
      context: context,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final surface = isDark ? const Color(0xFF161E2E) : Colors.white;
        final subtle = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
        final border = isDark ? const Color(0xFF1F2937) : const Color(0xFFE2E8F0);
        final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
        final textSecondary = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final filtered = availableBrands.where((b) {
              if (query.trim().isEmpty) return true;
              return b.name.toLowerCase().contains(query.trim().toLowerCase());
            }).toList();

            return Dialog(
              backgroundColor: surface,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440, maxHeight: 540),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.verified_rounded, color: Color(0xFF059669), size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Select Seller Brands',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: textPrimary,
                              ),
                            ),
                          ),
                          if (currentIds.isNotEmpty || currentNames.isNotEmpty)
                            TextButton(
                              onPressed: () => setDialogState(() {
                                currentIds.clear();
                                currentNames.clear();
                              }),
                              child: Text(
                                'Clear All',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFFDC2626),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        onChanged: (v) => setDialogState(() => query = v),
                        style: GoogleFonts.plusJakartaSans(fontSize: 13, color: textPrimary),
                        decoration: InputDecoration(
                          hintText: 'Search brands...',
                          hintStyle: GoogleFonts.plusJakartaSans(fontSize: 12, color: textSecondary),
                          prefixIcon: Icon(Icons.search_rounded, size: 18, color: textSecondary),
                          filled: true,
                          fillColor: subtle,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: border),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: border),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Flexible(
                        child: availableBrands.isEmpty
                            ? Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Text(
                                    'No brands found. Create brands in the Brands section first.',
                                    textAlign: TextAlign.center,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 12.5,
                                      color: textSecondary,
                                    ),
                                  ),
                                ),
                              )
                            : ListView.separated(
                                shrinkWrap: true,
                                itemCount: filtered.length,
                                separatorBuilder: (_, __) => Divider(height: 1, color: border),
                                itemBuilder: (_, i) {
                                  final brand = filtered[i];
                                  final selected = currentIds.contains(brand.id) ||
                                      currentNames.any((n) =>
                                          n.toLowerCase() == brand.name.trim().toLowerCase());
                                  final logo = (brand.logoUrl ?? '').trim();
                                  return CheckboxListTile(
                                    value: selected,
                                    activeColor: const Color(0xFF059669),
                                    controlAffinity: ListTileControlAffinity.trailing,
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                                    secondary: Container(
                                      width: 34,
                                      height: 34,
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: border),
                                      ),
                                      clipBehavior: Clip.antiAlias,
                                      child: logo.isNotEmpty
                                          ? Padding(
                                              padding: const EdgeInsets.all(3),
                                              child: Image.network(
                                                logo,
                                                fit: BoxFit.contain,
                                                errorBuilder: (_, __, ___) =>
                                                    Icon(Icons.verified_outlined, size: 16, color: textSecondary),
                                              ),
                                            )
                                          : Icon(Icons.verified_outlined, size: 16, color: textSecondary),
                                    ),
                                    title: Text(
                                      brand.name,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: textPrimary,
                                      ),
                                    ),
                                    subtitle: brand.isOurBrand
                                        ? Text(
                                            'Our Brand',
                                            style: GoogleFonts.plusJakartaSans(
                                              fontSize: 11,
                                              color: const Color(0xFF059669),
                                              fontWeight: FontWeight.w600,
                                            ),
                                          )
                                        : null,
                                    onChanged: (checked) {
                                      setDialogState(() {
                                        if (checked == true) {
                                          currentIds.add(brand.id);
                                          currentNames.add(brand.name.trim());
                                        } else {
                                          currentIds.remove(brand.id);
                                          currentNames.removeWhere(
                                            (n) => n.toLowerCase() == brand.name.trim().toLowerCase(),
                                          );
                                        }
                                      });
                                    },
                                  );
                                },
                              ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            child: Text(
                              'Cancel',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: textSecondary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton(
                            onPressed: () {
                              final ids = <String>[];
                              final names = <String>[];
                              for (final b in availableBrands) {
                                final isSelected = currentIds.contains(b.id) ||
                                    currentNames.any(
                                      (n) => n.toLowerCase() == b.name.trim().toLowerCase(),
                                    );
                                if (isSelected) {
                                  ids.add(b.id);
                                  names.add(b.name.trim());
                                }
                              }
                              Navigator.of(ctx).pop((ids: ids, names: names));
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF059669),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                            ),
                            child: Text(
                              'Apply (${currentIds.length})',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    if (result != null) {
      onChanged(result);
    }
  }

  void _removeBrandByName(String name) {
    final lower = name.trim().toLowerCase();
    final match = availableBrands
        .where((b) => b.name.trim().toLowerCase() == lower)
        .firstOrNull;
    final nextIds = List<String>.from(selectedBrandIds);
    if (match != null) {
      nextIds.remove(match.id);
    }
    final nextNames = selectedBrandNames
        .where((n) => n.trim().toLowerCase() != lower)
        .toList();
    onChanged((ids: nextIds, names: nextNames));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final subtle = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final border = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textSecondary = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final names = _displayNames();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: textSecondary,
          ),
        ),
        const SizedBox(height: 6),
        InkWell(
          onTap: enabled && !isLoadingBrands ? () => _openPicker(context) : null,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 46),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: enabled ? subtle : subtle.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: isLoadingBrands
                      ? Text(
                          'Loading brands...',
                          style: GoogleFonts.plusJakartaSans(fontSize: 13, color: textSecondary),
                        )
                      : names.isEmpty
                          ? Text(
                              'Select one or more brands...',
                              style: GoogleFonts.plusJakartaSans(fontSize: 13, color: textSecondary),
                            )
                          : Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: names.map((name) {
                                return Chip(
                                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  visualDensity: VisualDensity.compact,
                                  backgroundColor: const Color(0xFF059669).withValues(alpha: 0.12),
                                  side: BorderSide(
                                    color: const Color(0xFF059669).withValues(alpha: 0.35),
                                  ),
                                  label: Text(
                                    name,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857),
                                    ),
                                  ),
                                  deleteIcon: enabled
                                      ? const Icon(Icons.close_rounded, size: 14)
                                      : null,
                                  onDeleted: enabled ? () => _removeBrandByName(name) : null,
                                );
                              }).toList(),
                            ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.arrow_drop_down_rounded, color: textSecondary),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
