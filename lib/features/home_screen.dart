import 'dart:async';

import 'package:delicious_stop/features/main_navigation_screen.dart';
import 'package:delicious_stop/features/menu_screen.dart';
import 'package:delicious_stop/features/restaurants_screen.dart';
import 'package:delicious_stop/features/smart_food_image.dart';
import 'package:delicious_stop/features/todays_deals.dart';
import 'package:delicious_stop/services/local_cart_storage.dart';
import 'package:delicious_stop/services/menu_api_services.dart';
import 'package:delicious_stop/services/restaurant_api_service.dart';
import 'package:delicious_stop/theme/choorluk_theme.dart';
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
  final GlobalKey<TodaysDealsGridState> _dealsKey =
  GlobalKey<TodaysDealsGridState>();
  final TextEditingController _searchController = TextEditingController();

  List<RestaurantSummary> _restaurants = [];
  List<HomeSection> _homeSections = [];
  List<DishItemCard> _apiMostOrderedItems = [];
  List<dynamic> _cuisines = [];
  List<CitySummary> _cities = [];
  String _locationLabel = '';
  String? _activeCity;
  String? _selectedCuisineSlug;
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

  String? _cuisineSlugOf(dynamic entry) {
    if (entry is Map) {
      final slug = entry['slug']?.toString().trim() ?? '';
      return slug.isNotEmpty ? slug : null;
    }
    try {
      final slug = (entry as dynamic).slug?.toString().trim() ?? '';
      return slug.isNotEmpty ? slug : null;
    } catch (_) {
      return null;
    }
  }

  String _cuisineNameOf(dynamic entry) {
    if (entry is Map) {
      return (entry['name'] ?? entry['slug'] ?? '').toString().trim();
    }
    try {
      return ((entry as dynamic).name ?? (entry as dynamic).slug ?? '')
          .toString()
          .trim();
    } catch (_) {
      return entry.toString();
    }
  }

  Map<String, dynamic>? _seeAllMap(HomeSection section) {
    try {
      final raw = (section as dynamic).seeAll ?? (section as dynamic).see_all;
      if (raw is Map<String, dynamic>) return raw;
      if (raw is Map) return Map<String, dynamic>.from(raw);
      if (raw != null) {
        final endpoint = (raw as dynamic).endpoint?.toString() ?? '';
        final params = (raw as dynamic).params;
        return {
          'endpoint': endpoint,
          'params': params is Map ? Map<String, dynamic>.from(params) : const {},
        };
      }
    } catch (_) {}
    return null;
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

      final List<DishItemCard> dynamicMostOrdered = [];
      final Set<int> seenIds = {};

      for (final section in filteredSections) {
        if (section.type != 'items') continue;
        final keyLower = section.key.toLowerCase();
        final titleLower = section.title.toLowerCase();
        final isMostOrdered = keyLower.contains('most_ordered') ||
            keyLower.contains('top_picks') ||
            keyLower.contains('most_popular') ||
            titleLower.contains('most ordered') ||
            titleLower.contains('popular');
        if (!isMostOrdered) continue;

        for (final entry in section.items) {
          if (entry is DishItemCard && seenIds.add(entry.id)) {
            dynamicMostOrdered.add(entry);
          }
        }
      }

      if (dynamicMostOrdered.isEmpty) {
        try {
          final popularItems = await RestaurantApiService.fetchItems(
            city: _activeCity,
            popularOnly: true,
            sort: 'popular',
            perPage: 6,
          );
          for (final item in popularItems) {
            if (seenIds.add(item.id)) {
              dynamicMostOrdered.add(item);
            }
          }
        } catch (_) {}
      }

      final apiCity = feed.city?.trim();
      List<dynamic> parsedCuisines = const [];
      try {
        final rawCuisines = (feed as dynamic).cuisines;
        if (rawCuisines is List) {
          parsedCuisines = rawCuisines;
        }
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        if (apiCity != null && apiCity.isNotEmpty) {
          _activeCity = apiCity;
          if (_locationLabel.isEmpty) {
            _locationLabel = apiCity;
          }
        }
        if (parsedCuisines.isNotEmpty) {
          _cuisines = parsedCuisines;
        }
        _homeSections = filteredSections;
        _apiMostOrderedItems = dynamicMostOrdered;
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
      backgroundColor: ChoorlukColors.lightSurfaceContainerLowest,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(ChoorlukRadius.xl),
        ),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              ChoorlukSpacing.gutterMd,
              14,
              ChoorlukSpacing.gutterMd,
              18,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Select area',
                  style: ChoorlukTypography.titleLg(
                    color: ChoorlukColors.brandEspresso,
                  ),
                ),
                const SizedBox(height: ChoorlukSpacing.gutterSm),
                if (options.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'No areas available right now.',
                      style: ChoorlukTypography.bodySm(
                        color: ChoorlukColors.lightOnSurfaceVariant,
                      ),
                    ),
                  )
                else
                  ...options.map((area) {
                    final selected = area == _locationLabel;
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.location_on_outlined,
                        color: selected
                            ? ChoorlukColors.brandCrimson
                            : ChoorlukColors.lightOnSurfaceVariant,
                      ),
                      title: Text(
                        area,
                        style: selected
                            ? ChoorlukTypography.labelLg(
                          color: ChoorlukColors.brandEspresso,
                        )
                            : ChoorlukTypography.bodyMd(
                          color: ChoorlukColors.brandEspresso,
                        ),
                      ),
                      trailing: selected
                          ? const Icon(
                        Icons.check_circle,
                        color: ChoorlukColors.brandCrimson,
                      )
                          : null,
                      onTap: () {
                        Navigator.pop(ctx);
                        setState(() {
                          _locationLabel = area;
                          _activeCity = area;
                          _selectedCuisineSlug = null;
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

  Future<void> _openRestaurantsScreen({
    String? cityOverride,
    String? sortOverride,
  }) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => RestaurantsScreen(
          city: cityOverride ?? _activeCity,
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

  void _onSeeAllSection(HomeSection section) {
    final seeAll = _seeAllMap(section);
    final endpoint = seeAll?['endpoint']?.toString().trim() ?? '';
    final rawParams = seeAll?['params'];
    final Map<String, dynamic> params = rawParams is Map
        ? Map<String, dynamic>.from(rawParams)
        : const {};

    if (section.type == 'restaurants' || endpoint.contains('/restaurants')) {
      _openRestaurantsScreen(
        cityOverride: params['city']?.toString() ?? _activeCity,
        sortOverride: params['sort']?.toString(),
      );
      return;
    }

    _openRestaurantMenu(
      initialSearch: _selectedCuisineSlug,
    );
  }

  void _onSelectRestaurant(RestaurantSummary restaurant) {
    if (!restaurant.isOpen) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor: ChoorlukColors.brandEspresso,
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

  bool _matchesCuisine(dynamic entry) {
    final selected = _selectedCuisineSlug?.trim().toLowerCase();
    if (selected == null || selected.isEmpty) return true;

    try {
      final rawCuisine = (entry as dynamic).cuisine;
      if (rawCuisine != null &&
          rawCuisine.toString().toLowerCase().contains(selected)) {
        return true;
      }
    } catch (_) {}

    try {
      final rawCuisines = (entry as dynamic).cuisines;
      if (rawCuisines is List &&
          rawCuisines.any((c) => c.toString().toLowerCase().contains(selected))) {
        return true;
      }
    } catch (_) {}

    if (entry is DishItemCard) {
      final cat = (entry.categoryName ?? '').toLowerCase();
      final name = entry.name.toLowerCase();
      final desc = (entry.description ?? '').toLowerCase();
      return cat.contains(selected) ||
          name.contains(selected) ||
          desc.contains(selected);
    }

    return true;
  }

  List<RestaurantSummary> get _filteredRestaurants {
    final q = _searchQuery.trim().toLowerCase();
    return _restaurants.where((r) {
      final matchesQuery = q.isEmpty ||
          r.name.toLowerCase().contains(q) ||
          r.city.toLowerCase().contains(q);
      return matchesQuery && _matchesCuisine(r);
    }).toList();
  }

  List<DishItemCard> get _mostOrderedDishes {
    final q = _searchQuery.trim().toLowerCase();
    return _apiMostOrderedItems
        .where((dish) {
      final restName = dish.restaurant?['name']?.toString() ?? '';
      final matchesQuery = q.isEmpty ||
          dish.name.toLowerCase().contains(q) ||
          (dish.description ?? '').toLowerCase().contains(q) ||
          restName.toLowerCase().contains(q);
      return matchesQuery && _matchesCuisine(dish);
    })
        .take(4)
        .toList();
  }

  HomeSection? get _popularRestaurantsSection {
    for (final section in _homeSections) {
      if (section.type == 'restaurants' &&
          (section.key == 'top_city' || section.key == 'top_rated')) {
        return section;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final nearRestaurants = _filteredRestaurants;
    final mostOrdered = _mostOrderedDishes;
    final popularSection = _popularRestaurantsSection;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: ChoorlukColors.lightSurfaceContainerLowest,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: ChoorlukColors.brandAlabaster,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _buildHeader(),
              Expanded(
                child: RefreshIndicator(
                  color: ChoorlukColors.brandCrimson,
                  onRefresh: refreshStatusSilently,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                      ChoorlukSpacing.pageMargin,
                      6,
                      ChoorlukSpacing.pageMargin,
                      ChoorlukSpacing.gridGutter + bottomInset,
                    ),
                    children: [
                      _buildSearchBar(),
                      const SizedBox(height: 10),
                      _buildFilterChips(),
                      const SizedBox(height: 14),
                      _buildSectionHeading(
                        "Today's deals",
                        onSeeAll: () => _openRestaurantMenu(
                          initialSearch: 'deal',
                        ),
                      ),
                      const SizedBox(height: ChoorlukSpacing.gutterSm),
                      TodaysDealsGrid(
                        key: _dealsKey,
                        cart: _cart,
                        onAddToCart: _addToCart,
                        onDecrementItem: _decrementFromCart,
                      ),
                      const SizedBox(height: 14),
                      _buildSectionHeading(
                        'Popular near you',
                        onSeeAll: popularSection != null
                            ? () => _onSeeAllSection(popularSection)
                            : _openRestaurantsScreen,
                      ),
                      const SizedBox(height: ChoorlukSpacing.gutterSm),
                      _buildRestaurantsNearYou(nearRestaurants),
                      if (mostOrdered.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        _buildSectionHeading(
                          'Most ordered',
                          onSeeAll: () {
                            final mostOrderedSection = _homeSections.firstWhere(
                                  (s) =>
                              s.type == 'items' &&
                                  (s.key.contains('most_ordered') ||
                                      s.title
                                          .toLowerCase()
                                          .contains('most ordered')),
                              orElse: () => _homeSections.first,
                            );
                            _onSeeAllSection(mostOrderedSection);
                          },
                        ),
                        const SizedBox(height: ChoorlukSpacing.gutterSm),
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

  Widget _buildFilterChips() {
    final List<({String? slug, String label})> chips = [
      (slug: null, label: 'For you'),
      if (_cuisines.isNotEmpty)
        ..._cuisines.map(
              (c) => (slug: _cuisineSlugOf(c), label: _cuisineNameOf(c)),
        )
      else ...[
        (slug: 'deals', label: 'Burger deals'),
        (slug: 'shawarma', label: 'Shawarma'),
        (slug: 'biryani-rice', label: 'Rice'),
      ],
    ];

    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: chips.length,
        separatorBuilder: (_, _) =>
        const SizedBox(width: ChoorlukSpacing.gutterSm),
        itemBuilder: (context, index) {
          final item = chips[index];
          final isSelected = item.slug == null
              ? _selectedCuisineSlug == null
              : _selectedCuisineSlug == item.slug;

          return AnimatedContainer(
            duration: ChoorlukMotion.stateChangeDuration,
            curve: ChoorlukMotion.stateChangeCurve,
            decoration: BoxDecoration(
              color: isSelected
                  ? ChoorlukColors.brandEspresso
                  : ChoorlukColors.lightSurfaceContainerLowest,
              borderRadius: ChoorlukRadius.pillBorderRadius,
              border: Border.all(
                color: isSelected
                    ? ChoorlukColors.brandEspresso
                    : ChoorlukColors.lightOutlineVariant,
              ),
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: ChoorlukRadius.pillBorderRadius,
                onTap: () {
                  setState(() {
                    _selectedCuisineSlug = item.slug;
                  });
                },
                child: Align(
                  alignment: Alignment.center,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Text(
                      item.label,
                      style: ChoorlukTypography.labelMd(
                        color: isSelected
                            ? Colors.white
                            : ChoorlukColors.brandEspresso,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildHeader() {
    final locationDisplay = _locationLabel.isNotEmpty
        ? _locationLabel
        : 'University Town & Tehkal';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
      child: Row(
        children: [
          Image.asset(
            'assets/choorlak.png',
            width: 112,
            height: 48,
            fit: BoxFit.contain,
            semanticLabel: 'Choorluk',
            errorBuilder: (_, _, _) => Text(
              'Choorluk',
              style: ChoorlukTypography.headlineSm(
                color: ChoorlukColors.brandCrimson,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 205),
                child: Material(
                  color: ChoorlukColors.lightSurfaceContainerLow,
                  shape: const StadiumBorder(
                    side: BorderSide(color: ChoorlukColors.lightOutlineVariant),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: _showLocationPickerSheet,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 40),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.location_on_outlined,
                              size: 14,
                              color: ChoorlukColors.brandEspresso,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                locationDisplay,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: ChoorlukTypography.labelSm(
                                  color: ChoorlukColors.brandEspresso,
                                ),
                              ),
                            ),
                            const SizedBox(width: ChoorlukSpacing.gutterXs),
                            const Icon(
                              Icons.keyboard_arrow_down,
                              size: 15,
                              color: ChoorlukColors.lightOnSurfaceVariant,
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
      color: ChoorlukColors.lightSurfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: ChoorlukRadius.inputBorderRadius,
        side: const BorderSide(color: ChoorlukColors.lightOutlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 46),
        child: Row(
          children: [
            const SizedBox(width: 13),
            const Icon(
              Icons.search,
              size: 18,
              color: ChoorlukColors.lightOnSurfaceVariant,
            ),
            const SizedBox(width: ChoorlukSpacing.gutterSm),
            Expanded(
              child: TextField(
                controller: _searchController,
                onChanged: (val) => setState(() => _searchQuery = val),
                onSubmitted: (val) =>
                    _openRestaurantMenu(initialSearch: val.trim()),
                textInputAction: TextInputAction.search,
                style: ChoorlukTypography.bodyMd(
                  color: ChoorlukColors.brandEspresso,
                ),
                decoration: InputDecoration(
                  hintText: 'Search dishes or restaurants',
                  hintStyle: ChoorlukTypography.bodyMd(
                    color: ChoorlukColors.lightOnSurfaceVariant,
                  ),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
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
                icon: const Icon(
                  Icons.close,
                  size: 16,
                  color: ChoorlukColors.lightOnSurfaceVariant,
                ),
              ),
            IconButton(
              tooltip: 'Filters',
              onPressed: _openRestaurantsScreen,
              icon: const Icon(
                Icons.tune,
                size: 17,
                color: ChoorlukColors.brandEspresso,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeading(String title, {required VoidCallback onSeeAll}) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 36),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: ChoorlukTypography.headlineSm(
                color: ChoorlukColors.brandEspresso,
              ),
            ),
          ),
          TextButton(
            onPressed: onSeeAll,
            style: TextButton.styleFrom(
              foregroundColor: ChoorlukColors.brandCrimson,
              minimumSize: const Size(52, 34),
              padding: const EdgeInsets.symmetric(horizontal: 6),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              'See all',
              style: ChoorlukTypography.labelLg(
                color: ChoorlukColors.brandCrimson,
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
        height: 120,
        child: Center(
          child: CircularProgressIndicator(color: ChoorlukColors.brandCrimson),
        ),
      );
    }

    if (_restaurantsError != null && _restaurants.isEmpty) {
      return Row(
        children: [
          Expanded(
            child: Text(
              _restaurantsError!,
              style: ChoorlukTypography.bodySm(
                color: ChoorlukColors.brandCrimson,
              ),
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
          color: ChoorlukColors.lightSurfaceContainerLowest,
          borderRadius: ChoorlukRadius.cardBorderRadius,
          border: Border.all(color: ChoorlukColors.lightOutlineVariant),
        ),
        child: Text(
          'No restaurants found for this filter.',
          style: ChoorlukTypography.bodySm(
            color: ChoorlukColors.lightOnSurfaceVariant,
          ),
        ),
      );
    }

    return SizedBox(
      height: 136,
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
      opacity: r.isOpen ? 1.0 : 0.65,
      child: SizedBox(
        width: 176,
        child: Material(
          color: ChoorlukColors.lightSurfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: ChoorlukRadius.cardBorderRadius,
            side: BorderSide(
              color: isSelected && r.isOpen
                  ? ChoorlukColors.brandCrimson
                  : ChoorlukColors.lightOutlineVariant,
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
                  height: 76,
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
                  padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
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
                              style: ChoorlukTypography.titleMd(
                                color: ChoorlukColors.brandEspresso,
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
                                color: ChoorlukColors.lightSurfaceContainerLow,
                                borderRadius:
                                ChoorlukRadius.badgeBorderRadius,
                              ),
                              child: Text(
                                'Closed',
                                style: ChoorlukTypography.labelSm(
                                  color: ChoorlukColors.brandEspresso,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          const Icon(
                            Icons.star_border_rounded,
                            size: 13.5,
                            color: ChoorlukColors.brandCrimson,
                          ),
                          const SizedBox(width: 3),
                          Expanded(
                            child: Text(
                              ratingText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: ChoorlukTypography.bodySm(
                                color: ChoorlukColors.lightOnSurfaceVariant,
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
      color: ChoorlukColors.lightSurfaceContainerLow,
      alignment: Alignment.center,
      child: const Icon(
        Icons.storefront_rounded,
        color: ChoorlukColors.brandCrimson,
        size: 24,
      ),
    );
  }

  Widget _buildMostOrderedRow(DishItemCard dish) {
    final restSlug = dish.restaurant?['slug']?.toString().trim() ?? '';
    final restName = dish.restaurant?['name']?.toString().trim() ?? '';
    final matchedSummary = _findRestaurantBySlug(restSlug);
    final restFee = matchedSummary?.deliveryFee ??
        ((dish.restaurant?['delivery_fee'] as num?)?.toInt() ?? 0);
    final restCity = dish.restaurant?['city']?.toString().trim() ??
        matchedSummary?.city ??
        _locationLabel;
    final img = dish.image?.trim() ?? '';

    return Padding(
      padding: const EdgeInsets.only(bottom: ChoorlukSpacing.gutterSm),
      child: Material(
        color: ChoorlukColors.lightSurfaceContainerLowest,
        shape: RoundedRectangleBorder(
          borderRadius: ChoorlukRadius.cardBorderRadius,
          side: const BorderSide(color: ChoorlukColors.lightOutlineVariant),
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
                restaurantSlug: restSlug,
                restaurantName: restName,
                restaurantDeliveryFee: restFee,
                restaurantCity: restCity,
              ),
            );
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  backgroundColor: ChoorlukColors.brandEspresso,
                  content: Text(
                    restName.isNotEmpty
                        ? 'Added ${dish.name} from $restName'
                        : 'Added ${dish.name} to cart',
                  ),
                ),
              );
          },
          child: Padding(
            padding: const EdgeInsets.all(ChoorlukSpacing.gutterSm),
            child: Row(
              children: [
                SmartFoodImage(
                  imagePathOrUrl: img,
                  width: 48,
                  height: 46,
                  fit: BoxFit.cover,
                  borderRadius: ChoorlukRadius.badgeBorderRadius,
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
                        style: ChoorlukTypography.titleMd(
                          color: ChoorlukColors.brandEspresso,
                        ),
                      ),
                      if (restName.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          restName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ChoorlukTypography.bodySm(
                            color: ChoorlukColors.lightOnSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: ChoorlukSpacing.gutterSm),
                Text(
                  ChoorlukTheme.formatPrice(dish.price),
                  style: ChoorlukTypography.labelLg(
                    color: ChoorlukColors.brandCrimson,
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(
                  Icons.add_circle_outline,
                  size: 18,
                  color: ChoorlukColors.brandCrimson,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}