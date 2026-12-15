import 'dart:async';

import 'package:delicious_stop/features/details_screen.dart';
import 'package:delicious_stop/features/menu_screen.dart';
import 'package:delicious_stop/services/menu_api_services.dart';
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
  static const Color darkCharcoal = Color(0xFF1C1815);
  static const Color primaryRed = Color(0xFFD81330);
  static const Color pinkAccent = Color(0xFFFBC9C9);
  static const Color borderStone = Color(0xFFE8E1D9);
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
    if (url == null) return false;
    final trimmed = url.trim();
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
          final String? rawImage = apiItem.image?.trim();
          final String resolvedImage = _isValidRemoteUrl(rawImage)
              ? rawImage!
              : fallbackImages[idx % fallbackImages.length];

          loadedDeals.add(
            MenuItem(
              id: '${apiItem.id ?? 'deal_$idx'}',
              title: apiItem.name ?? 'Special Deal',
              subtitle: desc.isNotEmpty ? desc : catName,
              price: apiItem.price ?? 0,
              category: catName,
              imagePath: resolvedImage,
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

  String _formatPrice(int price) {
    return price.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (Match m) => '${m[1]},',
    );
  }

  Widget _buildDealMedia(String imagePath) {
    final trimmed = imagePath.trim();
    if (_isValidRemoteUrl(trimmed)) {
      return Image.network(
        trimmed,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _mediaFallback(),
      );
    }
    if (trimmed.startsWith('assets/')) {
      return Image.asset(
        trimmed,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _mediaFallback(),
      );
    }
    return _mediaFallback();
  }

  Widget _mediaFallback() {
    return Container(
      color: const Color(0xFF2B2520),
      alignment: Alignment.center,
      child: const Icon(Icons.fastfood_rounded, color: pinkAccent, size: 32),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading && _deals.isEmpty) {
      return const SizedBox(
        height: 128,
        child: Center(child: CircularProgressIndicator(color: primaryRed)),
      );
    }

    final count = _deals.length;
    final activeIndex = count == 0 ? 0 : (_currentSlide % count);

    return Column(
      children: [
        SizedBox(
          height: 132,
          child: PageView.builder(
            controller: _pageController,
            itemCount: count,
            onPageChanged: (index) => setState(() => _currentSlide = index),
            itemBuilder: (context, index) {
              final deal = _deals[index];
              return GestureDetector(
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
                child: Container(
                  decoration: BoxDecoration(
                    color: darkCharcoal,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Row(
                    children: [
                      Expanded(
                        flex: 5,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'FEATURED DEAL',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: pinkAccent,
                                  letterSpacing: 0.8,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                deal.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                  height: 1.12,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'PKR ${_formatPrice(deal.price)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 5,
                        child: SizedBox.expand(
                          child: _buildDealMedia(deal.imagePath),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(count, (i) {
            final selected = i == activeIndex;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              margin: const EdgeInsets.symmetric(horizontal: 2.5),
              width: selected ? 18 : 5,
              height: 5,
              decoration: BoxDecoration(
                color: selected ? primaryRed : borderStone,
                borderRadius: BorderRadius.circular(4),
              ),
            );
          }),
        ),
      ],
    );
  }
}