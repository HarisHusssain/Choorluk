import 'package:flutter/material.dart';
import 'package:delicious_stop/features/menu_screen.dart';
import 'package:delicious_stop/services/restaurant_api_service.dart';

Future<int?> showItemDetailsSheet(BuildContext context, MenuItem item) {
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.55),
    builder: (context) => ItemDetailsSheet(item: item),
  );
}

class ItemDetailsSheet extends StatefulWidget {
  final MenuItem item;

  const ItemDetailsSheet({
    super.key,
    required this.item,
  });

  @override
  State<ItemDetailsSheet> createState() => _ItemDetailsSheetState();
}

class _ItemDetailsSheetState extends State<ItemDetailsSheet> {
  static const Color darkCharcoal = Color(0xFF1C1815);
  static const Color primaryRed = Color(0xFFD81330);

  int _quantity = 1;
  List<DishItemCard> _relatedDishes = const [];

  @override
  void initState() {
    super.initState();
    _loadRelatedDishes();
  }

  Future<void> _loadRelatedDishes() async {
    final rawId = widget.item.id.split('_').last;
    final numericId = int.tryParse(rawId);
    if (numericId == null || numericId <= 0) return;

    try {
      final detail = await RestaurantApiService.fetchItemDetail(numericId);
      if (!mounted || detail is! Map) return;
      final boughtTogether =
      (detail['bought_together'] as List<DishItemCard>? ?? const []);
      final sameCategory =
      (detail['same_category'] as List<DishItemCard>? ?? const []);
      final combined = boughtTogether.isNotEmpty ? boughtTogether : sameCategory;
      if (combined.isNotEmpty) {
        setState(() => _relatedDishes = combined.take(2).toList());
      }
    } catch (_) {}
  }

  Widget _buildSheetImage(String imagePath) {
    Widget fallback() => Container(
      height: 250,
      width: double.infinity,
      color: Colors.grey.shade200,
      child: const Center(
        child: Icon(Icons.fastfood, size: 48, color: primaryRed),
      ),
    );

    final trimmed = (resolveMediaUrl(imagePath) ?? imagePath).trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return Container(
        height: 250,
        width: double.infinity,
        color: const Color(0xFF14110F),
        child: Image.network(
          trimmed,
          height: 250,
          width: double.infinity,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => fallback(),
        ),
      );
    }

    if (trimmed.isNotEmpty) {
      return Container(
        height: 250,
        width: double.infinity,
        color: const Color(0xFF14110F),
        child: Image.asset(
          trimmed,
          height: 250,
          width: double.infinity,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => fallback(),
        ),
      );
    }

    return fallback();
  }

  String _formatPrice(int price) {
    return price.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (Match m) => '${m[1]},',
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final String detailsText = item.dealItems.isNotEmpty
        ? item.dealItems.join(', ')
        : (item.ingredients.isNotEmpty
        ? item.ingredients.join(', ')
        : item.subtitle);

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  _buildSheetImage(item.imagePath),
                  Positioned(
                    top: 14,
                    right: 14,
                    child: GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.6),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.close,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: darkCharcoal,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      detailsText,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.4,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Rs ${_formatPrice(item.price)}',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: primaryRed,
                      ),
                    ),
                    if (_relatedDishes.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      const Text(
                        'Pairs well with',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: darkCharcoal,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: _relatedDishes
                            .take(2)
                            .map(
                              (rel) => Chip(
                            backgroundColor: const Color(0xFFFAF8F5),
                            label: Text(
                              '${rel.name} · ${rel.currency} ${rel.price}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: darkCharcoal,
                              ),
                            ),
                          ),
                        )
                            .toList(),
                      ),
                    ],
                  ],
                ),
              ),
              Divider(height: 1, color: Colors.grey.shade200),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
                child: Row(
                  children: [
                    Container(
                      height: 46,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: darkCharcoal,
                        borderRadius: BorderRadius.circular(30),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          GestureDetector(
                            onTap: _quantity > 1
                                ? () => setState(() => _quantity--)
                                : null,
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: _quantity > 1
                                    ? Colors.white
                                    : Colors.white.withValues(alpha: 0.45),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.remove,
                                size: 16,
                                color: darkCharcoal,
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: Text(
                              '$_quantity',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => setState(() => _quantity++),
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.add,
                                size: 16,
                                color: darkCharcoal,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SizedBox(
                        height: 46,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primaryRed,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: const StadiumBorder(),
                          ),
                          onPressed: () {
                            Navigator.pop<int>(context, _quantity);
                          },
                          child: const Text(
                            'Add to cart',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}