import 'dart:async';

import 'package:delicious_stop/features/details_screen.dart';
import 'package:delicious_stop/features/menu_screen.dart';
import 'package:delicious_stop/services/menu_api_services.dart';
import 'package:delicious_stop/services/restaurant_api_service.dart';
import 'package:delicious_stop/theme/choorluk_theme.dart';
import 'package:flutter/material.dart';

class TodaysDealsGrid extends StatefulWidget {
  final Map<MenuItem, int>? cart;
  final ValueChanged<MenuItem> onAddToCart;
  final ValueChanged<MenuItem>? onDecrementItem;

  const TodaysDealsGrid({
    super.key,
    this.cart,
    required this.onAddToCart,
    this.onDecrementItem,
  });

  @override
  State<TodaysDealsGrid> createState() => TodaysDealsGridState();
}

class TodaysDealsGridState extends State<TodaysDealsGrid> {
  static const int _maxDealsCount = 4;

  final PageController _pageController = PageController();
  Timer? _autoSlideTimer;
  int _currentSlide = 0;

  List<MenuItem> _deals = [
    MenuItem(
      id: 'fallback_deal_1',
      title: 'Chicken Shawarma',
      subtitle: 'Featured deal • Freshly wrapped',
      price: 200,
      category: 'Wraps',
      imagePath: 'assets/Hero image1.png',
      dealItems: ['1x Chicken Shawarma'],
      isDeal: true,
    ),
    MenuItem(
      id: 'fallback_deal_2',
      title: 'Burger Deal 1',
      subtitle: 'Crispy Patty Burger + Fries + Drink',
      price: 700,
      category: 'Burger Deals',
      imagePath: 'assets/1785489624_Deal1.jpg',
      dealItems: [
        '1x Crispy Patty Chicken Burger',
        '1x Regular French Fries',
        '1x 345 ml Chilled Drink',
      ],
      isDeal: true,
    ),
    MenuItem(
      id: 'fallback_deal_3',
      title: 'Burger Deal 2',
      subtitle: 'Zinger Burger + Crispy Wings',
      price: 1000,
      category: 'Burger Deals',
      imagePath: 'assets/1785489681_Deal2.jpg',
      dealItems: [
        '1x Zinger Burger',
        'Crispy Chicken Wings',
      ],
      isDeal: true,
    ),
  ];

  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    reload();
    _autoSlideTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted || !_pageController.hasClients || _deals.length <= 1) return;
      final next = (_currentSlide + 1) % _deals.length;
      _pageController.animateToPage(
        next,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
      );
    });
  }

  @override
  void dispose() {
    _autoSlideTimer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  bool _isValidRemoteUrl(String? url) {
    final resolved = resolveMediaUrl(url);
    if (resolved == null) return false;
    final trimmed = resolved.trim();
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      return false;
    }
    if (trimmed.contains('localhost') || trimmed.contains('127.0.0.1')) {
      return false;
    }
    return true;
  }

  Future<void> reload() async {
    try {
      final response = await MenuApiService.fetchMenu();
      final categories = (response.data?.categories ?? [])
          .where((cat) => cat.id != 15 && cat.name != 'Services')
          .toList();

      final List<MenuItem> loadedDeals = [];
      const List<String> fallbackImages = [
        'assets/Hero image1.png',
        'assets/1785489624_Deal1.jpg',
        'assets/1785489681_Deal2.jpg',
        'assets/1785490077_Deal3.jpg',
      ];

      for (final cat in categories) {
        if (loadedDeals.length >= _maxDealsCount) break;
        final String catName = cat.name ?? 'Deals';
        for (final apiItem in (cat.items ?? [])) {
          if (loadedDeals.length >= _maxDealsCount) break;

          final bool isDeal = (apiItem.isDeal ?? false) ||
              catName.toLowerCase().contains('deal') ||
              catName.toLowerCase().contains('platter');
          if (!isDeal) continue;

          final String desc = (apiItem.description ?? '').trim();
          final List<String> parsedDealItems = desc.isNotEmpty
              ? desc
              .split(',')
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList()
              : const [];

          final int idx = loadedDeals.length;
          final String? resolvedImage = resolveMediaUrl(apiItem.image);
          final String finalImage = _isValidRemoteUrl(resolvedImage)
              ? resolvedImage!
              : fallbackImages[idx % fallbackImages.length];

          loadedDeals.add(
            MenuItem(
              id: '${apiItem.id ?? 'deal_$idx'}',
              title: apiItem.name ?? 'Special Deal',
              subtitle: desc.isNotEmpty ? desc : catName,
              price: apiItem.price ?? 0,
              category: catName,
              imagePath: finalImage,
              dealItems: parsedDealItems,
              isDeal: true,
            ),
          );
        }
      }

      if (!mounted) return;
      setState(() {
        if (loadedDeals.isNotEmpty) {
          _deals = loadedDeals.take(_maxDealsCount).toList();
          _currentSlide = 0;
        }
        _isLoading = false;
      });
      if (_pageController.hasClients && _deals.isNotEmpty) {
        _pageController.jumpToPage(0);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  Widget _buildDealMedia(String imagePath) {
    final trimmed = (resolveMediaUrl(imagePath) ?? imagePath).trim();
    Widget photo;

    if (_isValidRemoteUrl(trimmed)) {
      photo = Image.network(
        trimmed,
        fit: BoxFit.cover,
        alignment: Alignment.center,
        errorBuilder: (_, _, _) => _mediaFallback(),
      );
    } else if (trimmed.startsWith('assets/')) {
      photo = Image.asset(
        trimmed,
        fit: BoxFit.cover,
        alignment: Alignment.center,
        errorBuilder: (_, _, _) => _mediaFallback(),
      );
    } else {
      photo = _mediaFallback();
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        photo,
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [
                ChoorlukColors.brandBurgundy,
                ChoorlukColors.brandBurgundy.withValues(alpha: 0.68),
                ChoorlukColors.brandBurgundy.withValues(alpha: 0.20),
                Colors.transparent,
              ],
              stops: const [0.0, 0.10, 0.22, 0.35],
            ),
          ),
        ),
      ],
    );
  }

  Widget _mediaFallback() {
    return Container(
      color: ChoorlukColors.brandEspresso,
      alignment: Alignment.center,
      child: const Icon(
        Icons.fastfood_rounded,
        color: ChoorlukColors.accentGold,
        size: 32,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading && _deals.isEmpty) {
      return const SizedBox(
        height: 152,
        child: Center(
          child: CircularProgressIndicator(color: ChoorlukColors.brandCrimson),
        ),
      );
    }

    final count = _deals.length;
    final activeIndex = count == 0 ? 0 : (_currentSlide % count);

    return Column(
      children: [
        Container(
          height: 152,
          width: double.infinity,
          decoration: BoxDecoration(
            color: ChoorlukColors.brandBurgundy,
            borderRadius: BorderRadius.circular(18),
          ),
          clipBehavior: Clip.antiAlias,
          child: PageView.builder(
            controller: _pageController,
            itemCount: count,
            onPageChanged: (index) => setState(() => _currentSlide = index),
            itemBuilder: (context, index) {
              final deal = _deals[index];
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () async {
                  final int? addedQty =
                  await showItemDetailsSheet(context, deal);
                  if (!mounted) return;
                  if (addedQty != null && addedQty > 0) {
                    for (int i = 0; i < addedQty; i++) {
                      widget.onAddToCart(deal);
                    }
                  }
                },
                child: Row(
                  children: [
                    Expanded(
                      flex: 38,
                      child: Container(
                        color: ChoorlukColors.brandBurgundy,
                        padding: const EdgeInsets.fromLTRB(14, 14, 4, 14),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'FEATURED DEAL',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: ChoorlukTypography.labelSm(
                                color: ChoorlukColors.accentGold,
                              ).copyWith(
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.9,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              deal.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: ChoorlukTypography.headlineSm(
                                color: Colors.white,
                              ).copyWith(
                                fontSize: 20,
                                height: 1.12,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              ChoorlukTheme.formatPrice(deal.price),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: ChoorlukTypography.titleMd(
                                color: Colors.white,
                              ).copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 62,
                      child: SizedBox.expand(
                        child: _buildDealMedia(deal.imagePath),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: ChoorlukSpacing.gutterSm),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(count, (i) {
            final selected = i == activeIndex;
            return AnimatedContainer(
              duration: ChoorlukMotion.stateChangeDuration,
              margin: const EdgeInsets.symmetric(horizontal: 2.5),
              width: selected ? 18 : 5,
              height: 5,
              decoration: BoxDecoration(
                color: selected
                    ? ChoorlukColors.brandCrimson
                    : ChoorlukColors.lightOutlineVariant,
                borderRadius: ChoorlukRadius.badgeBorderRadius,
              ),
            );
          }),
        ),
      ],
    );
  }
}
