import 'dart:async';

import 'package:delicious_stop/features/cart_screen.dart';
import 'package:delicious_stop/features/details_screen.dart';
import 'package:delicious_stop/features/menu_response_model.dart';
import 'package:delicious_stop/services/local_cart_storage.dart';
import 'package:delicious_stop/services/menu_api_services.dart';
import 'package:delicious_stop/services/restaurant_api_service.dart';
import 'package:flutter/material.dart';

class MenuItem {
  final String id;
  final String title;
  final String subtitle;
  final int price;
  final String category;
  final String imagePath;
  final List<String> ingredients;
  final List<String> dealItems;
  final bool isDeal;
  final bool popular;
  final String restaurantSlug;
  final String restaurantName;
  final int restaurantDeliveryFee;
  final String restaurantCity;

  final String _lowerTitle;
  final String _lowerSubtitle;
  final String _lowerCategory;

  MenuItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.price,
    required this.category,
    required this.imagePath,
    this.ingredients = const [],
    this.dealItems = const [],
    this.isDeal = false,
    this.popular = false,
    this.restaurantSlug = '',
    this.restaurantName = '',
    this.restaurantDeliveryFee = 0,
    this.restaurantCity = '',
  })  : _lowerTitle = title.toLowerCase(),
        _lowerSubtitle = subtitle.toLowerCase(),
        _lowerCategory = category.toLowerCase();

  MenuItem copyWith({
    String? id,
    String? title,
    String? subtitle,
    int? price,
    String? category,
    String? imagePath,
    List<String>? ingredients,
    List<String>? dealItems,
    bool? isDeal,
    bool? popular,
    String? restaurantSlug,
    String? restaurantName,
    int? restaurantDeliveryFee,
    String? restaurantCity,
  }) {
    return MenuItem(
      id: id ?? this.id,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      price: price ?? this.price,
      category: category ?? this.category,
      imagePath: imagePath ?? this.imagePath,
      ingredients: ingredients ?? this.ingredients,
      dealItems: dealItems ?? this.dealItems,
      isDeal: isDeal ?? this.isDeal,
      popular: popular ?? this.popular,
      restaurantSlug: restaurantSlug ?? this.restaurantSlug,
      restaurantName: restaurantName ?? this.restaurantName,
      restaurantDeliveryFee:
      restaurantDeliveryFee ?? this.restaurantDeliveryFee,
      restaurantCity: restaurantCity ?? this.restaurantCity,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'subtitle': subtitle,
    'price': price,
    'category': category,
    'imagePath': imagePath,
    'ingredients': ingredients,
    'dealItems': dealItems,
    'isDeal': isDeal,
    'popular': popular,
    'restaurantSlug': restaurantSlug,
    'restaurantName': restaurantName,
    'restaurantDeliveryFee': restaurantDeliveryFee,
    'restaurantCity': restaurantCity,
  };

  factory MenuItem.fromJson(Map<String, dynamic> json) {
    return MenuItem(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? 'Item').toString(),
      subtitle: (json['subtitle'] ?? '').toString(),
      price: (json['price'] as num?)?.toInt() ?? 0,
      category: (json['category'] ?? 'Menu').toString(),
      imagePath: (json['imagePath'] ?? '').toString(),
      ingredients: (json['ingredients'] as List?)
          ?.map((e) => e.toString())
          .toList() ??
          const [],
      dealItems: (json['dealItems'] as List?)
          ?.map((e) => e.toString())
          .toList() ??
          const [],
      isDeal: json['isDeal'] == true,
      popular: json['popular'] == true,
      restaurantSlug: (json['restaurantSlug'] ?? '').toString(),
      restaurantName: (json['restaurantName'] ?? '').toString(),
      restaurantDeliveryFee:
      (json['restaurantDeliveryFee'] as num?)?.toInt() ?? 0,
      restaurantCity: (json['restaurantCity'] ?? '').toString(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
          (other is MenuItem &&
              other.id == id &&
              other.restaurantSlug == restaurantSlug);

  @override
  int get hashCode => Object.hash(id, restaurantSlug);
}

class MenuScreen extends StatefulWidget {
  final Map<MenuItem, int>? initialCart;
  final int initialCategoryIndex;
  final String? restaurantSlug;
  final RestaurantSummary? restaurantSummary;
  final String? initialSearchQuery;
  final VoidCallback? onCartUpdated;
  final VoidCallback? onOpenHomeTab;

  const MenuScreen({
    super.key,
    this.initialCart,
    this.initialCategoryIndex = 0,
    this.restaurantSlug,
    this.restaurantSummary,
    this.initialSearchQuery,
    this.onCartUpdated,
    this.onOpenHomeTab,
  });

  @override
  State<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends State<MenuScreen>
    with SingleTickerProviderStateMixin {
  static const Color bgCream = Color(0xFFFAF8F5);
  static const Color darkCharcoal = Color(0xFF1C1815);
  static const Color mutedText = Color(0xFF665D55);
  static const Color primaryRed = Color(0xFFD81330);
  static const Color borderStone = Color(0xFFE8E1D9);

  List<String> _categories = [];
  List<MenuItem> _allItems = [];

  bool _isLoading = true;
  bool _isRestaurantOpen = true;

  String? _errorMessage;

  late String _activeSlug;
  late String _restaurantTitle;
  late String _restaurantSubtitle;

  String? _coverImage;
  double? _ratingAvg;
  int _ratingCount = 0;
  int _deliveryFee = 0;

  late int _selectedCategoryIndex;

  String _searchQuery = '';
  Timer? _searchDebounce;

  late final TextEditingController _searchController;
  late final Map<MenuItem, int> _cart;
  late final AnimationController _skeletonController;

  bool get _isGlobalSearching => _searchQuery.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();

    _selectedCategoryIndex = widget.initialCategoryIndex;
    _cart = widget.initialCart ?? {};

    final summary = widget.restaurantSummary;

    _activeSlug = widget.restaurantSlug?.trim().isNotEmpty == true
        ? widget.restaurantSlug!.trim()
        : (summary?.slug.isNotEmpty == true
        ? summary!.slug
        : MenuApiService.activeRestaurantSlug);

    _restaurantTitle = summary?.name.trim().isNotEmpty == true
        ? summary!.name.trim()
        : (MenuApiService.activeRestaurantName.trim().isNotEmpty
        ? MenuApiService.activeRestaurantName.trim()
        : _activeSlug);

    _restaurantSubtitle = summary?.city.trim().isNotEmpty == true
        ? summary!.city.trim()
        : MenuApiService.activeRestaurantCity;

    _coverImage = resolveMediaUrl(
      summary?.cover ?? summary?.logo ?? MenuApiService.activeRestaurantCover,
    );

    _ratingAvg =
        summary?.rating.avg ?? MenuApiService.activeRestaurantRatingAvg;
    _ratingCount =
        summary?.rating.count ?? MenuApiService.activeRestaurantRatingCount;
    _deliveryFee =
        summary?.deliveryFee ?? MenuApiService.activeRestaurantDeliveryFee;
    _isRestaurantOpen = summary?.isOpen ?? true;

    if (_activeSlug.isNotEmpty) {
      MenuApiService.setActiveRestaurant(
        slug: _activeSlug,
        name: _restaurantTitle,
        city: _restaurantSubtitle,
        isOpen: _isRestaurantOpen,
        ratingAvg: _ratingAvg,
        ratingCount: _ratingCount,
        deliveryFee: _deliveryFee,
        cover: _coverImage,
      );
    }

    _searchQuery = widget.initialSearchQuery?.trim() ?? '';
    _searchController = TextEditingController(text: _searchQuery);
    _skeletonController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);

    _loadLiveMenu(slug: _activeSlug);
  }

  @override
  void didUpdateWidget(covariant MenuScreen oldWidget) {
    super.didUpdateWidget(oldWidget);

    final nextSlug = (widget.restaurantSlug?.trim().isNotEmpty == true)
        ? widget.restaurantSlug!.trim()
        : MenuApiService.activeRestaurantSlug;
    final nextSearch = widget.initialSearchQuery?.trim() ?? '';

    final slugChanged = nextSlug.isNotEmpty && nextSlug != _activeSlug;
    final searchChanged = nextSearch != _searchQuery;
    final categoryChanged =
        widget.initialCategoryIndex != oldWidget.initialCategoryIndex;

    if (slugChanged || searchChanged || categoryChanged) {
      setState(() {
        if (slugChanged) _activeSlug = nextSlug;
        if (categoryChanged) {
          _selectedCategoryIndex = widget.initialCategoryIndex;
        }
        if (searchChanged) {
          _searchQuery = nextSearch;
          _searchController.text = nextSearch;
        }
      });

      if (slugChanged) {
        _loadLiveMenu(slug: _activeSlug, clearExisting: true);
      }
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _skeletonController.dispose();
    super.dispose();
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    _searchController.clear();
    if (_searchQuery.isNotEmpty) {
      setState(() => _searchQuery = '');
    }
  }

  void _notifyCartChanged() {
    LocalCartStorage.saveCart(_cart);
    widget.onCartUpdated?.call();
  }

  Future<void> _loadLiveMenu({
    String? slug,
    bool clearExisting = false,
  }) async {
    final targetSlug =
    (slug?.trim().isNotEmpty == true) ? slug!.trim() : _activeSlug;

    setState(() {
      _activeSlug = targetSlug;
      if (clearExisting) {
        _categories = [];
        _allItems = [];
      }
      if (_allItems.isEmpty) {
        _isLoading = true;
      }
      _errorMessage = null;
    });

    try {
      final MenuResponseModel response = await MenuApiService.fetchMenu(
        slug: targetSlug,
        allowAutoResolve: targetSlug.isEmpty,
      );

      final data = response.data;
      final rest = data?.restaurant;
      final bool isOpen = rest?.isOpen ?? true;

      final resolvedSlug = rest?.slug?.trim().isNotEmpty == true
          ? rest!.slug!.trim()
          : targetSlug;
      final resolvedTitle = rest?.name?.trim().isNotEmpty == true
          ? rest!.name!.trim()
          : _restaurantTitle;
      final resolvedCity = rest?.city?.trim().isNotEmpty == true
          ? rest!.city!.trim()
          : _restaurantSubtitle;
      final resolvedFee =
      ((rest?.deliveryFee ?? 0) > 0) ? rest!.deliveryFee! : _deliveryFee;

      final rawCategories = (data?.categories ?? [])
          .where((cat) => cat.id != 15 && cat.name != 'Services')
          .toList();

      final List<String> loadedCategories = [];
      final List<MenuItem> loadedItems = [];
      bool hasPopularItems = false;

      for (final cat in rawCategories) {
        final String catName = cat.name ?? 'Menu';
        loadedCategories.add(catName);

        for (final apiItem in (cat.items ?? [])) {
          final isPop = apiItem.popular ?? false;
          if (isPop) hasPopularItems = true;

          final String desc = (apiItem.description ?? '').trim();
          final bool isDealItem = (apiItem.isDeal ?? false) ||
              catName.toLowerCase().contains('deal') ||
              catName.toLowerCase().contains('platter');

          final List<String> parsedList = desc.isNotEmpty
              ? desc
              .split(',')
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList()
              : const [];

          final String resolvedItemImage = resolveMediaUrl(apiItem.image) ?? '';

          loadedItems.add(
            MenuItem(
              id: '${resolvedSlug}_${apiItem.id ?? 0}',
              title: apiItem.name ?? 'Item',
              subtitle: desc.isNotEmpty ? desc : catName,
              price: apiItem.price ?? 0,
              category: catName,
              imagePath: resolvedItemImage,
              ingredients: isDealItem ? const [] : parsedList,
              dealItems: isDealItem ? parsedList : const [],
              isDeal: isDealItem,
              popular: isPop,
              restaurantSlug: resolvedSlug,
              restaurantName: resolvedTitle,
              restaurantDeliveryFee: resolvedFee,
              restaurantCity: resolvedCity,
            ),
          );
        }
      }

      if (hasPopularItems && !loadedCategories.contains('Popular')) {
        loadedCategories.insert(0, 'Popular');
      }

      if (!mounted) return;
      setState(() {
        _activeSlug = resolvedSlug;
        _restaurantTitle = resolvedTitle;
        _restaurantSubtitle = resolvedCity;

        final fetchedCover = resolveMediaUrl(
          (rest?.cover?.trim().isNotEmpty == true)
              ? rest!.cover!.trim()
              : rest?.logo?.trim(),
        );
        final summaryCover = resolveMediaUrl(
          widget.restaurantSummary?.cover ?? widget.restaurantSummary?.logo,
        );

        _coverImage = (fetchedCover != null && fetchedCover.isNotEmpty)
            ? fetchedCover
            : summaryCover;

        if (rest?.rating?.avg != null) {
          _ratingAvg = rest!.rating!.avg;
          _ratingCount = rest.rating?.count ?? _ratingCount;
        }

        _deliveryFee = resolvedFee;
        _isRestaurantOpen = isOpen;
        _categories = loadedCategories;
        _allItems = loadedItems;
        _selectedCategoryIndex = loadedCategories.isEmpty
            ? 0
            : _selectedCategoryIndex.clamp(0, loadedCategories.length - 1);
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  String _initialFromName(String? rawName) {
    final clean = (rawName ?? '').trim();
    if (clean.isEmpty) return 'G';
    return clean.characters.first.toUpperCase();
  }

  Color _avatarColorForName(String name) {
    const palette = [
      primaryRed,
      darkCharcoal,
      Color(0xFF8C2D19),
      Color(0xFF3A5A40),
      Color(0xFF2B4C7E),
    ];
    final hash = name.codeUnits.fold<int>(0, (acc, code) => acc + code);
    return palette[hash % palette.length];
  }

  Future<void> _showReviewsSheet() async {
    if (_activeSlug.trim().isEmpty) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: bgCream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) {
        return FutureBuilder<RestaurantReviewsResponse>(
          future: RestaurantApiService.fetchRestaurantReviews(slug: _activeSlug),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const SizedBox(
                height: 240,
                child: Center(
                  child: CircularProgressIndicator(color: primaryRed),
                ),
              );
            }
            if (snapshot.hasError || !snapshot.hasData) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Unable to load reviews right now.',
                  style: TextStyle(fontSize: 14, color: darkCharcoal),
                ),
              );
            }
            final data = snapshot.data!;
            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.72,
              maxChildSize: 0.9,
              builder: (_, scrollController) {
                return ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 14),
                        decoration: BoxDecoration(
                          color: borderStone,
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: borderStone),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Customer Reviews',
                                style: TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w900,
                                  color: darkCharcoal,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _restaurantTitle,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: mutedText,
                                ),
                              ),
                            ],
                          ),
                          if (data.rating != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: primaryRed.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                '★ ${data.rating!.toStringAsFixed(1)} (${data.count})',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: primaryRed,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (data.reviews.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 28,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: borderStone),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Image.asset(
                              'assets/No Reviews Yet Tablet Illustration.png',
                              height: 210,
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) => const Icon(
                                Icons.rate_review_outlined,
                                size: 64,
                                color: mutedText,
                              ),
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'Be the first to order and share your feedback!',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13.5,
                                color: mutedText,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      ...data.reviews.map((rev) {
                        final displayName = rev.name.trim().isNotEmpty
                            ? rev.name.trim()
                            : 'Guest';
                        final initial = _initialFromName(displayName);
                        final badgeColor = _avatarColorForName(displayName);
                        final commentText = rev.comment?.trim() ?? '';

                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: borderStone),
                          ),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            leading: CircleAvatar(
                              radius: 22,
                              backgroundColor: badgeColor,
                              child: Text(
                                initial,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            title: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    displayName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: darkCharcoal,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFF3F4),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    '★ ${rev.rating}',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: primaryRed,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            subtitle: commentText.isNotEmpty
                                ? Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                commentText,
                                style: const TextStyle(
                                  fontSize: 14,
                                  height: 1.38,
                                  color: darkCharcoal,
                                ),
                              ),
                            )
                                : null,
                          ),
                        );
                      }),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  int get _totalCartItems =>
      _cart.values.fold(0, (sum, quantity) => sum + quantity);

  List<MenuItem> get _filteredItems {
    final query = _searchQuery.trim().toLowerCase();

    if (query.isNotEmpty) {
      return _allItems.where((item) {
        return item._lowerTitle.contains(query) ||
            item._lowerSubtitle.contains(query) ||
            item._lowerCategory.contains(query);
      }).toList();
    }

    if (_categories.isEmpty) return [];

    final safeIndex = _selectedCategoryIndex.clamp(0, _categories.length - 1);
    final selectedCategory = _categories[safeIndex];

    if (selectedCategory.toLowerCase() == 'popular') {
      return _allItems.where((item) => item.popular).toList();
    }

    return _allItems
        .where((item) => item.category == selectedCategory)
        .toList();
  }

  String get _sectionHeading {
    if (_isGlobalSearching) return 'All menu results';
    if (_categories.isEmpty) return 'Menu';
    final cat =
    _categories[_selectedCategoryIndex.clamp(0, _categories.length - 1)];
    return cat.toLowerCase() == 'popular' ? 'Popular picks' : cat;
  }

  void _incrementItem(MenuItem item) {
    setState(() => _cart[item] = (_cart[item] ?? 0) + 1);
    _notifyCartChanged();
  }

  void _decrementItem(MenuItem item) {
    setState(() {
      final currentQty = _cart[item] ?? 0;
      if (currentQty > 1) {
        _cart[item] = currentQty - 1;
      } else {
        _cart.remove(item);
      }
    });
    _notifyCartChanged();
  }

  Future<void> _openCartScreen() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CartScreen(cart: _cart),
      ),
    );
    if (!mounted) return;
    setState(() {});
    _notifyCartChanged();
  }

  Future<void> _openItemDetails(MenuItem item) async {
    final addedQty = await showItemDetailsSheet(context, item);
    if (!mounted || addedQty == null || addedQty <= 0) return;

    setState(() {
      _cart[item] = (_cart[item] ?? 0) + addedQty;
    });
    _notifyCartChanged();
  }

  Widget _buildCircleButton({
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(
        side: BorderSide(color: borderStone),
      ),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(
            icon,
            size: 18,
            color: darkCharcoal,
          ),
        ),
      ),
    );
  }

  Widget _buildSkeletonBox({
    required double height,
    double? width,
    double radius = 10,
    BoxShape shape = BoxShape.rectangle,
  }) {
    return AnimatedBuilder(
      animation: _skeletonController,
      builder: (context, _) {
        final color = Color.lerp(
          const Color(0xFFEDE8E0),
          const Color(0xFFE0D9CE),
          _skeletonController.value,
        )!;

        return Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: color,
            shape: shape,
            borderRadius:
            shape == BoxShape.circle ? null : BorderRadius.circular(radius),
          ),
        );
      },
    );
  }

  Widget _buildSkeletonGrid() {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: 4,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 0.68,
      ),
      itemBuilder: (_, _) => Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderStone),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _buildSkeletonBox(
                width: double.infinity,
                height: double.infinity,
                radius: 10,
              ),
            ),
            const SizedBox(height: 8),
            _buildSkeletonBox(width: 110, height: 14, radius: 6),
            const SizedBox(height: 6),
            _buildSkeletonBox(width: 65, height: 14, radius: 6),
          ],
        ),
      ),
    );
  }

  Widget _buildItemCard(MenuItem item) {
    final qty = _cart[item] ?? 0;
    final hasImage = item.imagePath.startsWith('http://') ||
        item.imagePath.startsWith('https://');

    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: borderStone),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openItemDetails(item),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: SizedBox(
                width: double.infinity,
                child: hasImage
                    ? Image.network(
                  item.imagePath,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    color: const Color(0xFFF3EFEA),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.fastfood_outlined,
                      color: mutedText,
                    ),
                  ),
                )
                    : Container(
                  color: const Color(0xFFF3EFEA),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.fastfood_outlined,
                    color: mutedText,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: darkCharcoal,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Rs. ${item.price}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: primaryRed,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (qty == 0)
                    SizedBox(
                      width: double.infinity,
                      height: 32,
                      child: OutlinedButton(
                        onPressed: () => _incrementItem(item),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: darkCharcoal,
                          side: const BorderSide(color: borderStone),
                          padding: EdgeInsets.zero,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: const Text(
                          'Add',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    )
                  else
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        InkWell(
                          onTap: () => _decrementItem(item),
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: bgCream,
                              borderRadius: BorderRadius.circular(7),
                              border: Border.all(color: borderStone),
                            ),
                            child: const Icon(
                              Icons.remove,
                              size: 15,
                              color: darkCharcoal,
                            ),
                          ),
                        ),
                        Text(
                          '$qty',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: darkCharcoal,
                          ),
                        ),
                        InkWell(
                          onTap: () => _incrementItem(item),
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: primaryRed,
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: const Icon(
                              Icons.add,
                              size: 15,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final displayedItems = _filteredItems;
    final totalItems = _totalCartItems;
    final bool isSearching = _isGlobalSearching;
    final hasCover = _coverImage != null &&
        (_coverImage!.startsWith('http://') ||
            _coverImage!.startsWith('https://'));
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: bgCream,
      body: SafeArea(
        child: RefreshIndicator(
          color: primaryRed,
          onRefresh: () => _loadLiveMenu(slug: _activeSlug),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            // Extra bottom padding so the last row clears the pinned bottom bar & FAB
            padding: EdgeInsets.fromLTRB(12, 10, 12, 140 + bottomInset),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _buildCircleButton(
                      icon: Icons.arrow_back,
                      onTap: () {
                        if (Navigator.canPop(context)) {
                          Navigator.pop(context);
                        } else if (widget.onOpenHomeTab != null) {
                          widget.onOpenHomeTab!();
                        }
                      },
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _restaurantTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              color: darkCharcoal,
                            ),
                          ),
                          if (_restaurantSubtitle.isNotEmpty)
                            Text(
                              _restaurantSubtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: mutedText,
                              ),
                            ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: _showReviewsSheet,
                      child: const Text(
                        'Reviews',
                        style: TextStyle(
                          color: darkCharcoal,
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        _buildCircleButton(
                          icon: Icons.shopping_bag_outlined,
                          onTap: _openCartScreen,
                        ),
                        if (totalItems > 0)
                          Positioned(
                            top: -4,
                            right: -2,
                            child: IgnorePointer(
                              child: Container(
                                padding: const EdgeInsets.all(5),
                                decoration: const BoxDecoration(
                                  color: primaryRed,
                                  shape: BoxShape.circle,
                                ),
                                constraints: const BoxConstraints(
                                  minWidth: 18,
                                  minHeight: 18,
                                ),
                                child: Text(
                                  '$totalItems',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
                if (!_isRestaurantOpen) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF3F4),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: primaryRed.withValues(alpha: 0.3),
                      ),
                    ),
                    child: const Text(
                      'This restaurant is currently closed for orders.',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: primaryRed,
                      ),
                    ),
                  ),
                ],
                if (hasCover) ...[
                  const SizedBox(height: 12),
                  Hero(
                    tag: 'restaurant_hero_$_activeSlug',
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: SizedBox(
                        height: 132,
                        width: double.infinity,
                        child: Image.network(
                          _coverImage!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ),
                ],
                if (_ratingAvg != null || _deliveryFee > 0) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      if (_ratingAvg != null)
                        Text(
                          '★ ${_ratingAvg!.toStringAsFixed(1)} ($_ratingCount)',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: darkCharcoal,
                          ),
                        ),
                      if (_ratingAvg != null && _deliveryFee > 0)
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8),
                          child: Text(
                            '·',
                            style: TextStyle(color: mutedText),
                          ),
                        ),
                      if (_deliveryFee > 0)
                        Text(
                          'Delivery Rs. $_deliveryFee',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: mutedText,
                          ),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: borderStone),
                  ),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (val) {
                      _searchDebounce?.cancel();
                      _searchDebounce = Timer(
                        const Duration(milliseconds: 150),
                            () {
                          if (!mounted) return;
                          setState(() => _searchQuery = val);
                        },
                      );
                    },
                    decoration: InputDecoration(
                      hintText: 'Search menu items...',
                      hintStyle: const TextStyle(
                        fontSize: 13,
                        color: mutedText,
                      ),
                      prefixIcon: const Icon(
                        Icons.search,
                        size: 19,
                        color: mutedText,
                      ),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                        icon: const Icon(
                          Icons.close,
                          size: 17,
                          color: mutedText,
                        ),
                        onPressed: _clearSearch,
                      )
                          : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        vertical: 13,
                      ),
                    ),
                  ),
                ),
                if (!isSearching && _categories.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 36,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _categories.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final selected = index == _selectedCategoryIndex;
                        return ChoiceChip(
                          selected: selected,
                          onSelected: (_) {
                            setState(() {
                              _selectedCategoryIndex = index;
                            });
                          },
                          label: Text(
                            _categories[index],
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: selected ? Colors.white : darkCharcoal,
                            ),
                          ),
                          selectedColor: darkCharcoal,
                          backgroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                            side: BorderSide(
                              color: selected ? darkCharcoal : borderStone,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Text(
                  _sectionHeading,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: darkCharcoal,
                  ),
                ),
                const SizedBox(height: 10),
                if (_isLoading && _allItems.isEmpty)
                  _buildSkeletonGrid()
                else if (_errorMessage != null && _allItems.isEmpty)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 32),
                      child: Column(
                        children: [
                          Text(
                            _errorMessage!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: primaryRed),
                          ),
                          const SizedBox(height: 10),
                          ElevatedButton(
                            onPressed: () {
                              _loadLiveMenu(slug: _activeSlug);
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: primaryRed,
                              foregroundColor: Colors.white,
                            ),
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (displayedItems.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 32),
                      child: Center(
                        child: Text(
                          'No items found.',
                          style: TextStyle(color: mutedText),
                        ),
                      ),
                    )
                  else
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: displayedItems.length,
                      gridDelegate:
                      const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                        childAspectRatio: 0.68,
                      ),
                      itemBuilder: (_, index) =>
                          _buildItemCard(displayedItems[index]),
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
