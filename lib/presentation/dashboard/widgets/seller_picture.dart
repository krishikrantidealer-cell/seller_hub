import 'package:flutter/material.dart';

/// A seller's shop picture, or a shop icon while none is saved or it can't be loaded.
class SellerPicture extends StatelessWidget {
  final String? url;
  final double size;
  final double radius;
  final Color iconColor;
  final Color background;
  final BoxBorder? border;

  const SellerPicture({
    super.key,
    required this.url,
    required this.size,
    required this.radius,
    required this.iconColor,
    required this.background,
    this.border,
  });

  @override
  Widget build(BuildContext context) {
    final picture = url?.trim() ?? '';
    final icon = Icon(Icons.storefront_rounded, size: size * 0.55, color: iconColor);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        // Logos are mostly drawn for a white background.
        color: picture.isEmpty ? background : Colors.white,
        borderRadius: BorderRadius.circular(radius),
        border: border,
      ),
      child: picture.isEmpty
          ? icon
          : Image.network(
              picture,
              width: size,
              height: size,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => icon,
            ),
    );
  }
}
