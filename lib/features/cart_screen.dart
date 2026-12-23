import 'dart:async';

import 'package:delicious_stop/features/menu_screen.dart';
import 'package:delicious_stop/features/review_and_place_order.dart';
import 'package:delicious_stop/services/local_cart_storage.dart';
import 'package:delicious_stop/services/menu_api_services.dart';
import 'package:delicious_stop/services/order_api_service.dart';
import 'package:flutter/material.dart';

class BranchOption {
  final String id;
  final String name;
  final String subtitle;

  const BranchOption({
    required this.id,
    required this.name,
    required this.subtitle,
  });
}

const List<BranchOption> kChoorlukBranches = [
  BranchOption(
    id: 'university_town_tehkal',
    name: 'University Town & Tehkal',
    subtitle: 'Main University Rd & Tehkal, Peshawar',
  ),
  BranchOption(
    id: 'hayatabad',
    name: 'Hayatabad',
    subtitle: 'Phase 1–7 & Ring Rd, Peshawar',
  ),
  BranchOption(
    id: 'saddar_cantt',
    name: 'Saddar & Cantt',
    subtitle: 'Saddar Rd & Cantonment, Peshawar',
  ),
];

class _RestaurantGroup {
  final String key;
  final String name;
  final String city;
  final int deliveryFee;
  final List<MapEntry<MenuItem, int>> entries;

  _RestaurantGroup({
    required this.key,
    required this.name,
    required this.city,
    required this.deliveryFee,
    required this.entries,
  });

  int get subtotal =>
      entries.fold(0, (sum, e) => sum + (e.key.price * e.value));

  int get restaurantTotal => subtotal + deliveryFee;
}

class CartScreen extends StatefulWidget {
  final Map<MenuItem, int> cart;
  final VoidCallback? onBack;
  final VoidCallback? onCartChanged;
  final String? editingOrderCode;
  final String? editingTrackingToken;
  final List<OrderItemPayload>? initialEditingPayload;

  const CartScreen({
    super.key,
    required this.cart,
    this.onBack,
    this.onCartChanged,
    this.editingOrderCode,
    this.editingTrackingToken,
    this.initialEditingPayload,
  });

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  static const int maxRestaurantsPerOrder = 3;

  static const Color pageBg = Color(0xFFFAF8F5);
  static const Color surfaceWhite = Color(0xFFFFFFFF);
  static const Color primaryText = Color(0xFF1C1815);
  static const Color secondaryText = Color(0xFF665D55);
  static const Color brandRed = Color(0xFFD81330);
  static const Color errorBannerBg = Color(0xFFFCE9EB);
  static const Color infoBannerBg = Color(0xFFF4EFE6);
  static const Color borderDivider = Color(0xFFE8E1D9);
  static const Color softFieldBg = Color(0xFFF3F1EC);
  static const String _fontFamily = 'Inter';

  final Map<String, TextEditingController> _noteControllers = {};
  final TextEditingController _specialInstructionsController =
  TextEditingController();

  final String _orderType = 'pickup';
  final BranchOption _selectedBranch = kChoorlukBranches.first;

  Timer? _quoteDebounce;
  bool _isQuoting = false;
  CartQuoteResponse? _quote;
  String? _quoteError;

  bool get _isEditingOrder =>
      widget.editingOrderCode != null &&
          widget.editingOrderCode!.trim().isNotEmpty;

  String _slugForItem(MenuItem item) {
    if (item.restaurantSlug.trim().isNotEmpty) {
      return item.restaurantSlug.trim();
    }
    final parts = item.id.split('_');
    if (parts.length > 1) {
      return parts.sublist(0, parts.length - 1).join('_').trim();
    }
    return MenuApiService.activeRestaurantSlug.trim();
  }

  String _nameForItem(MenuItem item) {
    if (item.restaurantName.trim().isNotEmpty) {
      return item.restaurantName.trim();
    }
    final slug = _slugForItem(item);
    if (slug == MenuApiService.activeRestaurantSlug.trim() &&
        MenuApiService.activeRestaurantName.trim().isNotEmpty) {
      return MenuApiService.activeRestaurantName.trim();
    }
    return slug.isNotEmpty ? slug : 'Restaurant';
  }

  int _feeForItem(MenuItem item) {
    if (item.restaurantDeliveryFee > 0) return item.restaurantDeliveryFee;
    final slug = _slugForItem(item);
    if (slug.isEmpty || slug == MenuApiService.activeRestaurantSlug.trim()) {
      return MenuApiService.activeRestaurantDeliveryFee;
    }
    return 0;
  }

  String _cityForItem(MenuItem item) {
    if (item.restaurantCity.trim().isNotEmpty) {
      return item.restaurantCity.trim();
    }
    return MenuApiService.activeRestaurantCity.trim().isNotEmpty
        ? MenuApiService.activeRestaurantCity.trim()
        : 'Peshawar';
  }

  String _itemControllerKey(MenuItem item) {
    final slug = _slugForItem(item);
    return slug.isEmpty ? item.id : '${slug}__${item.id}';
  }

  String _restaurantKeyForItem(MenuItem item) {
    final slug = _slugForItem(item);
    if (slug.isNotEmpty) return slug;
    final name = _nameForItem(item);
    return name.toLowerCase();
  }

  List<_RestaurantGroup> get _restaurantGroups {
    final Map<String, _RestaurantGroup> map = {};
    for (final entry in widget.cart.entries) {
      if (entry.value <= 0) continue;
      final item = entry.key;
      final rKey = _restaurantKeyForItem(item);
      final rName = _nameForItem(item);
      final rFee = _feeForItem(item);
      final rCity = _cityForItem(item);

      map.putIfAbsent(
        rKey,
            () => _RestaurantGroup(
          key: rKey,
          name: rName,
          city: rCity,
          deliveryFee: rFee,
          entries: [],
        ),
      );
      map[rKey]!.entries.add(entry);
    }
    return map.values.toList();
  }

  Set<String> get _activeRestaurantKeys {
    return widget.cart.entries
        .where((e) => e.value > 0)
        .map((e) => _restaurantKeyForItem(e.key))
        .toSet();
  }

  int get _fallbackSubtotal =>
      widget.cart.entries.fold(0, (sum, e) => sum + (e.key.price * e.value));

  int get _fallbackDeliveryFees =>
      _restaurantGroups.fold(0, (sum, g) => sum + g.deliveryFee);

  int get _totalItems => widget.cart.values.fold(0, (sum, qty) => sum + qty);

  int _extractNumericItemId(String rawId) {
    final numericPart = rawId.trim().split('_').last;
    return int.tryParse(numericPart) ?? 0;
  }







  CartQuoteLine? _findQuotedLine(MenuItem item) {
    final quote = _quote;
    if (quote == null) return null;
    final numericId = _extractNumericItemId(item.id);
    if (numericId <= 0) return null;
    for (final line in quote.lines) {
      if (line.itemId == numericId) {
        return line;
      }
    }
    return null;
  }

  Set<int> get _unavailableItemIds {
    final quote = _quote;
    if (quote == null || quote.ok) return const <int>{};

    final Set<int> unavailable = <int>{};
    final cartIds =
    widget.cart.keys.map((e) => _extractNumericItemId(e.id)).toSet();

    for (final line in quote.lines) {
      if (line.itemId > 0 && (line.qty <= 0 || line.lineTotal < 0)) {
        unavailable.add(line.itemId);
      }
    }

    if (unavailable.isEmpty && quote.lines.isNotEmpty) {
      final quotedIds =
      quote.lines.map((l) => l.itemId).where((id) => id > 0).toSet();
      if (quotedIds.isNotEmpty) {
        for (final id in cartIds) {
          if (id > 0 && !quotedIds.contains(id)) {
            unavailable.add(id);
          }
        }
      }
    }

    return unavailable;
  }

  bool _isItemUnavailable(MenuItem item) {
    if (_quote == null || _quote!.ok) return false;
    final id = _extractNumericItemId(item.id);
    if (id <= 0) return false;
    return _unavailableItemIds.contains(id);
  }

  bool get _hasCartNeedsAttention {
    if (widget.cart.isEmpty) return false;
    if (_quote != null && !_quote!.ok) return true;
    return _quoteError != null;
  }

  @override
  void initState() {
    super.initState();
    _syncNoteControllers();
    _refreshQuote();
  }

  @override
  void dispose() {
    _quoteDebounce?.cancel();
    for (final c in _noteControllers.values) {
      c.dispose();
    }
    _specialInstructionsController.dispose();
    super.dispose();
  }

  void _persistCart() {
    if (_isEditingOrder) return;
    LocalCartStorage.saveCart(widget.cart);
    widget.onCartChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    _syncNoteControllers();
    final entries = widget.cart.entries.toList();
    final groups = _restaurantGroups;
    final currency = _quote?.currency ?? 'PKR';

    final displaySubtotal = groups.length > 1
        ? _fallbackSubtotal
        : (_quote?.subtotal ?? _fallbackSubtotal);
    final displayDeliveryFee = groups.length > 1
        ? _fallbackDeliveryFees
        : (_quote?.deliveryFee ?? _fallbackDeliveryFees);
    final displayTotal = groups.length > 1
        ? (displaySubtotal + displayDeliveryFee)
        : (_quote?.total ?? (displaySubtotal + displayDeliveryFee));
    final int extraCharges =
    (displayTotal - displaySubtotal - displayDeliveryFee).clamp(0, 1 << 30);

    final bool isQuoteInvalid = _quote != null && !_quote!.ok;
    final bool hasIdentifiedUnavailableItem = entries.any(
          (entry) => _isItemUnavailable(entry.key),
    );
    final quoteErrors = _quote?.errors ?? const <String>[];

    final bool canCheckout = entries.isNotEmpty &&
        groups.length <= maxRestaurantsPerOrder &&
        !_isQuoting &&
        _quoteError == null &&
        (_quote == null || _quote!.ok);

    return Scaffold(
      backgroundColor: pageBg,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(groups: groups),
            if (entries.isEmpty)
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.shopping_bag_outlined,
                          size: 54,
                          color: secondaryText.withValues(alpha: 0.55),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Your order is empty',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: _fontFamily,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: primaryText,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Add items from up to 3 restaurants to get started.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: _fontFamily,
                            fontSize: 13,
                            height: 18 / 13,
                            fontWeight: FontWeight.w400,
                            color: secondaryText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else ...[
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                  children: [
                    if (groups.length > 1) ...[
                      _buildMultiRestaurantNotice(groups.length),
                      const SizedBox(height: 12),
                    ],
                    if (isQuoteInvalid || _quoteError != null) ...[
                      _buildAttentionBanner(
                        quoteErrors: quoteErrors,
                        quoteError: _quoteError,
                        hasIdentifiedUnavailableItem:
                        hasIdentifiedUnavailableItem,
                        unavailableEntries: entries
                            .where((e) => _isItemUnavailable(e.key))
                            .toList(),
                      ),
                      const SizedBox(height: 14),
                    ],
                    ...groups.map(
                          (group) => Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: _buildRestaurantGroupCard(
                          group: group,
                          currency: currency,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _hasCartNeedsAttention
                  ? _buildBackToMenuFooter()
                  : _buildCheckoutFooter(
                currency: currency,
                displaySubtotal: displaySubtotal,
                displayDeliveryFee: displayDeliveryFee,
                extraCharges: extraCharges,
                displayTotal: displayTotal,
                canCheckout: canCheckout,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAppBar({required List<_RestaurantGroup> groups}) {
    final cityText = groups.isNotEmpty && groups.first.city.isNotEmpty
        ? groups.first.city
        : (MenuApiService.activeRestaurantCity.trim().isNotEmpty
        ? MenuApiService.activeRestaurantCity.trim()
        : _selectedBranch.name);
    final subtitle = _isEditingOrder
        ? 'Editing ${widget.editingOrderCode!.trim()} · $cityText'
        : (groups.length > 1
        ? '${groups.length} of $maxRestaurantsPerOrder restaurants · $cityText'
        : (groups.length == 1 ? groups.first.name : cityText));

    return Container(
      height: 57,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Material(
            color: surfaceWhite,
            shape: const CircleBorder(
              side: BorderSide(color: borderDivider, width: 1),
            ),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _handleBack,
              child: const SizedBox(
                width: 44,
                height: 44,
                child: Center(
                  child: Icon(Icons.arrow_back, size: 18, color: primaryText),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isEditingOrder ? 'Edit order' : 'Your cart',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: _fontFamily,
                    fontSize: 21,
                    height: 25 / 21,
                    letterSpacing: -0.65,
                    fontWeight: FontWeight.w900,
                    color: primaryText,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: _fontFamily,
                    fontSize: 11,
                    height: 14 / 11,
                    fontWeight: FontWeight.w500,
                    color: secondaryText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMultiRestaurantNotice(int count) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: infoBannerBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderDivider),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.local_shipping_outlined,
            size: 18,
            color: primaryText,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Arrives in $count deliveries. Each restaurant prepares its own items (max $maxRestaurantsPerOrder restaurants per order).',
              style: const TextStyle(
                fontFamily: _fontFamily,
                fontSize: 12.5,
                height: 17 / 12.5,
                fontWeight: FontWeight.w500,
                color: secondaryText,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRestaurantGroupCard({
    required _RestaurantGroup group,
    required String currency,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: surfaceWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderDivider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.storefront_outlined, size: 18, color: brandRed),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  group.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: _fontFamily,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: primaryText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...group.entries.map((entry) {
            final item = entry.key;
            final qty = entry.value;
            if (_isItemUnavailable(item)) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _buildUnavailableItemCard(item),
              );
            }

            final quotedLine = _findQuotedLine(item);
            final unitPrice = quotedLine?.unitPrice ?? item.price;
            final noteController = _noteControllers[_itemControllerKey(item)]!;

            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildItemThumb(item, size: 68, radius: 14, opacity: 1.0),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          style: const TextStyle(
                            fontFamily: _fontFamily,
                            fontSize: 15,
                            height: 20 / 15,
                            fontWeight: FontWeight.w800,
                            color: primaryText,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$currency ${_formatPrice(unitPrice)} each',
                          style: const TextStyle(
                            fontFamily: _fontFamily,
                            fontSize: 13,
                            height: 18 / 13,
                            fontWeight: FontWeight.w400,
                            color: secondaryText,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: noteController,
                          maxLength: 150,
                          onChanged: (_) => _scheduleQuoteRefresh(),
                          style: const TextStyle(
                            fontFamily: _fontFamily,
                            fontSize: 13,
                            color: primaryText,
                          ),
                          decoration: InputDecoration(
                            counterText: '',
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            hintText: 'Add a note, e.g. extra cheese',
                            hintStyle: const TextStyle(
                              fontFamily: _fontFamily,
                              fontSize: 12.5,
                              color: secondaryText,
                            ),
                            filled: true,
                            fillColor: softFieldBg,
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: borderDivider),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: brandRed),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _buildPillQtySelector(item, qty),
                            SizedBox(
                              height: 38,
                              child: TextButton(
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  minimumSize: const Size(44, 38),
                                ),
                                onPressed: () => _removeItem(item),
                                child: const Text(
                                  'Remove',
                                  style: TextStyle(
                                    fontFamily: _fontFamily,
                                    fontSize: 12,
                                    height: 16 / 12,
                                    fontWeight: FontWeight.w600,
                                    color: brandRed,
                                  ),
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
            );
          }),
          const Divider(height: 1, color: borderDivider),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Delivery fee',
                style: TextStyle(
                  fontFamily: _fontFamily,
                  fontSize: 12.5,
                  color: secondaryText,
                ),
              ),
              Text(
                '$currency ${_formatPrice(group.deliveryFee)}',
                style: const TextStyle(
                  fontFamily: _fontFamily,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: primaryText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Restaurant total',
                style: TextStyle(
                  fontFamily: _fontFamily,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: primaryText,
                ),
              ),
              Text(
                '$currency ${_formatPrice(group.restaurantTotal)}',
                style: const TextStyle(
                  fontFamily: _fontFamily,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: primaryText,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAttentionBanner({
    required List<String> quoteErrors,
    required String? quoteError,
    required bool hasIdentifiedUnavailableItem,
    required List<MapEntry<MenuItem, int>> unavailableEntries,
  }) {
    const String headline = 'Your cart needs an update';
    String description;

    if (hasIdentifiedUnavailableItem && unavailableEntries.isNotEmpty) {
      final names = unavailableEntries.map((e) => e.key.title).join(', ');
      description =
      '$names is no longer available. Remove it before continuing.';
    } else if (quoteErrors.isNotEmpty) {
      description = quoteErrors.join(' ');
    } else if (quoteError != null && quoteError.trim().isNotEmpty) {
      description = quoteError.trim();
    } else {
      description = 'Some items in your cart cannot be fulfilled right now.';
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: errorBannerBg,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: brandRed.withValues(alpha: 0.25), width: 1),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(Icons.error_outline, size: 19, color: brandRed),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  headline,
                  style: TextStyle(
                    fontFamily: _fontFamily,
                    fontSize: 13,
                    height: 17 / 13,
                    fontWeight: FontWeight.w700,
                    color: brandRed,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: const TextStyle(
                    fontFamily: _fontFamily,
                    fontSize: 13,
                    height: 18 / 13,
                    fontWeight: FontWeight.w400,
                    color: secondaryText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUnavailableItemCard(MenuItem item) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: surfaceWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderDivider, width: 1),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _buildItemThumb(item, size: 56, radius: 10, opacity: 0.56),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: const TextStyle(
                    fontFamily: _fontFamily,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: primaryText,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'No longer available.',
                  style: TextStyle(
                    fontFamily: _fontFamily,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: brandRed,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: _isQuoting ? null : () => _removeItem(item),
            child: const Text(
              'Remove',
              style: TextStyle(
                fontFamily: _fontFamily,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: brandRed,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBackToMenuFooter() {
    return Container(
      color: surfaceWhite,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      child: SizedBox(
        width: double.infinity,
        height: 52,
        child: ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: brandRed,
            disabledBackgroundColor: brandRed.withValues(alpha: 0.45),
            foregroundColor: surfaceWhite,
            disabledForegroundColor: surfaceWhite,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(15),
            ),
          ),
          onPressed: _handleBackToMenu,
          child: _isQuoting
              ? const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: surfaceWhite,
            ),
          )
              : const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Back to menu',
                style: TextStyle(
                  fontFamily: _fontFamily,
                  fontSize: 14,
                  height: 18 / 14,
                  fontWeight: FontWeight.w700,
                  color: surfaceWhite,
                ),
              ),
              SizedBox(width: 8),
              Icon(Icons.chevron_right, size: 15, color: surfaceWhite),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCheckoutFooter({
    required String currency,
    required int displaySubtotal,
    required int displayDeliveryFee,
    required int extraCharges,
    required int displayTotal,
    required bool canCheckout,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      decoration: const BoxDecoration(
        color: surfaceWhite,
        border: Border(top: BorderSide(color: borderDivider)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildBillRow(
            label: 'Subtotal',
            value: '$currency ${_formatPrice(displaySubtotal)}',
          ),
          if (displayDeliveryFee > 0) ...[
            const SizedBox(height: 6),
            _buildBillRow(
              label: 'Delivery fees',
              value: '$currency ${_formatPrice(displayDeliveryFee)}',
            ),
          ],
          if (extraCharges > 0) ...[
            const SizedBox(height: 6),
            _buildBillRow(
              label: 'Tax & Charges',
              value: '$currency ${_formatPrice(extraCharges)}',
            ),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Divider(height: 1, color: borderDivider),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Total',
                style: TextStyle(
                  fontFamily: _fontFamily,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: primaryText,
                ),
              ),
              Text(
                '$currency ${_formatPrice(displayTotal)}',
                style: const TextStyle(
                  fontFamily: _fontFamily,
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                  color: brandRed,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: brandRed,
                disabledBackgroundColor: brandRed.withValues(alpha: 0.45),
                foregroundColor: surfaceWhite,
                disabledForegroundColor: surfaceWhite,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
              onPressed: canCheckout
                  ? (_isEditingOrder ? _saveEditedOrder : _proceedToCheckout)
                  : null,
              child: _isQuoting
                  ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: surfaceWhite,
                ),
              )
                  : Text(
                _isEditingOrder
                    ? 'Save order changes'
                    : 'Continue to checkout',
                style: const TextStyle(
                  fontFamily: _fontFamily,
                  fontSize: 14,
                  height: 18 / 14,
                  fontWeight: FontWeight.w700,
                  color: surfaceWhite,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBillRow({required String label, required String value}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontFamily: _fontFamily,
            fontSize: 13,
            height: 18 / 13,
            fontWeight: FontWeight.w400,
            color: secondaryText,
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            fontFamily: _fontFamily,
            fontSize: 13,
            height: 18 / 13,
            fontWeight: FontWeight.w700,
            color: primaryText,
          ),
        ),
      ],
    );
  }

  Widget _buildItemThumb(
      MenuItem item, {
        required double size,
        required double radius,
        required double opacity,
      }) {
    final imagePath = item.imagePath.trim();
    final placeholder = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFFE62744),
        borderRadius: BorderRadius.circular(radius),
      ),
      alignment: Alignment.center,
      child: Icon(
        Icons.restaurant,
        color: surfaceWhite,
        size: size * 0.34,
      ),
    );

    final Widget imageWidget = imagePath.isEmpty
        ? placeholder
        : (imagePath.startsWith('http://') || imagePath.startsWith('https://'))
        ? Image.network(
      imagePath,
      width: size,
      height: size,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => placeholder,
    )
        : Image.asset(
      imagePath,
      width: size,
      height: size,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => placeholder,
    );

    return Opacity(
      opacity: opacity,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: SizedBox(width: size, height: size, child: imageWidget),
      ),
    );
  }

  List<OrderItemPayload> _buildPayloadItems() {
    return widget.cart.entries
        .map((entry) {
      final parsedId = _extractNumericItemId(entry.key.id);
      final note =
      (_noteControllers[_itemControllerKey(entry.key)]?.text ?? '')
          .trim();
      final rSlug = _slugForItem(entry.key);
      return <String, dynamic>{
        'item_id': parsedId,
        'qty': entry.value,
        if (rSlug.isNotEmpty) 'restaurant_slug': rSlug,
        if (note.isNotEmpty) 'note': note,
      };
    })
        .where((line) => (line['item_id'] as int) > 0)
        .toList();
  }

  Widget _buildPillQtySelector(MenuItem item, int qty) {
    final bool canDecrement = qty > 1;

    return Container(
      height: 30,
      decoration: BoxDecoration(
        color: primaryText,
        borderRadius: BorderRadius.circular(18),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: canDecrement ? () => _updateQuantity(item, -1) : null,
            child: Container(
              width: 24,
              height: 24,
              decoration: const BoxDecoration(
                color: surfaceWhite,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: const Icon(Icons.remove, size: 14, color: primaryText),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              '$qty',
              style: const TextStyle(
                fontFamily: _fontFamily,
                color: surfaceWhite,
                fontWeight: FontWeight.w800,
                fontSize: 13.5,
              ),
            ),
          ),
          GestureDetector(
            onTap: () => _updateQuantity(item, 1),
            child: Container(
              width: 24,
              height: 24,
              decoration: const BoxDecoration(
                color: surfaceWhite,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: const Icon(Icons.add, size: 14, color: primaryText),
            ),
          ),
        ],
      ),
    );
  }

  String _formatPrice(int price) {
    return price.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (Match m) => '${m[1]},',
    );
  }

  void _handleBack() {
    if (widget.onBack != null) {
      widget.onBack!();
    } else if (Navigator.canPop(context)) {
      Navigator.pop(context);
    }
  }

  void _handleBackToMenu() {
    if (widget.onBack != null) {
      widget.onBack!();
      return;
    }
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => MenuScreen(
          restaurantSlug: MenuApiService.activeRestaurantSlug,
          initialCart: widget.cart,
          onCartUpdated: widget.onCartChanged,
        ),
      ),
    );
  }

  Future<void> _saveEditedOrder() async {
    final payloadItems = _buildPayloadItems();
    if (payloadItems.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            backgroundColor: brandRed,
            content: Text('Keep at least 1 valid item in the order.'),
          ),
        );
      return;
    }

    if (_restaurantGroups.length <= 1) {
      await _refreshQuote();
      if (!mounted) return;
    }

    if (_quoteError != null || (_quote != null && !_quote!.ok)) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor: brandRed,
            content: Text(
              _quoteError ??
                  (_quote!.errors.isNotEmpty
                      ? _quote!.errors.join(' • ')
                      : 'Updated cart could not be quoted.'),
            ),
          ),
        );
      return;
    }

    if (!mounted) return;
    Navigator.pop<List<OrderItemPayload>>(context, payloadItems);
  }

  Future<void> _proceedToCheckout() async {
    final groups = _restaurantGroups;
    if (groups.length > maxRestaurantsPerOrder) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            backgroundColor: brandRed,
            content: Text(
              'You can order from up to $maxRestaurantsPerOrder restaurants at a time.',
            ),
          ),
        );
      return;
    }

    if (groups.length <= 1) {
      await _refreshQuote();
      if (!mounted) return;
    }

    if (_quoteError != null || (_quote != null && !_quote!.ok)) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor: brandRed,
            content: Text(
              _quoteError ??
                  (_quote!.errors.isNotEmpty
                      ? _quote!.errors.join(' • ')
                      : 'Cart cannot be ordered right now.'),
            ),
          ),
        );
      return;
    }

    final int subtotal = groups.length > 1
        ? _fallbackSubtotal
        : (_quote?.subtotal ?? _fallbackSubtotal);
    final int deliveryFees = groups.length > 1
        ? _fallbackDeliveryFees
        : (_quote?.deliveryFee ?? _fallbackDeliveryFees);
    final int authoritativeTotal = groups.length > 1
        ? (subtotal + deliveryFees)
        : (_quote?.total ?? (subtotal + deliveryFees));
    final payloadItems = _buildPayloadItems();

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ReviewAndPlaceOrder(
          itemCount: _totalItems,
          subtotal: subtotal,
          total: authoritativeTotal,
          deliveryFeeOverride: groups.length > 1 ? deliveryFees : null,
          restaurantCount: groups.length,
          specialInstructions: _specialInstructionsController.text.trim(),
          items: payloadItems,
          onOrderPlaced: () {
            widget.cart.clear();
            for (final c in _noteControllers.values) {
              c.dispose();
            }
            _noteControllers.clear();
            LocalCartStorage.clearCart();
            widget.onCartChanged?.call();
          },
        ),
      ),
    );
    if (mounted) {
      _syncNoteControllers();
      _persistCart();
      setState(() {});
    }
  }

  Future<void> _refreshQuote() async {
    _quoteDebounce?.cancel();
    _syncNoteControllers();
    if (widget.cart.isEmpty) {
      if (!mounted) return;
      setState(() {
        _quote = null;
        _quoteError = null;
        _isQuoting = false;
      });
      return;
    }

    if (_restaurantGroups.length > 1) {
      if (!mounted) return;
      setState(() {
        _quote = null;
        _quoteError = null;
        _isQuoting = false;
      });
      return;
    }

    final payloadItems = _buildPayloadItems();
    if (payloadItems.isEmpty) return;

    if (!mounted) return;
    setState(() {
      _isQuoting = true;
      _quoteError = null;
    });

    try {
      final result = await OrderApiService.quoteCart(
        type: _orderType,
        locationId: _selectedBranch.id,
        items: payloadItems,
      );
      if (!mounted) return;
      setState(() {
        _quote = result;
        _isQuoting = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _quoteError = e.toString().replaceFirst('Exception: ', '');
        _isQuoting = false;
      });
    }
  }

  void _removeItem(MenuItem item, {bool triggerSetState = true}) {
    void mutate() {
      widget.cart.remove(item);
      _noteControllers.remove(_itemControllerKey(item))?.dispose();
    }

    if (triggerSetState) {
      setState(mutate);
      _persistCart();
      _refreshQuote();
    } else {
      mutate();
    }
  }

  void _scheduleQuoteRefresh() {
    _quoteDebounce?.cancel();
    _quoteDebounce = Timer(const Duration(milliseconds: 400), () {
      if (mounted) {
        _refreshQuote();
      }
    });
  }

  void _syncNoteControllers() {
    final activeKeys = widget.cart.keys.map(_itemControllerKey).toSet();
    final staleKeys =
    _noteControllers.keys.where((k) => !activeKeys.contains(k)).toList();
    for (final k in staleKeys) {
      _noteControllers.remove(k)?.dispose();
    }
    for (final entry in widget.cart.entries) {
      final key = _itemControllerKey(entry.key);
      _noteControllers.putIfAbsent(key, () => TextEditingController());
    }
  }






  void _updateQuantity(MenuItem item, int delta) {
    final current = widget.cart[item] ?? 0;
    if (delta < 0 && current <= 1) return;

    if (delta > 0) {
      final targetKey = _restaurantKeyForItem(item);
      final activeKeys = _activeRestaurantKeys;
      if (!activeKeys.contains(targetKey) &&
          activeKeys.length >= maxRestaurantsPerOrder) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              backgroundColor: primaryText,
              content: Text(
                'You can order from up to $maxRestaurantsPerOrder restaurants at a time.',
              ),
            ),
          );
        return;
      }
    }

    final next = current + delta;
    if (next <= 0) return;

    setState(() {
      widget.cart[item] = next;
    });
    _persistCart();
    _refreshQuote();
  }
}
