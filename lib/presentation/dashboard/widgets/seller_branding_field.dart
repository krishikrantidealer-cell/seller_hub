import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Branding of a seller: the brands follow the products assigned to the seller, so they
/// are shown and never picked. The only choice is whether the seller is non-branded.
class SellerBrandingField extends StatelessWidget {
  final bool nonBranded;
  final List<String> brandNames;
  final bool enabled;
  final ValueChanged<bool> onNonBrandedChanged;

  const SellerBrandingField({
    super.key,
    required this.nonBranded,
    required this.onNonBrandedChanged,
    this.brandNames = const [],
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final subtle = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final border = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 6, 8, 10),
      decoration: BoxDecoration(
        color: subtle,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Non-branded seller',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                ),
              ),
              Switch(
                value: nonBranded,
                activeThumbColor: const Color(0xFF059669),
                onChanged: enabled ? onNonBrandedChanged : null,
              ),
            ],
          ),
          Text(
            nonBranded
                ? 'Products of this seller have no brand. The brand field is hidden for them.'
                : 'Brands are linked automatically from the products assigned to this seller.',
            style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: textSecondary),
          ),
          if (!nonBranded && brandNames.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final name in brandNames)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF059669).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      name,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
