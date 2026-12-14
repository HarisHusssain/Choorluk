import 'dart:async';

import 'package:delicious_stop/features/menu_screen.dart';
import 'package:delicious_stop/features/review_and_place_order.dart';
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

class CartScreen extends StatefulWidget {
  final Map<MenuItem, int> cart;
  final VoidCallback? onBack;
  final VoidCallback? onCartChanged;

  const CartScreen({
    super.key,
    required this.cart,
    this.onBack,
    this.onCartChanged,
  });

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  static const Color pageBg = Color(0xFFFAF8F5);
  static const Color surfaceWhite = Color(0xFFFFFFFF);
  static const Color primaryText = Color(0xFF1C1815);
  static const Color secondaryText = Color(0xFF665D55);
  static const Color brandRed = Color(0xFFD81330);
  static const Color errorBannerBg = Color(0xFFFCE9EB);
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

  int get _fallbackSubtotal =>
      widget.cart.entries.fold(0, (sum, e) => sum + (e.key.price * e.value));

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

  /// Identifies unavailable item IDs directly from structured quote lines
  /// without matching English error strings.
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

  @override
  Widget build(BuildContext context) {
    _syncNoteControllers();
    final entries = widget.cart.entries.toList();
    final currency = _quote?.currency ?? 'PKR';
    final displaySubtotal = _quote?.subtotal ?? _fallbackSubtotal;
    final displayDeliveryFee = _quote?.deliveryFee ?? 0;
    final displayTotal = _quote?.total ?? (displaySubtotal + displayDeliveryFee);
    final int extraCharges =
    (displayTotal - displaySubtotal - displayDeliveryFee).clamp(0, 1 << 30);

    final bool isQuoteInvalid = _quote != null && !_quote!.ok;
    final bool hasIdentifiedUnavailableItem = entries.any(
          (entry) => _isItemUnavailable(entry.key),
    );
    final quoteErrors = _quote?.errors ?? const <String>[];

    final bool canCheckout = entries.isNotEmpty &&
        !_isQuoting &&
        _quoteError == null &&
        (_quote == null || _quote!.ok);

    return Scaffold(
      backgroundColor: pageBg,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(),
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
                          'Add items from the menu to get started.',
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
                    ...entries.map((entry) {
                      final item = entry.key;
                      final qty = entry.value;
                      if (_isItemUnavailable(item)) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: _buildUnavailableItemCard(item),
                        );
                      }

                      final quotedLine = _findQuotedLine(item);
                      final unitPrice = quotedLine?.unitPrice ?? item.price;
                      final noteController = _noteControllers[item.id]!;

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 18),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildItemThumb(
                              item,
                              size: 72,
                              radius: 16,
                              opacity: 1.0,
                            ),
                            const SizedBox(width: 14),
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
                                  const SizedBox(height: 10),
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
                                      contentPadding:
                                      const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 12,
                                      ),
                                      hintText: 'Add a note, e.g. extra cheese',
                                      hintStyle: const TextStyle(
                                        fontFamily: _fontFamily,
                                        fontSize: 13,
                                        color: secondaryText,
                                      ),
                                      filled: true,
                                      fillColor: softFieldBg,
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(14),
                                        borderSide: const BorderSide(
                                          color: borderDivider,
                                        ),
                                      ),
                                      focusedBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(14),
                                        borderSide: const BorderSide(
                                          color: brandRed,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                    children: [
                                      _buildPillQtySelector(item, qty),
                                      SizedBox(
                                        height: 44,
                                        child: TextButton(
                                          style: TextButton.styleFrom(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                            ),
                                            minimumSize: const Size(44, 44),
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

  Widget _buildAppBar() {
    final restaurantName = MenuApiService.activeRestaurantName.trim().isNotEmpty
        ? MenuApiService.activeRestaurantName.trim()
        : 'Hilton Restaurant';

    return Container(
      height: 57,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Material(
            color: surfaceWhite,
            shape: CircleBorder(
              side: BorderSide(
                color: borderDivider,
                width: 1,
              ),
            ),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _handleBack,
              child: const SizedBox(
                width: 44,
                height: 44,
                child: Center(
                  child: Icon(
                    Icons.arrow_back,
                    size: 18,
                    color: primaryText,
                  ),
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
                const Text(
                  'Your cart',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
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
                  restaurantName,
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

  Widget _buildAttentionBanner({
    required List<String> quoteErrors,
    required String? quoteError,
    required bool hasIdentifiedUnavailableItem,
    required List<MapEntry<MenuItem, int>> unavailableEntries,
  }) {
    final String headline = 'Your cart needs an update';
    String description;

    if (hasIdentifiedUnavailableItem && unavailableEntries.isNotEmpty) {
      final names = unavailableEntries.map((e) => e.key.title).join(', ');
      description = '$names is no longer available. Remove it before continuing.';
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
        border: Border.all(
          color: brandRed.withValues(alpha: 0.25),
          width: 1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(
              Icons.error_outline,
              size: 19,
              color: brandRed,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  headline,
                  style: const TextStyle(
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
        border: Border.all(
          color: borderDivider,
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final bool stackRemoveBelow = constraints.maxWidth < 290;

              final copyColumn = Expanded(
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
                    const SizedBox(height: 4),
                    const Text(
                      'No longer available.',
                      style: TextStyle(
                        fontFamily: _fontFamily,
                        fontSize: 12,
                        height: 16 / 12,
                        fontWeight: FontWeight.w700,
                        color: brandRed,
                      ),
                    ),
                  ],
                ),
              );

              final removePill = ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Material(
                  color: errorBannerBg,
                  borderRadius: BorderRadius.circular(24),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: _isQuoting ? null : () => _removeItem(item),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 10,
                      ),
                      child: Center(
                        child: Text(
                          'Remove',
                          style: TextStyle(
                            fontFamily: _fontFamily,
                            fontSize: 10,
                            height: 13 / 10,
                            fontWeight: FontWeight.w600,
                            color: brandRed,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );

              if (stackRemoveBelow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildItemThumb(
                          item,
                          size: 62,
                          radius: 10,
                          opacity: 0.56,
                        ),
                        const SizedBox(width: 10),
                        copyColumn,
                      ],
                    ),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerRight,
                      child: removePill,
                    ),
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _buildItemThumb(
                    item,
                    size: 62,
                    radius: 10,
                    opacity: 0.56,
                  ),
                  const SizedBox(width: 10),
                  copyColumn,
                  const SizedBox(width: 10),
                  removePill,
                ],
              );
            },
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, thickness: 1, color: borderDivider),
          const SizedBox(height: 10),
          const Text(
            'Checkout is paused until the restaurant can fulfil every item.',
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
              Icon(
                Icons.chevron_right,
                size: 15,
                color: surfaceWhite,
              ),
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
              label: 'Delivery Fee',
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
                  color: primaryText,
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
              onPressed: canCheckout ? _proceedToCheckout : null,
              child: _isQuoting
                  ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: surfaceWhite,
                ),
              )
                  : const Text(
                'Continue to checkout',
                style: TextStyle(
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
        child: SizedBox(
          width: size,
          height: size,
          child: imageWidget,
        ),
      ),
    );
  }

  List<OrderItemPayload> _buildPayloadItems() {
    return widget.cart.entries
        .map((entry) {
      final parsedId = _extractNumericItemId(entry.key.id);
      final note = (_noteControllers[entry.key.id]?.text ?? '').trim();
      return <String, dynamic>{
        'item_id': parsedId,
        'qty': entry.value,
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
              child: const Icon(
                Icons.remove,
                size: 14,
                color: primaryText,
              ),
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
              child: const Icon(
                Icons.add,
                size: 14,
                color: primaryText,
              ),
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

  Future<void> _proceedToCheckout() async {
    await _refreshQuote();
    if (!mounted) return;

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

    final int subtotal = _quote?.subtotal ?? _fallbackSubtotal;
    final int authoritativeTotal =
        _quote?.total ?? (subtotal + (_quote?.deliveryFee ?? 0));
    final payloadItems = _buildPayloadItems();

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ReviewAndPlaceOrder(
          itemCount: _totalItems,
          subtotal: subtotal,
          total: authoritativeTotal,
          specialInstructions: _specialInstructionsController.text.trim(),
          items: payloadItems,
          onOrderPlaced: () {
            widget.cart.clear();
            for (final c in _noteControllers.values) {
              c.dispose();
            }
            _noteControllers.clear();
            widget.onCartChanged?.call();
          },
        ),
      ),
    );
    if (mounted) {
      _syncNoteControllers();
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
      _noteControllers.remove(item.id)?.dispose();
    }

    if (triggerSetState) {
      setState(mutate);
      widget.onCartChanged?.call();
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
    final activeIds = widget.cart.keys.map((e) => e.id).toSet();
    final staleIds =
    _noteControllers.keys.where((id) => !activeIds.contains(id)).toList();
    for (final id in staleIds) {
      _noteControllers.remove(id)?.dispose();
    }
    for (final item in widget.cart.keys) {
      _noteControllers.putIfAbsent(item.id, () => TextEditingController());
    }
  }

  void _updateQuantity(MenuItem item, int delta) {
    final current = widget.cart[item] ?? 0;
    if (delta < 0 && current <= 1) {
      return;
    }

    final next = current + delta;
    if (next <= 0) {
      return;
    }

    setState(() {
      widget.cart[item] = next;
    });
    widget.onCartChanged?.call();
    _refreshQuote();
  }
}