import 'package:delicious_stop/features/main_navigation_screen.dart';
import 'package:delicious_stop/features/menu_screen.dart';
import 'package:delicious_stop/services/menu_api_services.dart';
import 'package:delicious_stop/services/restaurant_api_service.dart';
import 'package:flutter/material.dart';

class RestaurantsScreen extends StatefulWidget {
  final String? city;
  final List<RestaurantSummary>? initialRestaurants;
  final Map<MenuItem, int>? cart;
  final VoidCallback? onCartUpdated;
  final VoidCallback? onOpenHomeTab;

  const RestaurantsScreen({
    super.key,
    this.city,
    this.initialRestaurants,
    this.cart,
    this.onCartUpdated,
    this.onOpenHomeTab,
  });

  @override
  State<RestaurantsScreen> createState() => _RestaurantsScreenState();
}

enum _RestaurantFilter { popular, openNow, priceLowToHigh }

class _RestaurantsScreenState extends State<RestaurantsScreen> {
  static const Color bgCream = Color(0xFFFAF8F5);
  static const Color darkCharcoal = Color(0xFF1C1815);
  static const Color mutedText = Color(0xFF665D55);
  static const Color primaryRed = Color(0xFFD81330);
  static const Color borderStone = Color(0xFFE8E1D9);

  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  _RestaurantFilter? _selectedFilter = _RestaurantFilter.popular;
  bool _isLoading = true;
  String? _error;
  List<RestaurantSummary> _restaurants = [];

  @override
  void initState() {
    super.initState();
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
          ? 'price_asc'
          : null;
      final list = await RestaurantApiService.fetchRestaurants(
        city: widget.city,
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

    if (_selectedFilter == _RestaurantFilter.popular) {
      list.sort((a, b) {
        final aCount = a.rating.count;
        final bCount = b.rating.count;
        if (aCount != bCount) return bCount.compareTo(aCount);
        return (b.rating.avg ?? 0).compareTo(a.rating.avg ?? 0);
      });
    } else if (_selectedFilter == _RestaurantFilter.priceLowToHigh) {
      list.sort((a, b) {
        final aFee = a.deliveryFee + a.minOrder;
        final bFee = b.deliveryFee + b.minOrder;
        return aFee.compareTo(bFee);
      });
    }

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

    await Navigator.push(
      context,
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 380),
        reverseTransitionDuration: const Duration(milliseconds: 300),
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
              curve: Curves.easeOut,
            ),
            child: child,
          );
        },
      ),
    );
  }

  void _cycleFilter() {
    setState(() {
      if (_selectedFilter == null) {
        _selectedFilter = _RestaurantFilter.popular;
      } else if (_selectedFilter == _RestaurantFilter.popular) {
        _selectedFilter = _RestaurantFilter.openNow;
      } else if (_selectedFilter == _RestaurantFilter.openNow) {
        _selectedFilter = _RestaurantFilter.priceLowToHigh;
      } else {
        _selectedFilter = null;
      }
    });
    _fetchList();
  }

  @override
  Widget build(BuildContext context) {
    final citySubtitle = (widget.city != null && widget.city!.trim().isNotEmpty)
        ? widget.city!.trim()
        : (MenuApiService.activeRestaurantCity.isNotEmpty
        ? MenuApiService.activeRestaurantCity
        : 'All areas');
    final items = _visibleRestaurants;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _goToHome();
        }
      },
      child: Scaffold(
        backgroundColor: bgCream,
        body: SafeArea(
          child: RefreshIndicator(
            color: primaryRed,
            onRefresh: _fetchList,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
              children: [
                Row(
                  children: [
                    _circleIconButton(
                      icon: Icons.arrow_back,
                      onTap: _goToHome,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Restaurants',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                              color: darkCharcoal,
                            ),
                          ),
                          Text(
                            citySubtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: mutedText,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _circleIconButton(
                      icon: Icons.tune,
                      onTap: _cycleFilter,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: borderStone),
                  ),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (val) => setState(() => _query = val),
                    decoration: InputDecoration(
                      hintText: 'Search restaurants',
                      hintStyle:
                      const TextStyle(fontSize: 13, color: mutedText),
                      prefixIcon: const Icon(
                        Icons.search,
                        size: 19,
                        color: mutedText,
                      ),
                      suffixIcon: _query.isNotEmpty
                          ? IconButton(
                        icon: const Icon(
                          Icons.close,
                          size: 17,
                          color: mutedText,
                        ),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                      )
                          : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    _filterChip(
                      label: 'Popular',
                      icon: Icons.trending_up,
                      selected: _selectedFilter == _RestaurantFilter.popular,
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
                    _filterChip(
                      label: 'Open now',
                      selected: _selectedFilter == _RestaurantFilter.openNow,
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
                    _filterChip(
                      label: 'Price',
                      showChevron: true,
                      selected:
                      _selectedFilter == _RestaurantFilter.priceLowToHigh,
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
                const SizedBox(height: 18),
                const Text(
                  'NEARBY RESTAURANTS',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.7,
                    color: mutedText,
                  ),
                ),
                const SizedBox(height: 10),
                if (_isLoading && _restaurants.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: Center(
                      child: CircularProgressIndicator(color: primaryRed),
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
                            style: const TextStyle(color: primaryRed),
                          ),
                          const SizedBox(height: 10),
                          ElevatedButton(
                            onPressed: _fetchList,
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
                else if (items.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 32),
                      child: Center(
                        child: Text(
                          'No restaurants match your filter.',
                          style: TextStyle(color: mutedText),
                        ),
                      ),
                    )
                  else
                    ...items.map(_buildRestaurantRowCard),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _circleIconButton({
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(side: BorderSide(color: borderStone)),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(icon, size: 18, color: darkCharcoal),
        ),
      ),
    );
  }

  Widget _filterChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    IconData? icon,
    bool showChevron = false,
  }) {
    return ChoiceChip(
      selected: selected,
      onSelected: (_) => onTap(),
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: 14,
              color: selected ? Colors.white : darkCharcoal,
            ),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : darkCharcoal,
            ),
          ),
          if (showChevron) ...[
            const SizedBox(width: 2),
            Icon(
              Icons.keyboard_arrow_down,
              size: 15,
              color: selected ? Colors.white : mutedText,
            ),
          ],
        ],
      ),
      selectedColor: darkCharcoal,
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: selected ? darkCharcoal : borderStone),
      ),
    );
  }

  Widget _buildRestaurantRowCard(RestaurantSummary r) {
    final resolvedCover = resolveMediaUrl(r.cover);
    final resolvedLogo = resolveMediaUrl(r.logo);
    final imgUrl = (resolvedCover != null && resolvedCover.isNotEmpty)
        ? resolvedCover
        : ((resolvedLogo != null && resolvedLogo.isNotEmpty)
        ? resolvedLogo
        : null);
    final ratingLabel = r.rating.avg != null
        ? '★ ${r.rating.avg!.toStringAsFixed(1)} (${r.rating.count})'
        : 'New';
    final subLine = [
      if (r.city.trim().isNotEmpty) r.city.trim(),
      if (r.description != null && r.description!.trim().isNotEmpty)
        r.description!.trim(),
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: borderStone),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _openRestaurant(r),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Hero(
                tag: 'restaurant_hero_${r.slug}',
                child: SizedBox(
                  height: 124,
                  width: double.infinity,
                  child: (imgUrl != null &&
                      (imgUrl.startsWith('http://') ||
                          imgUrl.startsWith('https://')))
                      ? Image.network(
                    imgUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _photoUnavailableBox(),
                  )
                      : _photoUnavailableBox(),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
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
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: darkCharcoal,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: r.isOpen
                                ? const Color(0xFFE7F6EC)
                                : const Color(0xFFF3F1EC),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            r.isOpen ? 'Open' : 'Closed',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: r.isOpen
                                  ? const Color(0xFF157347)
                                  : mutedText,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            subLine.isNotEmpty ? subLine : 'Restaurant',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: mutedText,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          ratingLabel,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: darkCharcoal,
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
    );
  }

  Widget _photoUnavailableBox() {
    return Container(
      color: const Color(0xFFF3EFEA),
      alignment: Alignment.center,
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.image_not_supported_outlined, size: 16, color: mutedText),
          SizedBox(width: 6),
          Text(
            'Photo unavailable',
            style: TextStyle(fontSize: 12, color: mutedText),
          ),
        ],
      ),
    );
  }
}
