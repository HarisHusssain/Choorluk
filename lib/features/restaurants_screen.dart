import 'package:delicious_stop/features/main_navigation_screen.dart';
import 'package:delicious_stop/features/menu_screen.dart';
import 'package:delicious_stop/services/menu_api_services.dart';
import 'package:delicious_stop/services/restaurant_api_service.dart';
import 'package:delicious_stop/theme/choorluk_theme.dart';
import 'package:flutter/material.dart';

class RestaurantsScreen extends StatefulWidget {
  final String? city;
  final String? initialSort;
  final List<RestaurantSummary>? initialRestaurants;
  final Map<MenuItem, int>? cart;
  final VoidCallback? onCartUpdated;
  final VoidCallback? onOpenHomeTab;

  const RestaurantsScreen({
    super.key,
    this.city,
    this.initialSort,
    this.initialRestaurants,
    this.cart,
    this.onCartUpdated,
    this.onOpenHomeTab,
  });

  @override
  State<RestaurantsScreen> createState() => RestaurantsScreenState();
}

enum _RestaurantFilter { popular, openNow, priceLowToHigh }

class RestaurantsScreenState extends State<RestaurantsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  String? _activeCity;
  _RestaurantFilter? _selectedFilter = _RestaurantFilter.popular;
  bool _isLoading = true;
  String? _error;
  List<RestaurantSummary> _restaurants = [];

  _RestaurantFilter? _sortToFilter(String? sort) {
    switch (sort?.trim().toLowerCase()) {
      case 'popular':
        return _RestaurantFilter.popular;
      case 'price':
      case 'price_low_to_high':
        return _RestaurantFilter.priceLowToHigh;
      case 'open':
      case 'open_now':
        return _RestaurantFilter.openNow;
      default:
        return _RestaurantFilter.popular;
    }
  }

  void applyExternalFilter({
    String? city,
    String? sort,
    List<RestaurantSummary>? restaurants,
  }) {
    setState(() {
      _activeCity = city;
      if (sort != null) {
        _selectedFilter = _sortToFilter(sort);
      }
      if (restaurants != null && restaurants.isNotEmpty) {
        _restaurants = restaurants;
        _isLoading = false;
      }
    });
    _fetchList();
  }

  @override
  void initState() {
    super.initState();
    _activeCity = widget.city;
    if (widget.initialSort != null) {
      _selectedFilter = _sortToFilter(widget.initialSort);
    }
    if (widget.initialRestaurants != null &&
        widget.initialRestaurants!.isNotEmpty) {
      _restaurants = widget.initialRestaurants!;
      _isLoading = false;
    }
    _fetchList();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _goToHome() {
    if (widget.onOpenHomeTab != null) {
      widget.onOpenHomeTab!.call();
      return;
    }

    final mainNav =
    context.findAncestorStateOfType<MainNavigationScreenState>();
    if (mainNav != null) {
      mainNav.selectTab(0);
      return;
    }

    if (Navigator.canPop(context)) {
      Navigator.popUntil(context, (route) => route.isFirst);
    } else {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          builder: (_) => const MainNavigationScreen(initialIndex: 0),
        ),
            (route) => false,
      );
    }
  }

  Future<void> _fetchList() async {
    if (_restaurants.isEmpty) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }
    try {
      final sortParam = _selectedFilter == _RestaurantFilter.popular
          ? 'popular'
          : _selectedFilter == _RestaurantFilter.priceLowToHigh
          ? 'price'
          : null;

      final list = await RestaurantApiService.fetchRestaurants(
        city: _activeCity,
        query: _query.trim().isEmpty ? null : _query.trim(),
        sort: sortParam,
        openNow: _selectedFilter == _RestaurantFilter.openNow,
        perPage: 50,
      );
      if (!mounted) return;
      setState(() {
        _restaurants = list;
        _isLoading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (_restaurants.isEmpty) {
          _error = e.toString().replaceFirst('Exception: ', '');
        }
        _isLoading = false;
      });
    }
  }

  List<RestaurantSummary> get _visibleRestaurants {
    final q = _query.trim().toLowerCase();
    final list = _restaurants.where((r) {
      if (_selectedFilter == _RestaurantFilter.openNow && !r.isOpen) {
        return false;
      }
      if (q.isEmpty) return true;
      return r.name.toLowerCase().contains(q) ||
          r.city.toLowerCase().contains(q) ||
          (r.description ?? '').toLowerCase().contains(q);
    }).toList();

    list.sort((a, b) {
      if (a.isOpen != b.isOpen) {
        return a.isOpen ? -1 : 1;
      }

      if (_selectedFilter == _RestaurantFilter.popular) {
        final aCount = a.rating.count;
        final bCount = b.rating.count;
        if (aCount != bCount) return bCount.compareTo(aCount);
        return (b.rating.avg ?? 0).compareTo(a.rating.avg ?? 0);
      } else if (_selectedFilter == _RestaurantFilter.priceLowToHigh) {
        final aFee = a.deliveryFee + a.minOrder;
        final bFee = b.deliveryFee + b.minOrder;
        return aFee.compareTo(bFee);
      }

      return 0;
    });

    return list;
  }

  Future<void> _openRestaurant(RestaurantSummary r) async {
    final resolvedCover = resolveMediaUrl(r.cover ?? r.logo);
    MenuApiService.setActiveRestaurant(
      slug: r.slug,
      name: r.name,
      city: r.city,
      isOpen: r.isOpen,
      ratingAvg: r.rating.avg,
      ratingCount: r.rating.count,
      deliveryFee: r.deliveryFee,
      cover: resolvedCover,
    );

    final mainNav =
    context.findAncestorStateOfType<MainNavigationScreenState>();
    if (mainNav != null) {
      mainNav.openRestaurantMenu(
        restaurantSlug: r.slug,
        restaurantName: r.name,
        summary: r,
      );
      return;
    }

    await Navigator.push(
      context,
      PageRouteBuilder(
        transitionDuration: ChoorlukMotion.surfaceEnterDuration,
        reverseTransitionDuration: ChoorlukMotion.surfaceExitDuration,
        pageBuilder: (_, _, _) => MenuScreen(
          restaurantSlug: r.slug,
          restaurantSummary: r,
          initialCart: widget.cart,
          onCartUpdated: widget.onCartUpdated,
          onOpenHomeTab: widget.onOpenHomeTab,
        ),
        transitionsBuilder: (_, animation, _, child) {
          return FadeTransition(
            opacity: CurvedAnimation(
              parent: animation,
              curve: ChoorlukMotion.surfaceEnterCurve,
            ),
            child: child,
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final citySubtitle = (_activeCity != null && _activeCity!.trim().isNotEmpty)
        ? _activeCity!.trim()
        : (MenuApiService.activeRestaurantCity.trim().isNotEmpty
        ? MenuApiService.activeRestaurantCity.trim()
        : null);

    final items = _visibleRestaurants;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _goToHome();
        }
      },
      child: Scaffold(
        backgroundColor: ChoorlukColors.brandAlabaster,
        appBar: AppBar(
          backgroundColor: ChoorlukColors.brandAlabaster,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(
              Icons.arrow_back,
              color: ChoorlukColors.brandEspresso,
            ),
            onPressed: _goToHome,
          ),
          titleSpacing: 0,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Popular Restaurants',
                style: ChoorlukTypography.headlineSm(
                  color: ChoorlukColors.brandEspresso,
                ),
              ),
              if (citySubtitle != null)
                Text(
                  citySubtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ChoorlukTypography.bodySm(
                    color: ChoorlukColors.lightOnSurfaceVariant,
                  ),
                ),
            ],
          ),
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(1),
            child: Divider(
              height: 1,
              color: ChoorlukColors.lightOutlineVariant,
            ),
          ),
        ),
        body: RefreshIndicator(
          color: ChoorlukColors.brandCrimson,
          onRefresh: _fetchList,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final double bottomPad =
              (MediaQuery.of(context).padding.bottom +
                  constraints.maxHeight * 0.015)
                  .clamp(0.0, 10.0);

              return ListView(
                padding: EdgeInsets.fromLTRB(
                  ChoorlukSpacing.pageMargin,
                  12,
                  ChoorlukSpacing.pageMargin,
                  bottomPad,
                ),
                children: [
                  Container(
                    height: 46,
                    decoration: BoxDecoration(
                      color: ChoorlukColors.lightSurfaceContainerLowest,
                      borderRadius: ChoorlukRadius.pillBorderRadius,
                      border: Border.all(
                        color: ChoorlukColors.lightOutlineVariant,
                      ),
                    ),
                    child: TextField(
                      controller: _searchController,
                      onChanged: (val) => setState(() => _query = val),
                      style: ChoorlukTypography.bodyMd(
                        color: ChoorlukColors.brandEspresso,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Search restaurants',
                        hintStyle: ChoorlukTypography.bodyMd(
                          color: ChoorlukColors.lightOnSurfaceVariant,
                        ),
                        prefixIcon: const Icon(
                          Icons.search,
                          size: 20,
                          color: ChoorlukColors.lightOnSurfaceVariant,
                        ),
                        suffixIcon: _query.isNotEmpty
                            ? IconButton(
                          icon: const Icon(
                            Icons.close,
                            size: 18,
                            color: ChoorlukColors.lightOnSurfaceVariant,
                          ),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                        )
                            : null,
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(height: ChoorlukSpacing.gridGutter),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _filterPill(
                          label: 'Popular',
                          icon: Icons.trending_up,
                          selected:
                          _selectedFilter == _RestaurantFilter.popular,
                          onTap: () {
                            setState(() {
                              _selectedFilter =
                              _selectedFilter == _RestaurantFilter.popular
                                  ? null
                                  : _RestaurantFilter.popular;
                            });
                            _fetchList();
                          },
                        ),
                        const SizedBox(width: ChoorlukSpacing.gutterSm),
                        _filterPill(
                          label: 'Open now',
                          selected:
                          _selectedFilter == _RestaurantFilter.openNow,
                          onTap: () {
                            setState(() {
                              _selectedFilter =
                              _selectedFilter == _RestaurantFilter.openNow
                                  ? null
                                  : _RestaurantFilter.openNow;
                            });
                            _fetchList();
                          },
                        ),
                        const SizedBox(width: ChoorlukSpacing.gutterSm),
                        _filterPill(
                          label: 'Price',
                          showChevron: true,
                          selected: _selectedFilter ==
                              _RestaurantFilter.priceLowToHigh,
                          onTap: () {
                            setState(() {
                              _selectedFilter = _selectedFilter ==
                                  _RestaurantFilter.priceLowToHigh
                                  ? null
                                  : _RestaurantFilter.priceLowToHigh;
                            });
                            _fetchList();
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (_isLoading && _restaurants.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: Center(
                        child: CircularProgressIndicator(
                          color: ChoorlukColors.brandCrimson,
                        ),
                      ),
                    )
                  else if (_error != null && _restaurants.isEmpty)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 32),
                        child: Column(
                          children: [
                            Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: ChoorlukTypography.bodyMd(
                                color: ChoorlukColors.brandCrimson,
                              ),
                            ),
                            const SizedBox(height: 10),
                            ElevatedButton(
                              onPressed: _fetchList,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: ChoorlukColors.brandCrimson,
                                foregroundColor: ChoorlukColors.lightOnPrimary,
                              ),
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      ),
                    )
                  else if (items.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 32),
                        child: Center(
                          child: Text(
                            'No restaurants match your filter.',
                            style: ChoorlukTypography.bodyMd(
                              color: ChoorlukColors.lightOnSurfaceVariant,
                            ),
                          ),
                        ),
                      )
                    else
                      ...items.map(_buildRestaurantCard),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _filterPill({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    IconData? icon,
    bool showChevron = false,
  }) {
    final bgColor = selected
        ? ChoorlukColors.brandEspresso
        : ChoorlukColors.lightSurfaceContainerLowest;
    final fgColor = selected
        ? ChoorlukColors.lightOnPrimary
        : ChoorlukColors.brandEspresso;
    final borderColor = selected
        ? ChoorlukColors.brandEspresso
        : ChoorlukColors.lightOutlineVariant;

    return Material(
      color: bgColor,
      borderRadius: ChoorlukRadius.pillBorderRadius,
      child: InkWell(
        onTap: onTap,
        borderRadius: ChoorlukRadius.pillBorderRadius,
        child: AnimatedContainer(
          duration: ChoorlukMotion.stateChangeDuration,
          curve: ChoorlukMotion.stateChangeCurve,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            borderRadius: ChoorlukRadius.pillBorderRadius,
            border: Border.all(color: borderColor),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 13, color: fgColor),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                maxLines: 1,
                softWrap: false,
                style: ChoorlukTypography.labelSm(color: fgColor),
              ),
              if (showChevron) ...[
                const SizedBox(width: 2),
                Icon(
                  Icons.keyboard_arrow_down,
                  size: 14,
                  color: selected
                      ? ChoorlukColors.lightOnPrimary
                      : ChoorlukColors.lightOnSurfaceVariant,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRestaurantCard(RestaurantSummary r) {
    final resolvedCover = resolveMediaUrl(r.cover);
    final resolvedLogo = resolveMediaUrl(r.logo);
    final imgUrl = (resolvedCover != null && resolvedCover.isNotEmpty)
        ? resolvedCover
        : ((resolvedLogo != null && resolvedLogo.isNotEmpty)
        ? resolvedLogo
        : null);

    final metaParts = [
      if (r.city.trim().isNotEmpty) r.city.trim(),
      if (r.description != null && r.description!.trim().isNotEmpty)
        r.description!.trim(),
    ];

    final hasRating = r.rating.avg != null;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Opacity(
        opacity: r.isOpen ? 1.0 : 0.65,
        child: InkWell(
          borderRadius: ChoorlukRadius.cardBorderRadius,
          onTap: () => _openRestaurant(r),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  Hero(
                    tag: 'restaurant_hero_${r.slug}',
                    child: ClipRRect(
                      borderRadius: ChoorlukRadius.cardBorderRadius,
                      child: SizedBox(
                        height: 186,
                        width: double.infinity,
                        child: (imgUrl != null &&
                            (imgUrl.startsWith('http://') ||
                                imgUrl.startsWith('https://')))
                            ? Image.network(
                          imgUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => _imagePlaceholder(),
                        )
                            : _imagePlaceholder(),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 10,
                    bottom: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: r.isOpen
                            ? ChoorlukColors.success
                            : ChoorlukColors.brandEspresso
                            .withValues(alpha: 0.8),
                        borderRadius: ChoorlukRadius.badgeBorderRadius,
                      ),
                      child: Text(
                        r.isOpen ? 'Open' : 'Closed',
                        style: ChoorlukTypography.labelSm(
                          color: ChoorlukColors.lightOnPrimary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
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
                  if (hasRating) ...[
                    const SizedBox(width: 8),
                    const Icon(
                      Icons.star_rounded,
                      size: 17,
                      color: ChoorlukColors.accentGold,
                    ),
                    const SizedBox(width: 2),
                    Text(
                      r.rating.avg!.toStringAsFixed(1),
                      style: ChoorlukTypography.labelLg(
                        color: ChoorlukColors.brandEspresso,
                      ),
                    ),
                    const SizedBox(width: 3),
                    Text(
                      '(${r.rating.count})',
                      style: ChoorlukTypography.bodySm(
                        color: ChoorlukColors.lightOnSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
              if (metaParts.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  metaParts.join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ChoorlukTypography.bodySm(
                    color: ChoorlukColors.lightOnSurfaceVariant,
                  ),
                ),
              ],
              if (r.deliveryFee > 0 || r.minOrder > 0) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    if (r.deliveryFee > 0) ...[
                      const Icon(
                        Icons.delivery_dining_outlined,
                        size: 16,
                        color: ChoorlukColors.lightOnSurfaceVariant,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Rs ${r.deliveryFee}',
                        style: ChoorlukTypography.bodySm(
                          color: ChoorlukColors.lightOnSurfaceVariant,
                        ),
                      ),
                    ],
                    if (r.deliveryFee > 0 && r.minOrder > 0)
                      Text(
                        ' · ',
                        style: ChoorlukTypography.bodySm(
                          color: ChoorlukColors.lightOnSurfaceVariant,
                        ),
                      ),
                    if (r.minOrder > 0)
                      Text(
                        'Min Rs ${r.minOrder}',
                        style: ChoorlukTypography.bodySm(
                          color: ChoorlukColors.lightOnSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _imagePlaceholder() {
    return Container(
      color: ChoorlukColors.lightSurfaceContainerLow,
      alignment: Alignment.center,
      child: const Icon(
        Icons.image_not_supported_outlined,
        size: 28,
        color: ChoorlukColors.lightOutline,
      ),
    );
  }
}
