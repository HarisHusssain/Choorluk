import 'dart:async';

import 'package:flutter/material.dart';
import 'cart_screen.dart';
import 'package:delicious_stop/features/details_screen.dart';
import 'package:delicious_stop/features/menu_response_model.dart';
import 'package:delicious_stop/services/local_cart_storage.dart';
import 'package:delicious_stop/services/menu_api_services.dart';
import 'package:delicious_stop/services/restaurant_api_service.dart';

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
  })  : _lowerTitle = title.toLowerCase(),
        _lowerSubtitle = subtitle.toLowerCase(),
        _lowerCategory = category.toLowerCase();

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is MenuItem && other.id == id);

  @override
  int get hashCode => id.hashCode;
}

class MenuScreen extends StatefulWidget {
  final Map<MenuItem, int>? initialCart;
  final int initialCategoryIndex;
  final String? restaurantSlug;
  final String? initialSearchQuery;
  final VoidCallback? onCartUpdated;
  final VoidCallback? onOpenHomeTab;

  const MenuScreen({
    super.key,
    this.initialCart,
    this.initialCategoryIndex = 0,
    this.restaurantSlug,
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
  static const Color primaryRed = Color(0xFFD81330);
  static const Color borderStone = Color(0xFFE8E1D9);

  List<String> _categories = [];
  List<MenuItem> _allItems = [];
  bool _isLoading = true;
  bool _isRestaurantOpen = true;
  String? _errorMessage;
  late String _activeSlug;

  late int _selectedCategoryIndex;
  String _searchQuery = '';
  Timer? _searchDebounce;
  late final TextEditingController _searchController;
  late final Map<MenuItem, int> _cart;
  late final AnimationController _skeletonController;

  bool get _isGlobalSearching => _searchQuery.trim().isNotEmpty;

  String _resolveSlugFromWidgetOrService() {
    final fromWidget = widget.restaurantSlug?.trim() ?? '';
    if (fromWidget.isNotEmpty) return fromWidget;
    return MenuApiService.activeRestaurantSlug;
  }

  @override
  void initState() {
    super.initState();
    _selectedCategoryIndex = widget.initialCategoryIndex;
    _cart = widget.initialCart ?? {};
    _activeSlug = _resolveSlugFromWidgetOrService();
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
    final nextSlug = _resolveSlugFromWidgetOrService();
    if (nextSlug != _activeSlug) {
      _activeSlug = nextSlug;
      _selectedCategoryIndex = widget.initialCategoryIndex;
      _loadLiveMenu(slug: _activeSlug, clearExisting: true);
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
      setState(() {
        _searchQuery = '';
      });
    }
  }

  void _notifyCartChanged() {
    LocalCartStorage.saveCart(_cart);
    widget.onCartUpdated?.call();
  }

  String _resolveLocalAsset(String title, String category) {
    final t = title.toLowerCase();
    final c = category.toLowerCase();

    if (c.contains('burger deal')) {
      if (t.contains('1')) return 'assets/1785489624_Deal1.jpg';
      if (t.contains('2')) return 'assets/1785489681_Deal2.jpg';
      if (t.contains('3')) return 'assets/1785490077_Deal3.jpg';
      if (t.contains('4')) return 'assets/1785490199_Deal4.jpg';
      if (t.contains('5')) return 'assets/1785490254_Deal5.jpg';
      if (t.contains('6')) return 'assets/1785490592_Deal6.jpg';
      if (t.contains('7')) return 'assets/1785490953_Deal7.jpg';
      if (t.contains('8')) return 'assets/1785490982_Deal8.jpg';
    }

    if (c.contains('pizza') && c.contains('deal')) {
      if (t.contains('1')) return 'assets/1785499726_Deal1.jpg';
      if (t.contains('2')) return 'assets/1785499771_Deal2.jpg';
      if (t.contains('3')) return 'assets/1785499807_Deal3.jpg';
      if (t.contains('4')) return 'assets/1785499848_Deal4.jpg';
    }

    if (t.contains('tower')) return 'assets/1785404819_Tower_Burger_Chicken.jpg';
    if (t.contains('double zinger')) {
      return 'assets/1785404585_Double_Zinger_Chicken_Burger.jpg';
    }
    if (t.contains('zinger')) {
      return 'assets/1785404787_Zinger_with_Cheese_Chicken_Burger.jpg';
    }
    if (t.contains('double crispy')) {
      return 'assets/1785404569_Double_Crispy_Patty_Chicken_Burger.jpg';
    }
    if (t.contains('burger')) {
      return 'assets/1785404528_Crispy_Pattay_Chicken_Burger.jpg';
    }

    if (t.contains('crown')) return 'assets/1785421732_Crown_Crust_Pizza.jpg';
    if (t.contains('tikka')) return 'assets/1785426988_Chicken_Tikka.jpg';
    if (t.contains('fajita')) return 'assets/1785426398_Fajita.jpg';
    if (t.contains('pepperoni')) return 'assets/1785424291_Peproni.jpg';
    if (t.contains('cheese lover')) return 'assets/1785426044_Cheese_Lover.jpg';
    if (t.contains('lasagna')) return 'assets/1785426733_Lasania.jpg';
    if (t.contains('calzone')) return 'assets/1785422220_Calzone.jpg';
    if (t.contains('pizza')) {
      return 'assets/1785421480_Delicious_Special_Pizza.jpg';
    }

    if (t.contains('buffalo')) return 'assets/1785432646_Hot_Buffalo_Wings.jpg';
    if (t.contains('honey')) return 'assets/1785432841_Honey_Wings.jpg';
    if (t.contains('bbq wing')) return 'assets/1785433140_BBQ_Wings.jpg';
    if (t.contains('wing')) return 'assets/1785430893_Wings_Chicken.jpg';
    if (t.contains('strip')) return 'assets/1785434341_Chicken_Strips.jpg';
    if (t.contains('pizza fries')) return 'assets/1785437232_Pizza_Fries.jpg';
    if (t.contains('mayo fries')) return 'assets/1785436875_Mayo.jpg';
    if (t.contains('fries')) return 'assets/1785436681_Plane.jpg';
    if (t.contains('shawarma')) return 'assets/1785414007_Chicken_Shawarma.jpg';
    if (t.contains('paratha')) return 'assets/1785414026_Paratha_Roll.jpg';
    if (t.contains('wrap') || t.contains('roll')) {
      return 'assets/1785413974_Zinger_Wrap.jpg';
    }
    if (t.contains('alfredo')) return 'assets/1785506335_Alfredo.jpg';
    if (t.contains('pasta')) return 'assets/1785507623_Creamy.jpg';
    if (t.contains('chow mein')) {
      return 'assets/1785493538_Chicken_Chow_Main.jpg';
    }
    if (t.contains('fried rice')) return 'assets/1785493556_Fried_Rice.jpg';
    if (t.contains('pulao')) return 'assets/1790438103_Kabuli1.jpg';
    if (t.contains('platter')) return 'assets/1790440542_Regular_Platter.jpg';
    if (t.contains('soup')) return 'assets/1785473034_Special.jpg';
    if (t.contains('oreo')) return 'assets/1792513884_OreaShake.jpg';
    if (t.contains('shake')) return 'assets/1792513961_BlueBerry.jpg';
    if (t.contains('kahwa') || t.contains('green tea')) {
      return 'assets/1788363377_01_Green_Tea_Delicious_Stop_4K.jpg';
    }
    if (t.contains('tea') || t.contains('chai')) {
      return 'assets/1788363470_02_Doodh_Patti_Tea_Delicious_Stop_4K.jpg';
    }
    if (t.contains('ice cream')) {
      return 'assets/1792871950_soft_ice_Cream_edited.jpg';
    }
    if (t.contains('pepsi')) return 'assets/1785598250_Pepsi_345ml.jpg';
    if (t.contains('cola') || t.contains('coke')) {
      return 'assets/1785602800_Cola_345ml.jpg';
    }
    if (t.contains('7up')) return 'assets/1785602976_7up_345ml.jpg';
    if (t.contains('sprite')) return 'assets/1785606421_Sprite_345ml.jpg';
    if (t.contains('sting')) return 'assets/1785607371_String_500ml.jpg';

    return '';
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
        allowAutoResolve: false,
      );
      final data = response.data;
      final bool isOpen = data?.restaurant?.isOpen ?? false;

      final rawCategories = (data?.categories ?? [])
          .where((cat) => cat.id != 15 && cat.name != 'Services')
          .toList();

      final List<String> loadedCategories = [];
      final List<MenuItem> loadedItems = [];

      for (final cat in rawCategories) {
        final String catName = cat.name ?? 'Menu';
        loadedCategories.add(catName);

        for (final apiItem in (cat.items ?? [])) {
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

          final String? apiImage = apiItem.image?.trim();
          loadedItems.add(
            MenuItem(
              id: '${targetSlug}_${apiItem.id ?? 0}',
              title: apiItem.name ?? 'Item',
              subtitle: desc.isNotEmpty ? desc : catName,
              price: apiItem.price ?? 0,
              category: catName,
              imagePath: (apiImage != null && apiImage.isNotEmpty)
                  ? apiImage
                  : _resolveLocalAsset(apiItem.name ?? '', catName),
              ingredients: isDealItem ? const [] : parsedList,
              dealItems: isDealItem ? parsedList : const [],
              isDeal: isDealItem,
              popular: apiItem.popular ?? false,
            ),
          );
        }
      }

      if (!mounted || targetSlug != _activeSlug) return;
      setState(() {
        _isRestaurantOpen = isOpen;
        _categories = loadedCategories;
        _allItems = loadedItems;
        _selectedCategoryIndex = loadedCategories.isEmpty
            ? 0
            : _selectedCategoryIndex.clamp(0, loadedCategories.length - 1);
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted || targetSlug != _activeSlug) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  Future<void> _showReviewsSheet() async {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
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
                  style: TextStyle(color: darkCharcoal),
                ),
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
                    ...data.stars.entries.map((entry) {
                      final total = data.count > 0 ? data.count : 1;
                      final ratio = (entry.value / total).clamp(0.0, 1.0);
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 36,
                              child: Text(
                                '${entry.key} ★',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Expanded(
                              child: LinearProgressIndicator(
                                value: ratio,
                                color: primaryRed,
                                backgroundColor: const Color(0xFFEDE8E0),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${entry.value}',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade600,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                    const Divider(height: 24),
                    if (data.reviews.isEmpty)
                      const Text(
                        'No reviews yet.',
                        style: TextStyle(color: Colors.grey),
                      )
                    else
                      ...data.reviews.map(
                            (rev) => Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                MainAxisAlignment.spaceBetween,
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
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: Colors.grey.shade700,
                                  ),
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

    return _allItems
        .where((item) => item.category == selectedCategory)
        .toList();
  }

  String get _sectionHeading {
    if (_isGlobalSearching) {
      return 'All menu results';
    }
    if (_categories.isEmpty) return 'Menu';
    return _categories[_selectedCategoryIndex.clamp(0, _categories.length - 1)];
  }

  String get _sectionSubtitle {
    if (_isGlobalSearching) {
      return 'Searching across all categories for "${_searchQuery.trim()}"';
    }
    return 'Choose your favourites to get started';
  }

  void _incrementItem(MenuItem item) {
    setState(() {
      _cart[item] = (_cart[item] ?? 0) + 1;
    });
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
        builder: (context) => CartScreen(cart: _cart),
      ),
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
      builder: (context, child) {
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

  Widget _buildSkeletonCategories() {
    const widths = [86.0, 104.0, 92.0, 110.0];
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: widths.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) => _buildSkeletonBox(
          width: widths[index],
          height: 40,
          radius: 20,
        ),
      ),
    );
  }

  Widget _buildSkeletonGrid() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSkeletonBox(width: 140, height: 20, radius: 8),
        const SizedBox(height: 6),
        _buildSkeletonBox(width: 210, height: 13, radius: 6),
        const SizedBox(height: 14),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: 6,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 0.72,
          ),
          itemBuilder: (context, index) {
            return Container(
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
                      width: double.infinity,
                      height: double.infinity,
                      radius: 12,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _buildSkeletonBox(width: 115, height: 14, radius: 6),
                  const SizedBox(height: 6),
                  _buildSkeletonBox(width: 85, height: 11, radius: 6),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildSkeletonBox(width: 58, height: 14, radius: 6),
                      _buildSkeletonBox(
                        width: 32,
                        height: 32,
                        shape: BoxShape.circle,
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final displayedItems = _filteredItems;
    final totalItems = _totalCartItems;
    final bool isSearching = _isGlobalSearching;

    return Scaffold(
      backgroundColor: bgCream,
      body: SafeArea(
        child: RefreshIndicator(
          color: primaryRed,
          onRefresh: () => _loadLiveMenu(slug: _activeSlug),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              10,
              12,
              10,
              totalItems > 0 ? 100 : 20,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        _buildCircleButton(
                          icon: Icons.home_outlined,
                          iconColor: darkCharcoal,
                          onTap: () {
                            if (widget.onOpenHomeTab != null) {
                              widget.onOpenHomeTab!();
                            } else {
                              Navigator.popUntil(
                                context,
                                    (route) => route.isFirst,
                              );
                            }
                          },
                        ),
                        const SizedBox(width: 12),
                        RichText(
                          text: const TextSpan(
                            text: 'CHOORLUK',
                            style: TextStyle(
                              color: darkCharcoal,
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.5,
                            ),
                            children: [
                              TextSpan(
                                text: '.',
                                style: TextStyle(color: primaryRed),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        TextButton.icon(
                          onPressed: _showReviewsSheet,
                          icon: const Icon(
                            Icons.star_rounded,
                            color: primaryRed,
                            size: 18,
                          ),
                          label: const Text(
                            'Reviews',
                            style: TextStyle(
                              color: darkCharcoal,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            _buildCircleButton(
                              icon: Icons.shopping_cart_outlined,
                              iconColor: darkCharcoal,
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
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  height: 135,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: darkCharcoal,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'CHOORLUK',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        MenuApiService.activeRestaurantName,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!_isLoading &&
                    _errorMessage == null &&
                    !_isRestaurantOpen)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: 12),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: primaryRed.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: primaryRed.withValues(alpha: 0.3),
                      ),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.info_outline,
                          color: primaryRed,
                          size: 18,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Restaurant is currently offline for app orders.',
                            style: TextStyle(
                              color: primaryRed,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 16),
                if (_isLoading)
                  _buildSkeletonCategories()
                else
                  SizedBox(
                    height: 40,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _categories.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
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
                          child: AnimatedOpacity(
                            duration: const Duration(milliseconds: 180),
                            opacity: isSearching ? 0.55 : 1.0,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: isSelected ? darkCharcoal : Colors.white,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: isSelected
                                      ? darkCharcoal
                                      : borderStone,
                                ),
                              ),
                              child: Text(
                                _categories[index],
                                style: TextStyle(
                                  color:
                                  isSelected ? Colors.white : darkCharcoal,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 16),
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
                      hintText: 'Search full menu...',
                      hintStyle: TextStyle(
                        color: Colors.grey.shade500,
                        fontSize: 14,
                      ),
                      prefixIcon: Icon(
                        Icons.search,
                        color: isSearching ? primaryRed : Colors.grey.shade500,
                        size: 20,
                      ),
                      suffixIcon:
                      _searchController.text.isNotEmpty || isSearching
                          ? IconButton(
                        tooltip: 'Clear search',
                        icon: Icon(
                          Icons.close,
                          color: Colors.grey.shade600,
                          size: 18,
                        ),
                        onPressed: _clearSearch,
                      )
                          : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                if (_isLoading)
                  _buildSkeletonGrid()
                else if (_errorMessage != null && _allItems.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 48),
                    child: Center(
                      child: Column(
                        children: [
                          const Icon(
                            Icons.wifi_off,
                            size: 42,
                            color: primaryRed,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _errorMessage!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: darkCharcoal),
                          ),
                          const SizedBox(height: 14),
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
                        fontWeight: FontWeight.bold,
                        color: darkCharcoal,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _sectionSubtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (displayedItems.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 40),
                        child: Center(
                          child: Column(
                            children: [
                              Icon(
                                Icons.search_off,
                                size: 40,
                                color: Colors.grey.shade400,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                isSearching
                                    ? 'No items found for "${_searchQuery.trim()}"'
                                    : 'No items available in this category.',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: darkCharcoal,
                                ),
                              ),
                              if (isSearching) ...[
                                const SizedBox(height: 12),
                                TextButton(
                                  onPressed: _clearSearch,
                                  child: const Text(
                                    'Clear search',
                                    style: TextStyle(
                                      color: primaryRed,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ],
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
                        itemBuilder: (context, index) {
                          return _buildFoodCard(displayedItems[index]);
                        },
                      ),
                  ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCircleButton({
    required IconData icon,
    required Color iconColor,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: borderStone),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Icon(icon, color: iconColor, size: 20),
      ),
    );
  }

  Widget _buildItemThumbnail(String imagePath) {
    if (imagePath.startsWith('http://') || imagePath.startsWith('https://')) {
      return Image.network(
        imagePath,
        width: double.infinity,
        fit: BoxFit.cover,
        cacheWidth: 400,
        errorBuilder: (_, _, _) => _buildFallbackThumbnail(),
      );
    }
    if (imagePath.isNotEmpty) {
      return Image.asset(
        imagePath,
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
      color: Colors.grey.shade200,
      child: const Center(
        child: Icon(Icons.fastfood, color: primaryRed, size: 32),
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
          setState(() {
            _cart[item] = (_cart[item] ?? 0) + addedQty;
          });
          _notifyCartChanged();
        }
      },
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderStone),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: _buildItemThumbnail(item.imagePath),
                    ),
                  ),
                  if (item.popular || item.isDeal)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: item.isDeal ? primaryRed : darkCharcoal,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          item.isDeal ? 'Deal' : 'Popular',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 14,
                color: darkCharcoal,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              item.subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey.shade600,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Rs ${item.price}',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: darkCharcoal,
                  ),
                ),
                quantity == 0
                    ? GestureDetector(
                  onTap: () => _incrementItem(item),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: const BoxDecoration(
                      color: primaryRed,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.add,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                )
                    : Container(
                  height: 30,
                  padding: const EdgeInsets.symmetric(horizontal: 3),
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
                          width: 24,
                          height: 24,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.remove,
                            size: 14,
                            color: darkCharcoal,
                          ),
                        ),
                      ),
                      Padding(
                        padding:
                        const EdgeInsets.symmetric(horizontal: 8),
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
                          width: 24,
                          height: 24,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.add,
                            size: 14,
                            color: darkCharcoal,
                          ),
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