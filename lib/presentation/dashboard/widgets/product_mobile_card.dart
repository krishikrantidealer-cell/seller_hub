import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:seller_hub/core/models/product.dart';
import 'package:seller_hub/presentation/dashboard/widgets/app_product_image.dart';

class ProductMobileCard extends StatelessWidget {
  final Product product;
  final bool isSelected;
  final String sellerName;
  final Color categoryColor;
  final bool isDark;
  final Color borderColor;
  final VoidCallback onTap;
  final ValueChanged<bool> onToggleSelect;
  final ValueChanged<String> onSelectSeller;
  final VoidCallback? onView;
  final VoidCallback? onDelete;
  final VoidCallback onEdit;
  final ValueChanged<String>? onChangePublicationStatus;
  final bool isUpdatingStatus;

  const ProductMobileCard({
    super.key,
    required this.product,
    required this.isSelected,
    required this.sellerName,
    required this.categoryColor,
    required this.isDark,
    required this.borderColor,
    required this.onTap,
    required this.onToggleSelect,
    required this.onSelectSeller,
    this.onView,
    this.onDelete,
    required this.onEdit,
    this.onChangePublicationStatus,
    this.isUpdatingStatus = false,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        color: isSelected
            ? (isDark ? const Color(0xFF059669).withValues(alpha: 0.12) : const Color(0xFF059669).withValues(alpha: 0.06))
            : Colors.transparent,
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Row 1: Image + Title + Price
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 24,
                  child: Checkbox(
                    value: isSelected,
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    activeColor: const Color(0xFF059669),
                    onChanged: (val) => onToggleSelect(val ?? false),
                  ),
                ),
                const SizedBox(width: 6),
                AppProductImage(
                  key: ValueKey('mthumb_${product.id}_${product.thumbnailUrl}'),
                  imageUrl: product.thumbnailUrl,
                  fallbackUrls: product.candidateImageUrls,
                  width: 36,
                  height: 36,
                  borderRadius: 6,
                  categoryColor: categoryColor,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        product.title,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        product.brandName.isNotEmpty
                            ? '${product.brandName} • ${product.technicalName.isNotEmpty ? product.technicalName : "Agri Spec"}'
                            : (product.technicalName.isNotEmpty ? product.technicalName : 'Agri Chemical Spec Unlisted'),
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 10.5,
                          fontStyle: FontStyle.italic,
                          color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      product.hasMultipleVariants && product.minDisplayRate != product.maxDisplayRate
                          ? product.priceRangeFormatted
                          : '₹${product.displayRate.toStringAsFixed(0)}',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF059669),
                      ),
                    ),
                    Text(
                      product.hasMultipleVariants && product.minMrp != product.maxMrp
                          ? 'MRP ${product.mrpRangeFormatted}'
                          : 'MRP ₹${product.printedMrp.toStringAsFixed(0)}',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 9.5,
                        color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                        decoration: product.printedMrp > product.displayRate ? TextDecoration.lineThrough : null,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Row 2: Badges (Code, Category, Vendor, Pack)
            Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    product.productCode,
                    style: GoogleFonts.plusJakartaSans(fontSize: 9.5, fontWeight: FontWeight.w700),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: categoryColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: categoryColor.withValues(alpha: 0.25)),
                  ),
                  child: Text(
                    product.resolvedCategory,
                    style: GoogleFonts.plusJakartaSans(fontSize: 9.5, fontWeight: FontWeight.w700, color: categoryColor),
                  ),
                ),
                if (product.hasMultipleVariants)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFF6366F1).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: const Color(0xFF6366F1).withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.layers_outlined, size: 9, color: Color(0xFF6366F1)),
                        const SizedBox(width: 2),
                        Text(
                          '${product.variantsCount} Variants',
                          style: GoogleFonts.plusJakartaSans(fontSize: 9, fontWeight: FontWeight.w800, color: const Color(0xFF6366F1)),
                        ),
                      ],
                    ),
                  ),
                InkWell(
                  onTap: () => onSelectSeller(sellerName),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFF3B82F6).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.storefront_rounded, size: 10, color: Color(0xFF2563EB)),
                        const SizedBox(width: 3),
                        Text(
                          sellerName,
                          style: GoogleFonts.plusJakartaSans(fontSize: 9.5, fontWeight: FontWeight.w700, color: const Color(0xFF2563EB)),
                        ),
                      ],
                    ),
                  ),
                ),
                Text(
                  product.defaultVariant?.label.isNotEmpty == true
                      ? product.defaultVariant!.label
                      : '${product.packSize} ${product.unit} • ${product.variant}',
                  style: GoogleFonts.plusJakartaSans(fontSize: 9.5, color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Row 3: Stock status & Action Buttons
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: product.stock > 50 ? const Color(0xFF10B981) : (product.stock > 0 ? const Color(0xFFF59E0B) : const Color(0xFFEF4444)),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${product.stock} units • ${product.stock > 50 ? 'In Stock' : (product.stock > 0 ? 'Low Stock' : 'Out of Stock')}',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: product.stock > 50 ? const Color(0xFF10B981) : (product.stock > 0 ? const Color(0xFFF59E0B) : const Color(0xFFEF4444)),
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    _buildPublicationStatusChip(),
                    const SizedBox(width: 6),
                    OutlinedButton.icon(
                      onPressed: onDelete ?? onView,
                      icon: const Icon(Icons.delete_outline_rounded, size: 12, color: Color(0xFFEF4444)),
                      label: Text('Delete', style: GoogleFonts.plusJakartaSans(fontSize: 10, fontWeight: FontWeight.w700, color: const Color(0xFFEF4444))),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFEF4444),
                        side: const BorderSide(color: Color(0xFFEF4444), width: 0.8),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                    const SizedBox(width: 6),
                    ElevatedButton.icon(
                      onPressed: onEdit,
                      icon: const Icon(Icons.edit_outlined, size: 12),
                      label: Text('Edit', style: GoogleFonts.plusJakartaSans(fontSize: 10, fontWeight: FontWeight.w800)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPublicationStatusChip() {
    final normalized = product.status.trim().toUpperCase();
    final isPublished = normalized == 'ACTIVE' || normalized == 'PUBLISHED';
    final isArchived = normalized == 'ARCHIVED';
    final label = isPublished ? 'Published' : (isArchived ? 'Archived' : 'Draft');
    final color = isPublished
        ? const Color(0xFF059669)
        : (isArchived ? const Color(0xFF64748B) : const Color(0xFFD97706));

    if (isUpdatingStatus) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(6),
        ),
        child: const SizedBox(
          width: 12,
          height: 12,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    return PopupMenuButton<String>(
      tooltip: 'Change publication status',
      enabled: onChangePublicationStatus != null,
      offset: const Offset(0, 30),
      elevation: 8,
      color: isDark ? const Color(0xFF1E293B) : Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: borderColor),
      ),
      onSelected: (val) {
        final currentlyPublished = val == 'PUBLISHED' && isPublished;
        final currentlyDraft = val == 'DRAFT' && !isPublished && !isArchived;
        final currentlyArchived = val == 'ARCHIVED' && isArchived;
        if (!currentlyPublished && !currentlyDraft && !currentlyArchived) {
          onChangePublicationStatus?.call(val);
        }
      },
      itemBuilder: (ctx) => [
        _mobileStatusItem('PUBLISHED', 'Publish', Icons.public_rounded, const Color(0xFF059669), isPublished),
        _mobileStatusItem('DRAFT', 'Move to Draft', Icons.edit_note_rounded, const Color(0xFFD97706), !isPublished && !isArchived),
        _mobileStatusItem('ARCHIVED', 'Archive', Icons.inventory_2_outlined, const Color(0xFF64748B), isArchived),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
            const SizedBox(width: 2),
            Icon(Icons.keyboard_arrow_down_rounded, size: 14, color: color),
          ],
        ),
      ),
    );
  }

  PopupMenuItem<String> _mobileStatusItem(
    String value,
    String title,
    IconData icon,
    Color color,
    bool isSelected,
  ) {
    return PopupMenuItem<String>(
      value: value,
      height: 40,
      child: Row(
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
          ),
          if (isSelected) Icon(Icons.check_rounded, size: 15, color: color),
        ],
      ),
    );
  }
}
