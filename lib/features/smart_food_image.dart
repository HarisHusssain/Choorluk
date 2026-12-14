import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

class SmartFoodImage extends StatelessWidget {
  final String imagePathOrUrl;
  final BoxFit fit;
  final double? width;
  final double? height;
  final BorderRadius? borderRadius;

  const SmartFoodImage({
    super.key,
    required this.imagePathOrUrl,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.borderRadius,
  });

  static const Color warmCream = Color(0xFFF3EBDD);
  static const Color primaryRed = Color(0xFFD81330);

  String _normalizedPath() {
    final trimmed = imagePathOrUrl.trim();
    if (trimmed.startsWith('//')) {
      return 'https:$trimmed';
    }
    return trimmed;
  }

  Widget _buildPlaceholder({required bool showSpinner}) {
    return Container(
      width: width,
      height: height,
      color: warmCream,
      alignment: Alignment.center,
      child: showSpinner
          ? const SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: primaryRed,
        ),
      )
          : const Icon(
        Icons.fastfood_rounded,
        color: primaryRed,
        size: 28,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String path = _normalizedPath();
    Widget content;

    if (path.isEmpty) {
      content = _buildPlaceholder(showSpinner: false);
    } else if (path.startsWith('http://') || path.startsWith('https://')) {
      content = CachedNetworkImage(
        imageUrl: path,
        width: width,
        height: height,
        fit: fit,
        placeholder: (_, __) => _buildPlaceholder(showSpinner: true),
        errorWidget: (_, __, ___) => _buildPlaceholder(showSpinner: false),
      );
    } else {
      content = Image.asset(
        path,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, __, ___) => _buildPlaceholder(showSpinner: false),
      );
    }

    if (borderRadius != null) {
      return ClipRRect(
        borderRadius: borderRadius!,
        child: content,
      );
    }

    return content;
  }
}