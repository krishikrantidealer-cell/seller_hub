import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/utils/product_save_checks.dart';

/// Shows what looks wrong before a product is saved. True means "Save anyway"; closing the
/// dialog in any other way goes back to the form. No dialog when there is nothing to show.
Future<bool> confirmProductSaveWarnings(
  BuildContext context,
  List<ProductSaveWarning> warnings,
) async {
  if (warnings.isEmpty) return true;
  final saveAnyway = await showDialog<bool>(
    context: context,
    builder: (_) => ProductSaveWarningsDialog(warnings: warnings),
  );
  return saveAnyway ?? false;
}

class ProductSaveWarningsDialog extends StatelessWidget {
  final List<ProductSaveWarning> warnings;

  const ProductSaveWarningsDialog({super.key, required this.warnings});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final messageColor = isDark ? const Color(0xFFFDE68A) : const Color(0xFF92400E);

    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, color: Color(0xFFD97706), size: 22),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Please check before saving',
              style: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                warnings.length == 1
                    ? 'This looks wrong:'
                    : 'These ${warnings.length} things look wrong:',
                style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              for (final warning in warnings) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0x33D97706) : const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: isDark ? const Color(0x66D97706) : const Color(0xFFFDE68A),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        warning.pack ?? 'Product name',
                        style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        warning.message,
                        style: GoogleFonts.plusJakartaSans(fontSize: 12.5, color: messageColor),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Save anyway'),
        ),
        ElevatedButton(
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(false),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF059669),
            foregroundColor: Colors.white,
          ),
          child: const Text('Go back and fix'),
        ),
      ],
    );
  }
}
