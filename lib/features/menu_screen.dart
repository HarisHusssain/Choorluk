import 'dart:async';

import 'package:delicious_stop/features/details_screen.dart';
import 'package:delicious_stop/features/menu_response_model.dart';
import 'package:delicious_stop/services/local_cart_storage.dart';
import 'package:delicious_stop/services/menu_api_services.dart';
import 'package:delicious_stop/services/restaurant_api_service.dart';
import 'package:flutter/material.dart';
import 'cart_screen.dart';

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
    _ratingAvg = summary?.rating.avg ?? MenuApiService.activeRestaurantRatingAvg;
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

  Future<void> _loadLiveMenu({String? slug, bool clearExisting = false}) async {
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

  Future<void> _showReviewsSheet() async {
    if (_activeSlug.isEmpty) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) {
        return FutureBuilder<RestaurantReviewsResponse>(
          future: RestaurantApiService.fetchRestaurantReviews(slug: _activeSlug),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const SizedBox(
                height: 220,
                child:
                Center(child: CircularProgressIndicator(color: primaryRed)),
              );
            }
            if (snapshot.hasError || !snapshot.hasData) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Text('Unable to load reviews right now.'),
              );
            }
            final data = snapshot.data!;
            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.65,
              maxChildSize: 0.88,
              builder: (_, scrollController) {
                return ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.all(20),
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Customer Reviews',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                            color: darkCharcoal,
                          ),
                        ),
                        if (data.rating != null)
                          Text(
                            '★ ${data.rating!.toStringAsFixed(1)} (${data.count})',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: primaryRed,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    ...data.reviews.map(
                          (rev) => Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  rev.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: darkCharcoal,
                                  ),
                                ),
                                Text(
                                  '★ ${rev.rating}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: primaryRed,
                                  ),
                                ),
                              ],
                            ),
                            if (rev.comment != null &&
                                rev.comment!.trim().isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                rev.comment!.trim(),
                                style: const TextStyle(
                                    fontSize: 13, color: mutedText),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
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
    return _allItems.where((item) => item.category == selectedCategory).toList();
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
      MaterialPageRoute(builder: (_) => CartScreen(cart: _cart)),
    );
    if (!mounted) return;
    setState(() {});
    _notifyCartChanged();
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
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 0.72,
      ),
      itemBuilder: (_, _) => Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderStone),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _buildSkeletonBox(
                  width: double.infinity, height: double.infinity, radius: 12),
            ),
            const SizedBox(height: 10),
            _buildSkeletonBox(width: 110, height: 14, radius: 6),
            const SizedBox(height: 6),
            _buildSkeletonBox(width: 65, height: 14, radius: 6),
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
    final resolvedCover = resolveMediaUrl(_coverImage);
    final hasCover = resolvedCover != null &&
        (resolvedCover.startsWith('http://') ||
            resolvedCover.startsWith('https://'));
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: bgCream,
      body: SafeArea(
        child: RefreshIndicator(
          color: primaryRed,
          onRefresh: () => _loadLiveMenu(slug: _activeSlug),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(12, 10, 12, 120 + bottomInset),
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
                                child: Text(
                                  '$totalItems',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: SizedBox(
                    width: double.infinity,
                    height: 128,
                    child: hasCover
                        ? Image.network(
                      resolvedCover,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => _defaultBannerBox(),
                    )
                        : _defaultBannerBox(),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: _isRestaurantOpen
                            ? const Color(0xFFE7F6EC)
                            : const Color(0xFFFCE9EB),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        _isRestaurantOpen ? 'Open' : 'Closed',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: _isRestaurantOpen
                              ? const Color(0xFF157347)
                              : primaryRed,
                        ),
                      ),
                    ),
                    if (_ratingAvg != null)
                      Text(
                        '★ ${_ratingAvg!.toStringAsFixed(1)} ($_ratingCount)',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: darkCharcoal,
                        ),
                      ),
                    if (_deliveryFee > 0)
                      Text(
                        'Delivery fee PKR $_deliveryFee',
                        style: const TextStyle(
                          fontSize: 12,
                          color: mutedText,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(25),
                    border: Border.all(
                      color: isSearching
                          ? primaryRed.withValues(alpha: 0.45)
                          : borderStone,
                    ),
                  ),
                  child: TextField(
                    controller: _searchController,
                    enabled: !_isLoading,
                    onChanged: (value) {
                      _searchDebounce?.cancel();
                      _searchDebounce = Timer(
                        const Duration(milliseconds: 200),
                            () {
                          if (!mounted) return;
                          if (_searchQuery != value) {
                            setState(() => _searchQuery = value);
                          }
                        },
                      );
                    },
                    decoration: InputDecoration(
                      hintText: 'Search this menu',
                      hintStyle:
                      const TextStyle(color: mutedText, fontSize: 13.5),
                      prefixIcon: Icon(
                        Icons.search,
                        color: isSearching ? primaryRed : mutedText,
                        size: 20,
                      ),
                      suffixIcon:
                      _searchController.text.isNotEmpty || isSearching
                          ? IconButton(
                        icon: const Icon(Icons.close,
                            size: 18, color: mutedText),
                        onPressed: _clearSearch,
                      )
                          : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                if (!_isLoading && _categories.isNotEmpty)
                  SizedBox(
                    height: 38,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _categories.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final isSelected =
                            !isSearching && index == _selectedCategoryIndex;
                        return GestureDetector(
                          onTap: () {
                            _searchDebounce?.cancel();
                            setState(() {
                              _selectedCategoryIndex = index;
                              if (isSearching) {
                                _searchController.clear();
                                _searchQuery = '';
                              }
                            });
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 9),
                            decoration: BoxDecoration(
                              color: isSelected ? darkCharcoal : Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color:
                                isSelected ? darkCharcoal : borderStone,
                              ),
                            ),
                            child: Text(
                              _categories[index],
                              style: TextStyle(
                                color:
                                isSelected ? Colors.white : darkCharcoal,
                                fontWeight: FontWeight.w700,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 16),
                if (_isLoading)
                  _buildSkeletonGrid()
                else if (_errorMessage != null && _allItems.isEmpty)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      child: Column(
                        children: [
                          Text(
                            _errorMessage!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: darkCharcoal),
                          ),
                          const SizedBox(height: 12),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: primaryRed,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: () => _loadLiveMenu(
                              slug: _activeSlug,
                              clearExisting: true,
                            ),
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  )
                else ...[
                    Text(
                      _sectionHeading,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: darkCharcoal,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (displayedItems.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 32),
                        child: Center(
                          child: Text(
                            'No items available here right now.',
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
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          childAspectRatio: 0.72,
                        ),
                        itemBuilder: (_, index) =>
                            _buildFoodCard(displayedItems[index]),
                      ),
                  ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _defaultBannerBox() {
    return Container(
      color: darkCharcoal,
      padding: const EdgeInsets.all(16),
      alignment: Alignment.bottomLeft,
      child: Text(
        _restaurantTitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 20,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }

  Widget _buildCircleButton(
      {required IconData icon, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: borderStone),
        ),
        child: Icon(icon, color: darkCharcoal, size: 18),
      ),
    );
  }

  Widget _buildItemThumbnail(String imagePath) {
    final trimmed = (resolveMediaUrl(imagePath) ?? imagePath).trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return Image.network(
        trimmed,
        width: double.infinity,
        fit: BoxFit.cover,
        cacheWidth: 400,
        errorBuilder: (_, _, _) => _buildFallbackThumbnail(),
      );
    }
    if (trimmed.startsWith('assets/')) {
      return Image.asset(
        trimmed,
        width: double.infinity,
        fit: BoxFit.cover,
        cacheWidth: 400,
        errorBuilder: (_, _, _) => _buildFallbackThumbnail(),
      );
    }
    return _buildFallbackThumbnail();
  }

  Widget _buildFallbackThumbnail() {
    return Container(
      color: const Color(0xFFF3EFEA),
      child: const Center(
        child: Icon(Icons.fastfood, color: primaryRed, size: 28),
      ),
    );
  }

  Widget _buildFoodCard(MenuItem item) {
    final int quantity = _cart[item] ?? 0;

    return GestureDetector(
      onTap: () async {
        final int? addedQty = await showItemDetailsSheet(context, item);
        if (!mounted) return;
        if (addedQty != null && addedQty > 0) {
          setState(() => _cart[item] = (_cart[item] ?? 0) + addedQty);
          _notifyCartChanged();
        }
      },
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderStone),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: _buildItemThumbnail(item.imagePath),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 13.5,
                color: darkCharcoal,
              ),
            ),
            Text(
              item.subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5, color: mutedText),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'PKR ${item.price}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                    color: darkCharcoal,
                  ),
                ),
                quantity == 0
                    ? GestureDetector(
                  onTap: () => _incrementItem(item),
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: const BoxDecoration(
                      color: primaryRed,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.add,
                        color: Colors.white, size: 17),
                  ),
                )
                    : Container(
                  height: 28,
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: darkCharcoal,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      GestureDetector(
                        onTap: () => _decrementItem(item),
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.remove,
                              size: 13, color: darkCharcoal),
                        ),
                      ),
                      Padding(
                        padding:
                        const EdgeInsets.symmetric(horizontal: 7),
                        child: Text(
                          '$quantity',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => _incrementItem(item),
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.add,
                              size: 13, color: darkCharcoal),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}