import 'package:flutter/material.dart';
import 'package:delicious_stop/features/home_screen.dart';
import 'package:delicious_stop/features/restaurants_screen.dart';
import 'package:delicious_stop/features/menu_screen.dart';
import 'package:delicious_stop/features/cart_screen.dart';
import 'package:delicious_stop/features/order_tracking_screen.dart';
import 'package:delicious_stop/services/local_cart_storage.dart';
import 'package:delicious_stop/services/local_orders_storage.dart';
import 'package:delicious_stop/services/menu_api_services.dart';
import 'package:delicious_stop/services/restaurant_api_service.dart';
import 'package:delicious_stop/theme/choorluk_theme.dart';

class MainNavigationScreen extends StatefulWidget {
  final int initialIndex;
  final SavedOrder? initialSessionOrder;

  const MainNavigationScreen({
    super.key,
    this.initialIndex = 0,
    this.initialSessionOrder,
  });

  @override
  State<MainNavigationScreen> createState() => MainNavigationScreenState();
}

class MainNavigationScreenState extends State<MainNavigationScreen>
    with WidgetsBindingObserver {
  final GlobalKey<HomeScreenState> _homeKey = GlobalKey<HomeScreenState>();
  final GlobalKey<NavigatorState> _restaurantsNavKey =
  GlobalKey<NavigatorState>();
  final GlobalKey<RestaurantsScreenState> _restaurantsListKey =
  GlobalKey<RestaurantsScreenState>();

  late int _selectedIndex;
  final Map<MenuItem, int> _cart = {};
  SavedOrder? _sessionOrder;

  String? _restaurantsCityOverride;
  String? _restaurantsSortOverride;
  List<RestaurantSummary>? _restaurantsSeed;

  String? _menuSlugOverride;
  String? _menuSearchOverride;
  int _menuCategoryIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _selectedIndex = widget.initialIndex;
    _sessionOrder = widget.initialSessionOrder;
    if (_sessionOrder == null) {
      _restoreActiveSessionOrder();
    }
    _restoreSavedCart();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _selectedIndex == 0) {
      _homeKey.currentState?.refreshStatusSilently();
    }
  }

  void selectTab(int index) {
    _onItemTapped(index);
  }

  void openRestaurantsTab({
    String? city,
    String? sort,
    List<RestaurantSummary>? restaurants,
  }) {
    setState(() {
      _restaurantsCityOverride = city;
      _restaurantsSortOverride = sort;
      if (restaurants != null && restaurants.isNotEmpty) {
        _restaurantsSeed = restaurants;
      }
      _selectedIndex = 1;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _restaurantsNavKey.currentState?.popUntil((route) => route.isFirst);
      _restaurantsListKey.currentState?.applyExternalFilter(
        city: city,
        sort: sort,
        restaurants: restaurants,
      );
    });
  }

  void openRestaurantMenu({
    String? restaurantSlug,
    String? restaurantName,
    int categoryIndex = 0,
    String? initialSearch,
    RestaurantSummary? summary,
  }) {
    final cleanSlug = restaurantSlug?.trim() ?? '';
    final cleanName = restaurantName?.trim() ?? '';
    if (cleanSlug.isNotEmpty || cleanName.isNotEmpty) {
      MenuApiService.setActiveRestaurant(
        slug: cleanSlug.isNotEmpty
            ? cleanSlug
            : MenuApiService.activeRestaurantSlug,
        name: cleanName.isNotEmpty
            ? cleanName
            : MenuApiService.activeRestaurantName,
      );
    }

    setState(() {
      if (cleanSlug.isNotEmpty) {
        _menuSlugOverride = cleanSlug;
      }
      _menuCategoryIndex = categoryIndex;
      _menuSearchOverride = initialSearch;
      _selectedIndex = 1;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final nav = _restaurantsNavKey.currentState;
      if (nav == null) return;
      nav.push(
        MaterialPageRoute(
          builder: (_) => MenuScreen(
            restaurantSlug: _menuSlugOverride,
            restaurantSummary: summary,
            initialCategoryIndex: _menuCategoryIndex,
            initialSearchQuery: _menuSearchOverride,
            initialCart: _cart,
            onCartUpdated: _refreshCart,
            onOpenHomeTab: () => _onItemTapped(0),
          ),
        ),
      );
    });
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
    if (t.contains('cheese lover')) {
      return 'assets/1785426044_Cheese_Lover.jpg';
    }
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
    if (t.contains('shawarma')) {
      return 'assets/1785414007_Chicken_Shawarma.jpg';
    }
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

  Future<void> _restoreSavedCart() async {
    try {
      final response = await MenuApiService.fetchMenu();
      final List<MenuItem> allItems = [];
      for (final cat in (response.data?.categories ?? [])) {
        final String catName = cat.name ?? 'Menu';
        for (final apiItem in (cat.items ?? [])) {
          final String desc = (apiItem.description ?? '').trim();
          final String itemName = apiItem.name ?? 'Item';
          final String? apiImage = apiItem.image?.trim();
          final String resolvedImage =
          (apiImage != null && apiImage.isNotEmpty)
              ? apiImage
              : _resolveLocalAsset(itemName, catName);

          allItems.add(
            MenuItem(
              id: '${apiItem.id ?? ''}',
              title: itemName,
              subtitle: desc.isNotEmpty ? desc : catName,
              price: apiItem.price ?? 0,
              category: catName,
              imagePath: resolvedImage,
            ),
          );
        }
      }

      final restored = await LocalCartStorage.restoreCart(allItems);
      if (!mounted || restored.isEmpty) return;

      setState(() {
        _cart
          ..clear()
          ..addAll(restored);
      });
    } catch (_) {}
  }

  /// Restores the active session order only if it is recent (<= 6 hours old).
  /// Older or stale orders are cleared automatically so the Tracking tab
  /// doesn't show an old test order when there is no active order.
  Future<void> _restoreActiveSessionOrder() async {
    final persisted = await LocalOrdersStorage.getActiveSessionOrder();
    if (!mounted || persisted == null || _sessionOrder != null) return;

    final placed = DateTime.tryParse(persisted.placedAt);
    if (placed != null &&
        DateTime.now().difference(placed) > const Duration(hours: 6)) {
      await LocalOrdersStorage.clearActiveSessionOrder();
      return;
    }

    setState(() {
      _sessionOrder = persisted;
    });
  }

  void setActiveSessionOrder(SavedOrder order) {
    if (!mounted) return;
    setState(() {
      _sessionOrder = order;
      _selectedIndex = 3;
    });
    LocalOrdersStorage.setActiveSessionOrder(order);
  }

  void clearActiveSessionOrder() {
    if (!mounted) return;
    setState(() {
      _sessionOrder = null;
    });
    LocalOrdersStorage.clearActiveSessionOrder();
  }

  int get _cartItemCount => _cart.values.fold(0, (sum, qty) => sum + qty);

  int get _cartTotalPrice => _cart.entries
      .fold(0, (sum, entry) => sum + (entry.key.price * entry.value));

  void _refreshCart() {
    setState(() {});
    LocalCartStorage.saveCart(_cart);
  }

  List<Widget> get _screens => [
    HomeScreen(
      key: _homeKey,
      cart: _cart,
      onCartUpdated: _refreshCart,
      onOpenMenuTab: () => _onItemTapped(1),
      onOpenCartTab: () => _onItemTapped(2),
    ),
    Navigator(
      key: _restaurantsNavKey,
      onGenerateRoute: (settings) {
        return MaterialPageRoute(
          builder: (_) => RestaurantsScreen(
            key: _restaurantsListKey,
            city: _restaurantsCityOverride,
            initialSort: _restaurantsSortOverride,
            initialRestaurants: _restaurantsSeed,
            cart: _cart,
            onCartUpdated: _refreshCart,
            onOpenHomeTab: () => _onItemTapped(0),
          ),
        );
      },
    ),
    CartScreen(
      cart: _cart,
      onCartChanged: _refreshCart,
      onBack: () => _onItemTapped(0),
    ),
    OrderTrackingScreen(
      orderId: _sessionOrder?.code ?? '',
      trackingToken: _sessionOrder?.trackingToken ?? '',
      orderType: _sessionOrder?.orderType ?? 'Pickup',
      totalAmount: _sessionOrder?.total ?? 0,
    ),
  ];

  void _onItemTapped(int index) {
    if (index == 1 && _selectedIndex == 1) {
      _restaurantsNavKey.currentState?.popUntil((route) => route.isFirst);
    }
    setState(() {
      _selectedIndex = index;
    });
    if (index == 0) {
      _homeKey.currentState?.refreshStatusSilently();
    }
  }

  String _formatPrice(int price) {
    return price.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (Match m) => '${m[1]},',
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalItems = _cartItemCount;
    final bool showFloatingCart = totalItems > 0 && _selectedIndex != 2;

    return PopScope(
      canPop: _selectedIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_selectedIndex == 1 &&
            (_restaurantsNavKey.currentState?.canPop() ?? false)) {
          _restaurantsNavKey.currentState!.pop();
          return;
        }
        if (_selectedIndex != 0) {
          _onItemTapped(0);
        }
      },
      child: Scaffold(
        backgroundColor: ChoorlukColors.brandAlabaster,
        extendBody: true,
        body: IndexedStack(
          index: _selectedIndex,
          children: _screens,
        ),
        floatingActionButton: AnimatedScale(
          scale: showFloatingCart ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          child: AnimatedSlide(
            offset: showFloatingCart ? Offset.zero : const Offset(0, 0.4),
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            child: FloatingActionButton.extended(
              onPressed: showFloatingCart ? () => _onItemTapped(2) : null,
              backgroundColor: ChoorlukColors.brandCrimson,
              foregroundColor: ChoorlukColors.lightOnPrimary,
              elevation: 2,
              highlightElevation: 4,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(30),
              ),
              icon: Badge(
                label: Text(
                  '$totalItems',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: ChoorlukColors.brandCrimson,
                  ),
                ),
                backgroundColor: ChoorlukColors.lightSurfaceContainerLowest,
                child: const Icon(Icons.shopping_bag_rounded),
              ),
              label: Text(
                'View Cart • Rs ${_formatPrice(_cartTotalPrice)}',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ),
          ),
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
        bottomNavigationBar: _SmoothNotchedBottomBar(
          currentIndex: _selectedIndex,
          onTap: _onItemTapped,
          cartBadgeCount: totalItems,
        ),
      ),
    );
  }
}

class _SmoothNotchedBottomBar extends StatefulWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final int cartBadgeCount;

  const _SmoothNotchedBottomBar({
    required this.currentIndex,
    required this.onTap,
    required this.cartBadgeCount,
  });

  @override
  State<_SmoothNotchedBottomBar> createState() =>
      _SmoothNotchedBottomBarState();
}

class _SmoothNotchedBottomBarState extends State<_SmoothNotchedBottomBar>
    with SingleTickerProviderStateMixin {
  static const List<({String label, IconData icon, IconData activeIcon})> _tabs =
  [
    (
    label: 'Home',
    icon: Icons.home_outlined,
    activeIcon: Icons.home_rounded,
    ),
    (
    label: 'Restaurants',
    icon: Icons.storefront_outlined,
    activeIcon: Icons.storefront_rounded,
    ),
    (
    label: 'Cart',
    icon: Icons.shopping_bag_outlined,
    activeIcon: Icons.shopping_bag_rounded,
    ),
    (
    label: 'Tracking',
    icon: Icons.local_shipping_outlined,
    activeIcon: Icons.local_shipping_rounded,
    ),
  ];

  late final AnimationController _controller;
  late Animation<double> _positionAnim;
  double _currentPos = 0;

  @override
  void initState() {
    super.initState();
    _currentPos = widget.currentIndex.toDouble();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 480),
    );
    _positionAnim = AlwaysStoppedAnimation<double>(_currentPos);
  }

  @override
  void didUpdateWidget(covariant _SmoothNotchedBottomBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex != widget.currentIndex) {
      final double start =
      _controller.isAnimating ? _positionAnim.value : _currentPos;
      final double end = widget.currentIndex.toDouble();
      _positionAnim = Tween<double>(begin: start, end: end).animate(
        CurvedAnimation(
          parent: _controller,
          curve: Curves.easeOutQuint,
        ),
      );
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double bottomInset = MediaQuery.of(context).padding.bottom;
    const double barHeight = 64;
    const double bubbleRadius = 24;
    const double lift = 16;

    return AnimatedBuilder(
      animation: _positionAnim,
      builder: (context, _) {
        _currentPos = _positionAnim.value;

        return SizedBox(
          height: barHeight + lift + bottomInset,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final double width = constraints.maxWidth;
              final double tabWidth = width / _tabs.length;
              final double centerX = (_currentPos + 0.5) * tabWidth;

              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: barHeight + bottomInset,
                    child: CustomPaint(
                      painter: _CurvedNotchPainter(
                        centerX: centerX,
                        notchRadius: bubbleRadius + 6,
                        fillColor: ChoorlukColors.lightSurfaceContainerLowest,
                        borderColor: ChoorlukColors.lightOutlineVariant,
                        shadowColor: ChoorlukColors.brandEspresso
                            .withValues(alpha: 0.06),
                      ),
                    ),
                  ),
                  Positioned(
                    left: centerX - bubbleRadius,
                    top: 0,
                    child: Container(
                      width: bubbleRadius * 2,
                      height: bubbleRadius * 2,
                      decoration: BoxDecoration(
                        color: ChoorlukColors.brandCrimson,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: ChoorlukColors.lightSurfaceContainerLowest,
                          width: 2.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: ChoorlukColors.brandEspresso
                                .withValues(alpha: 0.14),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, anim) => ScaleTransition(
                          scale: Tween<double>(begin: 0.82, end: 1.0)
                              .animate(anim),
                          child: FadeTransition(opacity: anim, child: child),
                        ),
                        child: Icon(
                          _tabs[widget.currentIndex].activeIcon,
                          key: ValueKey<int>(widget.currentIndex),
                          color: ChoorlukColors.lightOnPrimary,
                          size: 21,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: bottomInset,
                    height: barHeight,
                    child: Row(
                      children: List.generate(_tabs.length, (index) {
                        final tab = _tabs[index];
                        final bool isSelected = index == widget.currentIndex;
                        final double proximity =
                        (1.0 - (_currentPos - index).abs())
                            .clamp(0.0, 1.0);
                        final int badge =
                        index == 2 ? widget.cartBadgeCount : 0;

                        return Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => widget.onTap(index),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Opacity(
                                  opacity: (1.0 - proximity).clamp(0.0, 1.0),
                                  child: Transform.translate(
                                    offset: Offset(0, proximity * 6),
                                    child: Badge(
                                      isLabelVisible: badge > 0 && !isSelected,
                                      backgroundColor:
                                      ChoorlukColors.brandCrimson,
                                      label: Text('$badge'),
                                      child: Icon(
                                        tab.icon,
                                        size: 21,
                                        color: ChoorlukColors
                                            .lightOnSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                AnimatedDefaultTextStyle(
                                  duration: const Duration(milliseconds: 280),
                                  curve: Curves.easeOutCubic,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    letterSpacing: isSelected ? 0.1 : 0,
                                    fontWeight: isSelected
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                    color: isSelected
                                        ? ChoorlukColors.brandEspresso
                                        : ChoorlukColors.lightOnSurfaceVariant,
                                  ),
                                  child: Text(
                                    tab.label,
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(height: 10),
                              ],
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

class _CurvedNotchPainter extends CustomPainter {
  final double centerX;
  final double notchRadius;
  final Color fillColor;
  final Color borderColor;
  final Color shadowColor;

  const _CurvedNotchPainter({
    required this.centerX,
    required this.notchRadius,
    required this.fillColor,
    required this.borderColor,
    required this.shadowColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    final double r = notchRadius;
    final double shoulder = r * 1.5;
    final double leftStart = (centerX - shoulder).clamp(0.0, w);
    final double rightEnd = (centerX + shoulder).clamp(0.0, w);

    final Path path = Path()
      ..moveTo(0, 0)
      ..lineTo(leftStart, 0)
      ..cubicTo(
        centerX - r * 0.85,
        0,
        centerX - r * 0.92,
        r * 0.88,
        centerX,
        r * 0.88,
      )
      ..cubicTo(
        centerX + r * 0.92,
        r * 0.88,
        centerX + r * 0.85,
        0,
        rightEnd,
        0,
      )
      ..lineTo(w, 0)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();

    canvas.drawShadow(path, shadowColor, 6, false);
    canvas.drawPath(path, Paint()..color = fillColor);

    final Path topBorder = Path()
      ..moveTo(0, 0)
      ..lineTo(leftStart, 0)
      ..cubicTo(
        centerX - r * 0.85,
        0,
        centerX - r * 0.92,
        r * 0.88,
        centerX,
        r * 0.88,
      )
      ..cubicTo(
        centerX + r * 0.92,
        r * 0.88,
        centerX + r * 0.85,
        0,
        rightEnd,
        0,
      )
      ..lineTo(w, 0);

    canvas.drawPath(
      topBorder,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
  }

  @override
  bool shouldRepaint(covariant _CurvedNotchPainter oldDelegate) {
    return oldDelegate.centerX != centerX ||
        oldDelegate.notchRadius != notchRadius ||
        oldDelegate.fillColor != fillColor ||
        oldDelegate.borderColor != borderColor ||
        oldDelegate.shadowColor != shadowColor;
  }
}
