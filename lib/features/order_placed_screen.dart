import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:delicious_stop/features/main_navigation_screen.dart';
import 'package:delicious_stop/features/order_tracking_screen.dart';
import 'package:delicious_stop/services/menu_api_services.dart';

class OrderPlacedScreen extends StatefulWidget {
  final String orderId;
  final String trackingToken;
  final String orderType;
  final String customerName;
  final String customerPhone;
  final String deliveryAddress;
  final int itemCount;
  final int totalAmount;
  final int deliveryFee;
  final String specialInstructions;
  final String restaurantName;
  final String currency;

  const OrderPlacedScreen({
    super.key,
    required this.orderId,
    this.trackingToken = '',
    required this.orderType,
    required this.customerName,
    required this.customerPhone,
    required this.deliveryAddress,
    required this.itemCount,
    required this.totalAmount,
    this.deliveryFee = 0,
    this.specialInstructions = '',
    this.restaurantName = '',
    this.currency = 'PKR',
  });

  @override
  State<OrderPlacedScreen> createState() => _OrderPlacedScreenState();
}

class _OrderPlacedScreenState extends State<OrderPlacedScreen> {
  static const Color bgCream = Color(0xFFFAF8F5);
  static const Color surfaceWhite = Color(0xFFFFFFFF);
  static const Color darkCharcoal = Color(0xFF1C1815);
  static const Color mutedText = Color(0xFF665D55);
  static const Color primaryRed = Color(0xFFD81330);
  static const Color softRoseBg = Color(0xFFFDF1F2);
  static const Color softSandBg = Color(0xFFF4EFE6);
  static const Color softPillBg = Color(0xFFF3F1EC);
  static const Color borderStone = Color(0xFFE8E1D9);

  final AudioPlayer _audioPlayer = AudioPlayer();

  @override
  void initState() {
    super.initState();
    _playOrderBell();
  }

  @override
  void dispose() {
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> _playOrderBell() async {
    try {
      await HapticFeedback.heavyImpact();
      await _audioPlayer.setReleaseMode(ReleaseMode.stop);
      await _audioPlayer.play(AssetSource('sound/order_placed.mp3'));
    } catch (e) {
      debugPrint('Failed to play order bell: $e');
    }
  }

  List<String> get _orderCodes {
    return widget.orderId
        .split(',')
        .map((c) => c.trim())
        .where((c) => c.isNotEmpty)
        .toList();
  }

  bool get _isMultiOrder => _orderCodes.length > 1;

  String get _primaryOrderCode {
    final codes = _orderCodes;
    return codes.isNotEmpty ? codes.first : widget.orderId.trim();
  }

  String get _resolvedRestaurantName {
    if (widget.restaurantName.trim().isNotEmpty) {
      return widget.restaurantName.trim();
    }
    if (_isMultiOrder) return '${_orderCodes.length} restaurants';
    if (MenuApiService.activeRestaurantName.trim().isNotEmpty) {
      return MenuApiService.activeRestaurantName.trim();
    }
    return 'Hilton Restaurant';
  }

  String get _fulfillmentLabel {
    final normalized =
    widget.orderType.trim().toLowerCase().replaceAll('_', '-');
    if (normalized == 'delivery') return 'Delivery';
    if (normalized == 'dine-in') return 'Dine-in';
    return 'Pickup';
  }

  String _formatPrice(int amount) {
    return amount.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (Match m) => '${m[1]},',
    );
  }

  void _goToTracking(BuildContext context) {
    _audioPlayer.stop();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => OrderTrackingScreen(
          orderId: _primaryOrderCode,
          trackingToken: widget.trackingToken,
          orderType: widget.orderType,
          customerName: widget.customerName,
          customerPhone: widget.customerPhone,
          deliveryAddress: widget.deliveryAddress,
          itemCount: widget.itemCount,
          totalAmount: widget.totalAmount,
          specialInstructions: widget.specialInstructions,
        ),
      ),
    );
  }

  void _backToMenu(BuildContext context) {
    _audioPlayer.stop();
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        builder: (context) => const MainNavigationScreen(initialIndex: 1),
      ),
          (route) => false,
    );
  }

  void _copyOrderId(BuildContext context) {
    final cleaned = widget.orderId.trim();
    if (cleaned.isEmpty) return;
    Clipboard.setData(ClipboardData(text: cleaned));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: darkCharcoal,
          content: Text(
            _isMultiOrder
                ? 'Order codes ($cleaned) copied!'
                : 'Order ID $cleaned copied!',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Widget _buildOrderCodesWidget(BuildContext context) {
    final codes = _orderCodes;
    if (codes.length <= 1) {
      return GestureDetector(
        onTap: () => _copyOrderId(context),
        child: Text(
          _primaryOrderCode,
          softWrap: true,
          style: const TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w900,
            color: darkCharcoal,
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: () => _copyOrderId(context),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: codes
            .map(
              (code) => Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 4,
            ),
            decoration: BoxDecoration(
              color: softPillBg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: borderStone),
            ),
            child: Text(
              code,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: darkCharcoal,
              ),
            ),
          ),
        )
            .toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final int itemsSubtotal =
    (widget.totalAmount - widget.deliveryFee).clamp(0, 1 << 30);
    final String sentMessage = _isMultiOrder
        ? "We've sent your orders to $_resolvedRestaurantName."
        : "We've sent your order to $_resolvedRestaurantName.";

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _backToMenu(context);
        }
      },
      child: Scaffold(
        backgroundColor: bgCream,
        body: SafeArea(
          child: Column(
            children: [
              Container(
                height: 58,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                color: bgCream,
                child: Row(
                  children: [
                    Material(
                      color: surfaceWhite,
                      shape: const CircleBorder(
                        side: BorderSide(color: borderStone),
                      ),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => _backToMenu(context),
                        child: const SizedBox(
                          width: 40,
                          height: 40,
                          child: Icon(
                            Icons.close,
                            size: 18,
                            color: darkCharcoal,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'Order confirmation',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: darkCharcoal,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 22,
                      ),
                      decoration: BoxDecoration(
                        color: softRoseBg,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Column(
                        children: [
                          Container(
                            width: 56,
                            height: 56,
                            decoration: const BoxDecoration(
                              color: primaryRed,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.check,
                              color: surfaceWhite,
                              size: 28,
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'ORDER PLACED',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.9,
                              color: primaryRed,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            "You're all set!",
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                              color: darkCharcoal,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            sentMessage,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 13,
                              color: mutedText,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: surfaceWhite,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: borderStone),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _isMultiOrder
                                          ? 'ORDER CODES'
                                          : 'ORDER CODE',
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.7,
                                        color: mutedText,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    _buildOrderCodesWidget(context),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: softPillBg,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _fulfillmentLabel == 'Delivery'
                                          ? Icons.local_shipping_outlined
                                          : Icons.storefront_outlined,
                                      size: 14,
                                      color: darkCharcoal,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      _fulfillmentLabel,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: darkCharcoal,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Divider(height: 1, color: borderStone),
                          ),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(
                                  '${widget.itemCount} ${widget.itemCount == 1 ? 'item' : 'items'} · $_resolvedRestaurantName',
                                  softWrap: true,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    color: mutedText,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                '${widget.currency}${_formatPrice(itemsSubtotal)}',
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: darkCharcoal,
                                ),
                              ),
                            ],
                          ),
                          if (widget.deliveryFee > 0) ...[
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Delivery fee',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    color: mutedText,
                                  ),
                                ),
                                Text(
                                  '${widget.currency}${_formatPrice(widget.deliveryFee)}',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: darkCharcoal,
                                  ),
                                ),
                              ],
                            ),
                          ],
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Divider(height: 1, color: borderStone),
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Total',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: darkCharcoal,
                                ),
                              ),
                              Text(
                                '${widget.currency}${_formatPrice(widget.totalAmount)}',
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w900,
                                  color: primaryRed,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: softSandBg,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.payments_outlined,
                            size: 18,
                            color: darkCharcoal,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Cash on delivery',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: darkCharcoal,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Have ${widget.currency}${_formatPrice(widget.totalAmount)} ready. This order is saved on this device.',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    height: 17 / 12.5,
                                    color: mutedText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                color: bgCream,
                child: SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryRed,
                      foregroundColor: surfaceWhite,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: () => _goToTracking(context),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Track order',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        SizedBox(width: 6),
                        Icon(Icons.chevron_right, size: 18),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
