import 'package:cached_network_image/cached_network_image.dart';
import 'package:delicious_stop/services/restaurant_api_service.dart';
import 'package:delicious_stop/theme/choorluk_theme.dart';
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

  String _normalizedPath() {
    final trimmed = imagePathOrUrl.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('//')) {
      return resolveMediaUrl('https:$trimmed') ?? 'https:$trimmed';
    }
    return resolveMediaUrl(trimmed) ?? trimmed;
  }

  Widget _buildPlaceholder({required bool showSpinner}) {
    return Container(
      width: width,
      height: height,
      color: ChoorlukColors.lightSurfaceContainerLow,
      alignment: Alignment.center,
      child: showSpinner
          ? const SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: ChoorlukColors.brandCrimson,
        ),
      )
          : const Icon(
        Icons.fastfood_rounded,
        color: ChoorlukColors.brandCrimson,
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
        placeholder: (_, _) => _buildPlaceholder(showSpinner: true),
        errorWidget: (_, _, _) => _buildPlaceholder(showSpinner: false),
      );
    } else {
      content = Image.asset(
        path,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, _, _) => _buildPlaceholder(showSpinner: false),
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