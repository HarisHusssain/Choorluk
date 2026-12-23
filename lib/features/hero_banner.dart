import 'dart:async';
import 'package:flutter/material.dart';
import 'package:delicious_stop/features/menu_screen.dart';
import 'package:delicious_stop/services/menu_api_services.dart';
import 'package:delicious_stop/services/restaurant_api_service.dart';

class HeroSlide {
  final String itemId;
  final String tag;
  final String title;
  final String subtitle;
  final int price;
  final String category;
  final String imagePath;

  const HeroSlide({
    required this.itemId,
    required this.tag,
    required this.title,
    required this.subtitle,
    required this.price,
    required this.category,
    required this.imagePath,
  });
}

class HeroBanner extends StatefulWidget {
  final void Function(MenuItem)? onOrderNow;
  final double height;
  const HeroBanner({
    super.key,
    this.onOrderNow,
    this.height = 150,
  });

  @override
  State<HeroBanner> createState() => HeroBannerState();
}

class HeroBannerState extends State<HeroBanner> {
  final PageController _pageController = PageController();
  int _currentPage = 0;
  Timer? _autoSlideTimer;

  List<HeroSlide> _slides = const [
    HeroSlide(
      itemId: '0',
      tag: ' FRESH, FAST, DELIVERED',
      title: 'Chicken Shawarma',
      subtitle: 'Freshly prepared, full of flavour.',
      price: 200,
      category: 'Wraps',
      imagePath: 'assets/Hero image1.png',
    ),
  ];

  @override
  void initState() {
    super.initState();
    reload();
    _autoSlideTimer = Timer.periodic(const Duration(seconds: 4), (timer) {
      if (_pageController.hasClients && _slides.length > 1) {
        final int nextPage = (_currentPage + 1) % _slides.length;
        _pageController.animateToPage(
          nextPage,
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeInOut,
        );
      }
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

      final List<HeroSlide> liveSlides = [];
      const List<String> tags = [
        ' FRESH, FAST, DELIVERED',
        ' HOT & SPICY',
        ' CHEF SPECIAL',
        ' POPULAR PICK',
      ];
      const List<String> fallbackAssets = [
        'assets/1785489624_Deal1.jpg',
        'assets/1785489681_Deal2.jpg',
        'assets/1785490077_Deal3.jpg',
        'assets/1785490199_Deal4.jpg',
      ];

      for (final cat in categories) {
        final String catName = cat.name ?? 'Menu';
        for (final item in (cat.items ?? [])) {
          if (liveSlides.length >= 4) break;
          final bool isFeatured = (item.isDeal ?? false) ||
              catName.toLowerCase().contains('deal') ||
              catName.toLowerCase().contains('burger');
          if (!isFeatured) continue;

          final int idx = liveSlides.length;
          final String desc = (item.description ?? '').trim();
          final String? resolvedImg = resolveMediaUrl(item.image);
          liveSlides.add(
            HeroSlide(
              itemId: '${item.id ?? 0}',
              tag: tags[idx % tags.length],
              title: item.name ?? 'Special Dish',
              subtitle: desc.isNotEmpty
                  ? desc
                  : 'Freshly prepared, full of flavour.',
              price: item.price ?? 0,
              category: catName,
              imagePath: _isValidRemoteUrl(resolvedImg)
                  ? resolvedImg!
                  : fallbackAssets[idx % fallbackAssets.length],
            ),
          );
        }
        if (liveSlides.length >= 4) break;
      }

      if (mounted && liveSlides.isNotEmpty) {
        setState(() {
          _slides = liveSlides;
          _currentPage = 0;
        });
        if (_pageController.hasClients) {
          _pageController.jumpToPage(0);
        }
      }
    } catch (_) {
      // Keep current/fallback slides silently if offline
    }
  }

  MenuItem _slideToMenuItem(HeroSlide slide) {
    return MenuItem(
      id: slide.itemId,
      title: slide.title,
      subtitle: slide.subtitle,
      price: slide.price,
      category: slide.category,
      imagePath: slide.imagePath,
    );
  }

  void addCurrentSlideToCart() {
    if (_slides.isEmpty) return;
    final currentSlide = _slides[_currentPage];
    widget.onOrderNow?.call(_slideToMenuItem(currentSlide));
  }

  Widget _buildSlideBackground(String imagePath) {
    final trimmed = (resolveMediaUrl(imagePath) ?? imagePath).trim();
    if (_isValidRemoteUrl(trimmed)) {
      return Image.network(
        trimmed,
        fit: BoxFit.cover,
        color: Colors.black.withValues(alpha: 0.55),
        colorBlendMode: BlendMode.darken,
        errorBuilder: (_, _, _) => Image.asset(
          'assets/Hero image1.png',
          fit: BoxFit.cover,
          color: Colors.black.withValues(alpha: 0.55),
          colorBlendMode: BlendMode.darken,
        ),
      );
    }
    return Image.asset(
      trimmed.startsWith('assets/') ? trimmed : 'assets/Hero image1.png',
      fit: BoxFit.cover,
      color: Colors.black.withValues(alpha: 0.55),
      colorBlendMode: BlendMode.darken,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 300,
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: Colors.black,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          PageView.builder(
            controller: _pageController,
            itemCount: _slides.length,
            onPageChanged: (index) {
              setState(() {
                _currentPage = index;
              });
            },
            itemBuilder: (context, index) {
              final slide = _slides[index];
              return Stack(
                fit: StackFit.expand,
                children: [
                  _buildSlideBackground(slide.imagePath),
                  Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Color(0xDD000000),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 20,
                    right: 20,
                    bottom: 25,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          slide.tag,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Colors.amber,
                            letterSpacing: 1.5,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          slide.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          slide.subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            color: Colors.white70,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Rs. ${slide.price}',
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 18),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ElevatedButton(
                              onPressed: () {
                                widget.onOrderNow?.call(_slideToMenuItem(slide));
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFD81330),
                                foregroundColor: Colors.white,
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.restaurant,
                                    size: 15,
                                    color: Colors.white,
                                  ),
                                  SizedBox(width: 5),
                                  Text('Order Now'),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                            OutlinedButton(
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => const MenuScreen(),
                                  ),
                                );
                              },
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: const BorderSide(color: Colors.white),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.restaurant_menu,
                                    size: 15,
                                    color: Colors.white,
                                  ),
                                  SizedBox(width: 5),
                                  Text('Browse Menu'),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
          Positioned(
            right: 20,
            bottom: 20,
            child: Row(
              children: List.generate(_slides.length, (index) {
                final bool isActive = _currentPage == index;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  height: 6,
                  width: isActive ? 20 : 6,
                  decoration: BoxDecoration(
                    color: isActive ? Colors.white : Colors.white54,
                    borderRadius: BorderRadius.circular(3),
                  ),
                );
              }),
















            ),
          ),
        ],
      ),
    );
  }
}