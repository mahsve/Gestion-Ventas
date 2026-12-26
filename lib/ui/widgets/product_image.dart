import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/product_image_service.dart';

/// Muestra la foto optimizada de un producto o un marcador si no tiene foto.
class ProductImage extends StatelessWidget {
  const ProductImage({
    super.key,
    required this.imagePath,
    this.width,
    this.height,
    this.borderRadius = BorderRadius.zero,
    this.fit = BoxFit.cover,
    this.icon = Icons.inventory_2_outlined,
    this.iconSize = 22,
    this.iconColor,
    this.backgroundColor,
    this.cacheWidth,
  });

  final String? imagePath;
  final double? width;
  final double? height;
  final BorderRadius borderRadius;
  final BoxFit fit;
  final IconData icon;
  final double iconSize;
  final Color? iconColor;
  final Color? backgroundColor;
  final int? cacheWidth;

  @override
  Widget build(BuildContext context) {
    final path = imagePath?.trim();
    final Widget child;

    if (path == null || path.isEmpty) {
      child = _placeholder(context);
    } else {
      final service = context.read<ProductImageService>();
      final file = service.fileFor(path);
      final devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
      final resolvedCacheWidth =
          cacheWidth ??
          (width != null && width!.isFinite
              ? (width! * devicePixelRatio).round()
              : null);
      child = Image.file(
        file,
        width: width,
        height: height,
        fit: fit,
        cacheWidth: resolvedCacheWidth,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _placeholder(context, broken: true),
      );
    }

    return ClipRRect(
      borderRadius: borderRadius,
      child: SizedBox(width: width, height: height, child: child),
    );
  }

  Widget _placeholder(BuildContext context, {bool broken = false}) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: width,
      height: height,
      color: backgroundColor ?? scheme.surfaceContainerLow,
      alignment: Alignment.center,
      child: Icon(
        broken ? Icons.broken_image_outlined : icon,
        size: iconSize,
        color: iconColor ?? scheme.onSurfaceVariant,
      ),
    );
  }
}
