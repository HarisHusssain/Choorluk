import 'package:delicious_stop/features/menu_screen.dart';
import 'package:delicious_stop/services/restaurant_api_service.dart';
import 'package:delicious_stop/theme/choorluk_theme.dart';
import 'package:flutter/material.dart';

Future<int?> showItemDetailsSheet(BuildContext context, MenuItem item) {
  return showModalBottomSheet<int>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: ChoorlukColors.brandEspresso.withValues(alpha: 0.55),
    builder: (sheetContext) => Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
      ),
      child: ItemDetailsSheet(item: item),
    ),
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
      color: ChoorlukColors.lightSurfaceContainerLow,
      child: const Center(
        child: Icon(
          Icons.fastfood,
          size: 48,
          color: ChoorlukColors.brandCrimson,
        ),
      ),
    );

    final trimmed = (resolveMediaUrl(imagePath) ?? imagePath).trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return Container(
        height: 250,
        width: double.infinity,
        color: ChoorlukColors.brandEspresso,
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
        color: ChoorlukColors.brandEspresso,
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
        color: ChoorlukColors.lightSurfaceContainerLowest,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(ChoorlukRadius.xl),
        ),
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
                          color: ChoorlukColors.brandEspresso
                              .withValues(alpha: 0.72),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.close,
                          color: ChoorlukColors.lightOnPrimary,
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
                      style: ChoorlukTypography.headlineSm(
                        color: ChoorlukColors.brandEspresso,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      detailsText,
                      style: ChoorlukTypography.bodyMd(
                        color: ChoorlukColors.lightOnSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      ChoorlukTheme.formatPrice(item.price),
                      style: ChoorlukTypography.titleLg(
                        color: ChoorlukColors.brandCrimson,
                      ),
                    ),
                    if (_relatedDishes.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text(
                        'Pairs well with',
                        style: ChoorlukTypography.labelLg(
                          color: ChoorlukColors.brandEspresso,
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
                            backgroundColor: ChoorlukColors.brandAlabaster,
                            side: const BorderSide(
                              color: ChoorlukColors.lightOutlineVariant,
                            ),
                            label: Text(
                              '${rel.name} · ${rel.currency} ${rel.price}',
                              style: ChoorlukTypography.labelSm(
                                color: ChoorlukColors.brandEspresso,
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
              const Divider(
                height: 1,
                color: ChoorlukColors.lightOutlineVariant,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
                child: Row(
                  children: [
                    Container(
                      height: 46,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: ChoorlukColors.brandEspresso,
                        borderRadius: ChoorlukRadius.pillBorderRadius,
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
                                    ? ChoorlukColors
                                    .lightSurfaceContainerLowest
                                    : ChoorlukColors
                                    .lightSurfaceContainerLowest
                                    .withValues(alpha: 0.45),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.remove,
                                size: 16,
                                color: ChoorlukColors.brandEspresso,
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: Text(
                              '$_quantity',
                              style: ChoorlukTypography.titleMd(
                                color: ChoorlukColors.lightOnPrimary,
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => setState(() => _quantity++),
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: const BoxDecoration(
                                color: ChoorlukColors.lightSurfaceContainerLowest,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.add,
                                size: 16,
                                color: ChoorlukColors.brandEspresso,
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
                            backgroundColor: ChoorlukColors.brandCrimson,
                            foregroundColor: ChoorlukColors.lightOnPrimary,
                            elevation: 0,
                            shape: const StadiumBorder(),
                          ),
                          onPressed: () {
                            Navigator.pop<int>(context, _quantity);
                          },
                          child: Text(
                            'Add to cart',
                            style: ChoorlukTypography.labelLg(
                              color: ChoorlukColors.lightOnPrimary,
                            ),
                          ),
                        )





                          ,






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
