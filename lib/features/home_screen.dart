import 'dart:async';

import 'package:delicious_stop/features/hero_banner.dart';
import 'package:delicious_stop/features/main_navigation_screen.dart';
import 'package:delicious_stop/features/menu_screen.dart';
import 'package:delicious_stop/features/restaurants_screen.dart';
import 'package:delicious_stop/features/todays_deals.dart';
import 'package:delicious_stop/services/local_cart_storage.dart';
import 'package:delicious_stop/services/menu_api_services.dart';
import 'package:delicious_stop/services/restaurant_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class HomeScreen extends StatefulWidget {
  final Map<MenuItem, int>? cart;
  final VoidCallback? onCartUpdated;
  final VoidCallback? onOpenMenuTab;
  final VoidCallback? onOpenCartTab;

  const HomeScreen({
    super.key,
    this.cart,
    this.onCartUpdated,
    this.onOpenMenuTab,
    this.onOpenCartTab,
  });

  @override
  State<HomeScreen> createState() => HomeScreenState();
}

class HomeScreenState extends State<HomeScreen> {
  static const Color bgCream = Color(0xFFFAF8F5);
  static const Color darkCharcoal = Color(0xFF1C1815);
  static const Color mutedText = Color(0xFF665D55);
  static const Color primaryRed = Color(0xFFD81330);
  static const Color borderStone = Color(0xFFE8E1D9);

  static const Set<String> _knownSectionKeys = {
    'top_city',
    'top_rated',
    'top_picks',
    'most_ordered',
    'new_items',
    'low_cost',
    'budget_restaurants',
    'new_restaurants',
  };

  late final Map<MenuItem, int> _cart;
  final GlobalKey<HeroBannerState> _heroKey = GlobalKey<HeroBannerState>();
  final GlobalKey<TodaysDealsGridState> _dealsKey =
  GlobalKey<TodaysDealsGridState>();
  final TextEditingController _searchController = TextEditingController();

  List<RestaurantSummary> _restaurants = [];
  List<HomeSection> _homeSections = [];
  List<CitySummary> _cities = [];
  String _locationLabel = '';
  String? _activeCity;
  String _searchQuery = '';

  bool _isLoadingRestaurants = true;
  String? _restaurantsError;

  @override
  void initState() {
    super.initState();
    _cart = widget.cart ?? {};
    _initDynamicFeed();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _initDynamicFeed() async {
    await _loadCities();
    await _loadHomeFeed();
    await _loadRestaurants();
  }

  Future<void> refreshStatusSilently() async {
    await Future.wait([
      _loadRestaurants(silent: true),
      _loadHomeFeed(),
    ]);
    _heroKey.currentState?.reload();
    _dealsKey.currentState?.reload();
  }

  Future<void> _loadCities() async {
    try {
      final cities = await RestaurantApiService.fetchCities();
      if (!mounted) return;
      if (cities.isNotEmpty) {
        setState(() {
          _cities = cities;
          if (_locationLabel.isEmpty) {
            _locationLabel = cities.first.name;
            _activeCity ??= cities.first.name;
          }
        });
      }
    } catch (_) {}
  }

  Future<void> _loadHomeFeed() async {
    try {
      final feed = await RestaurantApiService.fetchHome(city: _activeCity);
      if (!mounted) return;

      final filteredSections = feed.sections
          .where(
            (s) =>
        s.items.isNotEmpty &&
            (s.key.isEmpty || _knownSectionKeys.contains(s.key)),
      )
          .toList();

      final apiCity = feed.city?.trim();

      setState(() {
        if (apiCity != null && apiCity.isNotEmpty) {
          _activeCity = apiCity;
          if (_locationLabel.isEmpty) {
            _locationLabel = apiCity;
          }
        }
        _homeSections = filteredSections;
      });
    } catch (_) {}
  }

  Future<void> _loadRestaurants({bool silent = false}) async {
    final bool showSpinner = !silent && _restaurants.isEmpty;
    if (showSpinner) {
      setState(() {
        _isLoadingRestaurants = true;
        _restaurantsError = null;
      });
    } else if (!silent) {
      setState(() {
        _restaurantsError = null;
      });
    }

    try {
      final list = await RestaurantApiService.fetchRestaurants(
        city: _activeCity,
      );
      if (!mounted) return;
      setState(() {
        _restaurants = list;
        _isLoadingRestaurants = false;
        _restaurantsError = null;
      });
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        if (!silent) {
          _restaurantsError =
          'Request timed out. Please check your connection and tap Retry.';
        }
        _isLoadingRestaurants = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        if (!silent) {
          _restaurantsError =
          'Unable to load restaurants right now. Please tap Retry.';
        }
        _isLoadingRestaurants = false;
      });
    }
  }

  void _showLocationPickerSheet() {
    final options = _cities
        .map((c) => c.name.trim())
        .where((n) => n.isNotEmpty)
        .toSet()
        .toList();

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Select area',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: darkCharcoal,
                  ),
                ),
                const SizedBox(height: 8),
                if (options.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'No areas available right now.',
                      style: TextStyle(fontSize: 13, color: mutedText),
                    ),
                  )
                else
                  ...options.map((area) {
                    final selected = area == _locationLabel;
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.location_on_outlined,
                        color: selected ? primaryRed : mutedText,
                      ),
                      title: Text(
                        area,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight:
                          selected ? FontWeight.w700 : FontWeight.w500,
                          color: darkCharcoal,
                        ),
                      ),
                      trailing: selected
                          ? const Icon(Icons.check_circle, color: primaryRed)
                          : null,
                      onTap: () {
                        Navigator.pop(ctx);
                        setState(() {
                          _locationLabel = area;
                          _activeCity = area;
                        });
                        _loadRestaurants();
                        _loadHomeFeed();
                      },
                    );
                  }),
              ],
            ),
          ),
        );
      },
    );
  }

  RestaurantSummary? _findRestaurantBySlug(String? slug) {
    final target = slug?.trim() ?? '';
    if (target.isEmpty) return null;
    for (final r in _restaurants) {
      if (r.slug == target) return r;
    }
    for (final section in _homeSections) {
      if (section.type != 'restaurants') continue;
      for (final entry in section.items) {
        if (entry is RestaurantSummary && entry.slug == target) {
          return entry;
        }
      }
    }
    return null;
  }

  Future<void> _openRestaurantMenu({
    String? restaurantSlug,
    String? restaurantName,
    RestaurantSummary? summary,
    int categoryIndex = 0,
    String? initialSearch,
  }) async {
    RestaurantSummary? resolvedSummary =
        summary ?? _findRestaurantBySlug(restaurantSlug);

    String slug = (restaurantSlug?.trim().isNotEmpty == true)
        ? restaurantSlug!.trim()
        : (resolvedSummary?.slug.trim().isNotEmpty == true
        ? resolvedSummary!.slug.trim()
        : MenuApiService.activeRestaurantSlug);

    if (slug.isEmpty) {
      slug = await MenuApiService.resolveAvailableRestaurantSlug(
        city: _activeCity,
      );
      resolvedSummary ??= _findRestaurantBySlug(slug);
    }

    if (slug.isEmpty) return;

    final name = (restaurantName?.trim().isNotEmpty == true)
        ? restaurantName!.trim()
        : (resolvedSummary?.name.trim().isNotEmpty == true
        ? resolvedSummary!.name.trim()
        : slug);

    MenuApiService.setActiveRestaurant(
      slug: slug,
      name: name,
      city: resolvedSummary?.city ?? _locationLabel,
      isOpen: resolvedSummary?.isOpen ?? true,
      ratingAvg: resolvedSummary?.rating.avg,
      ratingCount: resolvedSummary?.rating.count ?? 0,
      deliveryFee: resolvedSummary?.deliveryFee ?? 0,
      cover: resolvedSummary?.cover ?? resolvedSummary?.logo,
    );

    if (!mounted) return;
    final mainNav =
    context.findAncestorStateOfType<MainNavigationScreenState>();
    if (mainNav != null) {
      mainNav.openRestaurantMenu(
        restaurantSlug: slug,
        restaurantName: name,
        categoryIndex: categoryIndex,
        initialSearch: initialSearch,
      );
      return;
    }

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => MenuScreen(
          initialCart: _cart,
          initialCategoryIndex: categoryIndex,
          restaurantSlug: slug,
          restaurantSummary: resolvedSummary,
          initialSearchQuery: initialSearch,
          onCartUpdated: () {
            if (!mounted) return;
            setState(() {});
            LocalCartStorage.saveCart(_cart);
            widget.onCartUpdated?.call();
          },
          onOpenHomeTab: () {
            Navigator.popUntil(context, (route) => route.isFirst);
          },
        ),
      ),
    );
    if (!mounted) return;
    setState(() {});
    LocalCartStorage.saveCart(_cart);
    widget.onCartUpdated?.call();
  }

  Future<void> _openRestaurantsScreen() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => RestaurantsScreen(
          city: _activeCity,
          initialRestaurants: _restaurants,
          cart: _cart,
          onCartUpdated: () {
            if (!mounted) return;
            setState(() {});
            LocalCartStorage.saveCart(_cart);
            widget.onCartUpdated?.call();
          },
          onOpenHomeTab: () {
            Navigator.popUntil(context, (route) => route.isFirst);
          },
        ),
      ),
    );
    if (!mounted) return;
    setState(() {});
    LocalCartStorage.saveCart(_cart);
    widget.onCartUpdated?.call();
  }

  void _onSelectRestaurant(RestaurantSummary restaurant) {
    if (!restaurant.isOpen) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor: darkCharcoal,
            content: Text('${restaurant.name} is currently closed.'),
          ),
        );
      return;
    }

    _openRestaurantMenu(
      restaurantSlug: restaurant.slug,
      restaurantName: restaurant.name,
      summary: restaurant,
    );
  }

  void _addToCart(MenuItem item) {
    setState(() {
      _cart[item] = (_cart[item] ?? 0) + 1;
    });
    LocalCartStorage.saveCart(_cart);
    widget.onCartUpdated?.call();
  }

  void _decrementFromCart(MenuItem item) {
    final current = _cart[item] ?? 0;
    if (current <= 0) return;

    setState(() {
      if (current == 1) {
        _cart.remove(item);
      } else {
        _cart[item] = current - 1;
      }
    });
    LocalCartStorage.saveCart(_cart);
    widget.onCartUpdated?.call();
  }

  String _formatPkr(int amount) {
    final formatted = amount.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (m) => '${m[1]},',
    );
    return 'PKR $formatted';
  }

  List<RestaurantSummary> get _filteredRestaurants {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return _restaurants;
    return _restaurants.where((r) {
      return r.name.toLowerCase().contains(q) ||
          r.city.toLowerCase().contains(q);
    }).toList();
  }

  List<DishItemCard> get _mostOrderedDishes {
    final q = _searchQuery.trim().toLowerCase();
    final List<DishItemCard> prioritized = [];

    for (final section in _homeSections) {
      if (section.type != 'items') continue;
      final bool isMostOrderedSection =
          section.key.toLowerCase().contains('most_ordered') ||
              section.title.toLowerCase().contains('most ordered') ||
              section.key.toLowerCase().contains('top_picks') ||
              section.key.toLowerCase().contains('most_popular');
      if (!isMostOrderedSection) continue;

      for (final entry in section.items) {
        if (entry is! DishItemCard) continue;
        final restName = entry.restaurant?['name']?.toString() ?? '';
        final matchesQuery = q.isEmpty ||
            entry.name.toLowerCase().contains(q) ||
            (entry.description ?? '').toLowerCase().contains(q) ||
            restName.toLowerCase().contains(q);
        if (!matchesQuery) continue;

        prioritized.add(entry);
      }
    }

    return prioritized.take(4).toList();
  }

  @override
  Widget build(BuildContext context) {
    final nearRestaurants = _filteredRestaurants;
    final mostOrdered = _mostOrderedDishes;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: bgCream,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _buildHeader(),
              Expanded(
                child: RefreshIndicator(
                  color: primaryRed,
                  onRefresh: refreshStatusSilently,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                      16,
                      8,
                      16,
                      10 + bottomInset,
                    ),
                    children: [
                      _buildSearchBar(),
                      const SizedBox(height: 12),
                      HeroBanner(
                        key: _heroKey,
                        height: 210,
                        onOrderNow: (item) {
                          _addToCart(item);
                          _openRestaurantMenu();
                        },
                      ),
                      const SizedBox(height: 14),
                      _buildSectionHeading(
                        'Restaurants near you',
                        onSeeAll: _openRestaurantsScreen,
                      ),
                      const SizedBox(height: 8),
                      _buildRestaurantsNearYou(nearRestaurants),
                      const SizedBox(height: 14),
                      _buildSectionHeading(
                        'Today’s deals',
                        onSeeAll: () => _openRestaurantMenu(
                          initialSearch: 'deal',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TodaysDealsGrid(
                        key: _dealsKey,
                        cart: _cart,
                        onAddToCart: _addToCart,
                        onDecrementItem: _decrementFromCart,
                      ),
                      if (mostOrdered.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        _buildSectionHeading(
                          'Most ordered',
                          onSeeAll: () => _openRestaurantMenu(),
                        ),
                        const SizedBox(height: 8),
                        ...mostOrdered.map(_buildMostOrderedRow),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final locationDisplay =
    _locationLabel.isNotEmpty ? _locationLabel : 'Select location';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
      child: Row(
        children: [
          Image.asset(
            'assets/choorlak.png',
            width: 112,
            height: 52,
            fit: BoxFit.contain,
            semanticLabel: 'Choorluk',
            errorBuilder: (_, _, _) => const Text(
              'CHOORLUK',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: darkCharcoal,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 190),
                child: Material(
                  color: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                    side: const BorderSide(color: borderStone),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: _showLocationPickerSheet,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.location_on_outlined,
                              size: 14,
                              color: darkCharcoal,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                locationDisplay,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: darkCharcoal,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.keyboard_arrow_down,
                              size: 14,
                              color: mutedText,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: borderStone),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 46),
        child: Row(
          children: [
            const SizedBox(width: 13),
            const Icon(Icons.search, size: 18, color: mutedText),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _searchController,
                onChanged: (val) => setState(() => _searchQuery = val),
                onSubmitted: (val) =>
                    _openRestaurantMenu(initialSearch: val.trim()),
                textInputAction: TextInputAction.search,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w400,
                  color: darkCharcoal,
                ),
                decoration: const InputDecoration(
                  hintText: 'Search dishes or restaurants',
                  hintStyle: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w400,
                    color: mutedText,
                  ),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            if (_searchQuery.isNotEmpty)
              IconButton(
                tooltip: 'Clear',
                onPressed: () {
                  _searchController.clear();
                  setState(() => _searchQuery = '');
                },
                icon: const Icon(Icons.close, size: 16, color: mutedText),
              ),
            IconButton(
              tooltip: 'Filters',
              onPressed: _openRestaurantsScreen,
              icon: const Icon(Icons.tune, size: 16, color: mutedText),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeading(String title, {required VoidCallback onSeeAll}) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 40),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: darkCharcoal,
              ),
            ),
          ),
          TextButton(
            onPressed: onSeeAll,
            style: TextButton.styleFrom(
              foregroundColor: primaryRed,
              minimumSize: const Size(56, 38),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text(
              'See all',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRestaurantsNearYou(List<RestaurantSummary> list) {
    if (_isLoadingRestaurants && _restaurants.isEmpty) {
      return const SizedBox(
        height: 112,
        child: Center(child: CircularProgressIndicator(color: primaryRed)),
      );
    }

    if (_restaurantsError != null && _restaurants.isEmpty) {
      return Row(
        children: [
          Expanded(
            child: Text(
              _restaurantsError!,
              style: const TextStyle(color: primaryRed, fontSize: 12),
            ),
          ),
          TextButton(
            onPressed: _loadRestaurants,
            child: const Text('Retry'),
          ),
        ],
      );
    }

    if (list.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderStone),
        ),
        child: const Text(
          'No restaurants found for this filter.',
          style: TextStyle(fontSize: 13, color: mutedText),
        ),
      );
    }

    return SizedBox(
      height: 126,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: list.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) => _buildRestaurantCard(list[index]),
      ),
    );
  }

  Widget _buildRestaurantCard(RestaurantSummary r) {
    final bool isSelected = r.slug == MenuApiService.activeRestaurantSlug;
    final String ratingText = r.rating.avg != null
        ? '${r.rating.avg!.toStringAsFixed(1)} (${r.rating.count})'
        : 'New';
    final String? imgUrl = (r.cover?.trim().isNotEmpty == true)
        ? r.cover!.trim()
        : (r.logo?.trim().isNotEmpty == true ? r.logo!.trim() : null);

    return Opacity(
      opacity: r.isOpen ? 1.0 : 0.6,
      child: SizedBox(
        width: 176,
        child: Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(
              color: isSelected && r.isOpen ? primaryRed : borderStone,
              width: isSelected && r.isOpen ? 1.5 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _onSelectRestaurant(r),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 66,
                  width: double.infinity,
                  child: (imgUrl != null && imgUrl.startsWith('http'))
                      ? Image.network(
                    imgUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _restaurantFallback(),
                  )
                      : _restaurantFallback(),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(9, 7, 9, 7),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              r.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: darkCharcoal,
                              ),
                            ),
                          ),
                          if (!r.isOpen)
                            Container(
                              margin: const EdgeInsets.only(left: 4),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade200,
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: const Text(
                                'Closed',
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  color: darkCharcoal,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          const Icon(
                            Icons.star_border,
                            size: 13,
                            color: primaryRed,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              ratingText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: mutedText,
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
        ),
      ),
    );
  }

  Widget _restaurantFallback() {
    return Container(
      color: const Color(0xFFEDE8E0),
      alignment: Alignment.center,
      child: const Icon(Icons.storefront_rounded, color: primaryRed, size: 24),
    );
  }

  Widget _buildMostOrderedRow(DishItemCard dish) {
    final restSlug = dish.restaurant?['slug']?.toString().trim() ?? '';
    final restName = dish.restaurant?['name']?.toString().trim() ?? '';
    final img = dish.image?.trim() ?? '';

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: borderStone),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            _addToCart(
              MenuItem(
                id: '${restSlug}_${dish.id}',
                title: dish.name,
                subtitle: dish.description?.trim().isNotEmpty == true
                    ? dish.description!.trim()
                    : restName,
                price: dish.price,
                category: dish.categoryName ?? 'Menu',
                imagePath: img,
                isDeal: dish.isDeal,
                popular: dish.popular,
              ),
            );
            _openRestaurantMenu(
              restaurantSlug: restSlug.isNotEmpty ? restSlug : null,
              restaurantName: restName.isNotEmpty ? restName : null,
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 48,
                    height: 46,
                    child: _dishThumb(img),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        dish.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: darkCharcoal,
                        ),
                      ),
                      if (restName.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          restName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: mutedText,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  _formatPkr(dish.price),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: primaryRed,
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(
                  Icons.chevron_right,
                  size: 16,
                  color: primaryRed,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _dishThumb(String source) {
    final trimmed = source.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return Image.network(
        trimmed,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _dishPlaceholder(),
      );
    }
    if (trimmed.startsWith('assets/')) {
      return Image.asset(
        trimmed,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _dishPlaceholder(),
      );
    }
    return _dishPlaceholder();
  }

  Widget _dishPlaceholder() {
    return Container(
      color: const Color(0xFFF3EBDD),
      alignment: Alignment.center,
      child: const Icon(Icons.fastfood_rounded, color: primaryRed, size: 20),
    );
  }
}