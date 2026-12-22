import 'dart:async';
import 'dart:convert';
import 'package:delicious_stop/features/cart_screen.dart';
import 'package:delicious_stop/features/main_navigation_screen.dart';
import 'package:delicious_stop/features/menu_screen.dart';
import 'package:delicious_stop/services/local_orders_storage.dart';
import 'package:delicious_stop/services/menu_api_services.dart';
import 'package:delicious_stop/services/order_api_service.dart';
import 'package:delicious_stop/theme/choorluk_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import 'rate_order.dart';

class RestaurantReviewEntry {
  final String reviewerName;
  final int rating;
  final String comment;
  final String badgeLabel;

  const RestaurantReviewEntry({
    required this.reviewerName,
    required this.rating,
    required this.comment,
    required this.badgeLabel,
  });

  factory RestaurantReviewEntry.fromApiJson(Map<String, dynamic> json) {
    final rawName = (json['name'] ?? '').toString().trim();
    final source = (json['source'] ?? '').toString().trim().toLowerCase();
    return RestaurantReviewEntry(
      reviewerName: rawName.isEmpty
          ? (source == 'pos_table' ? 'Dine-in guest' : 'Customer')
          : rawName,
      rating: ((json['rating'] as num?)?.toInt() ?? 0).clamp(0, 5),
      comment: (json['comment'] ?? '').toString().trim(),
      badgeLabel: source == 'pos_table' ? 'Dine-in review' : 'App order',
    );
  }
}

class OrderTrackingScreen extends StatefulWidget {
  final String orderId;
  final String trackingToken;
  final String orderType;
  final String customerName;
  final String customerPhone;
  final String deliveryAddress;
  final int itemCount;
  final int totalAmount;
  final String specialInstructions;

  /// Optional callback to open CartScreen / edit flow once wired to the backend.
  final VoidCallback? onEditOrder;

  const OrderTrackingScreen({
    super.key,
    required this.orderId,
    this.trackingToken = '',
    required this.orderType,
    this.customerName = '',
    this.customerPhone = '',
    this.deliveryAddress = '',
    this.itemCount = 0,
    this.totalAmount = 0,
    this.specialInstructions = '',
    this.onEditOrder,
  });

  @override
  State<OrderTrackingScreen> createState() => _OrderTrackingScreenState();
}

class _OrderTrackingScreenState extends State<OrderTrackingScreen>
    with WidgetsBindingObserver {
  static const Color softRoseBg = Color(0xFFFDF1F2);
  static const Color softGreenBg = Color(0xFFE7F5EC);
  static const Color greenText = Color(0xFF2E8B57);
  static const Duration _pollInterval = Duration(seconds: 10);

  static final Map<String, Map<String, DateTime>> _sessionStepTimestamps = {};

  final TextEditingController _trackIdController = TextEditingController();
  final TextEditingController _trackTokenController = TextEditingController();

  String _activeOrderId = '';
  String _activeTrackingToken = '';
  bool _showManualTracker = false;
  bool _showTokenField = false;
  bool _showReceiptExpanded = false;
  bool _reviewSubmitted = false;
  bool _isSavingEdit = false;

  Map<String, DateTime> _stepTimestamps = {};

  Timer? _pollTimer;
  OrderTrackingResponse? _tracking;
  bool _isLoading = true;
  bool _isFetching = false;
  String? _error;

  bool get _hasCredentials =>
      _activeOrderId.isNotEmpty && _activeTrackingToken.isNotEmpty;

  bool get _canEditOrder {
    if (_activeOrderId.isEmpty || _tracking == null) return false;
    final status = _canonicalStepKey(_tracking?.status);
    return status == 'placed';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _syncFromWidget();
    _initTracking();
  }

  @override
  void didUpdateWidget(covariant OrderTrackingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.orderId != widget.orderId ||
        oldWidget.trackingToken != widget.trackingToken) {
      _pollTimer?.cancel();
      _tracking = null;
      _error = null;
      _reviewSubmitted = false;
      _syncFromWidget();
      _initTracking();
    }
  }

  void _syncFromWidget() {
    _activeOrderId = widget.orderId.trim();
    _activeTrackingToken = widget.trackingToken.trim();
    if (_activeOrderId.isNotEmpty) {
      _trackIdController.text = _activeOrderId;
    }
    if (_activeTrackingToken.isNotEmpty) {
      _trackTokenController.text = _activeTrackingToken;
    }
    _loadCachedStepTimes();
  }

  void _loadCachedStepTimes() {
    _stepTimestamps = {};
    if (_activeOrderId.isEmpty) return;
    final cached = _sessionStepTimestamps[_activeOrderId.toLowerCase()];
    if (cached != null) {
      _stepTimestamps.addAll(cached);
    }
  }

  String _canonicalStepKey(String? status) {
    final s = (status ?? '').trim().toLowerCase();
    if (s.isEmpty || s == 'received') return 'placed';
    return s;
  }

  void _recordStepTime(String? status, {DateTime? at}) {
    if (_activeOrderId.isEmpty) return;
    final key = _canonicalStepKey(status);
    final validKeys = _steps.map((s) => s.key).toSet();
    if (!validKeys.contains(key)) return;

    final cacheKey = _activeOrderId.toLowerCase();
    final cache = _sessionStepTimestamps.putIfAbsent(
      cacheKey,
          () => <String, DateTime>{},
    );

    if (!cache.containsKey(key) || at != null) {
      cache[key] = at ?? DateTime.now();
    }
    _stepTimestamps[key] = cache[key]!;
  }

  String _formatStepTime(DateTime dt) {
    final hour24 = dt.hour;
    final hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
    final minute = dt.minute.toString().padLeft(2, '0');
    final period = hour24 >= 12 ? 'PM' : 'AM';
    return '${hour12.toString().padLeft(2, '0')}:$minute $period';
  }

  void _initTracking() {
    if (_hasCredentials || _activeOrderId.isNotEmpty) {
      _fetchStatus(initial: true);
      _startPolling();
    } else {
      setState(() {
        _isLoading = false;
        _showManualTracker = true;
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    _trackIdController.dispose();
    _trackTokenController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _pollTimer?.cancel();
    } else if (state == AppLifecycleState.resumed) {
      if (_tracking?.isFinal != true && _activeOrderId.isNotEmpty) {
        _fetchStatus();
        _startPolling();
      }
    }
  }

  void _startPolling() {
    _pollTimer?.cancel();
    if (_activeOrderId.isEmpty || _tracking?.isFinal == true) return;

    _pollTimer = Timer.periodic(_pollInterval, (_) {
      if (!mounted || _tracking?.isFinal == true) {
        _pollTimer?.cancel();
        return;
      }
      _fetchStatus();
    });
  }

  Future<void> _trackByManualId() async {
    final code = _trackIdController.text.trim();
    if (code.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Please paste a tracking ID first.')),
        );
      return;
    }

    String token = _trackTokenController.text.trim();
    if (token.isEmpty) {
      final savedOrders = await LocalOrdersStorage.getOrders();
      for (final o in savedOrders) {
        if (o.code.toLowerCase() == code.toLowerCase()) {
          token = o.trackingToken;
          break;
        }
      }
    }

    if (!mounted) return;
    _pollTimer?.cancel();
    setState(() {
      _activeOrderId = code;
      _activeTrackingToken = token;
      _tracking = null;
      _error = null;
      _reviewSubmitted = false;
      _isLoading = true;
      _loadCachedStepTimes();
    });

    await _fetchStatus(initial: true);
    _startPolling();
  }

  Future<void> _fetchStatus({bool initial = false}) async {
    if (_activeOrderId.isEmpty) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      return;
    }
    if (_isFetching) return;
    _isFetching = true;

    if (initial && mounted) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }

    try {
      final res = await OrderApiService.fetchOrderTracking(
        code: _activeOrderId,
        trackingToken: _activeTrackingToken,
      );
      if (!mounted) return;
      setState(() {
        _tracking = res;
        _isLoading = false;
        _error = null;
        _recordStepTime(res.status);
      });
      if (res.isFinal) {
        _pollTimer?.cancel();
        await LocalOrdersStorage.clearActiveSessionOrder();
      }
    } catch (e) {
      if (!mounted) return;
      final message = e.toString().replaceFirst('Exception: ', '');
      setState(() {
        _isLoading = false;
        _error = message;
        if (_activeTrackingToken.isEmpty) {
          _showManualTracker = true;
          _showTokenField = true;
        }
      });
    } finally {
      _isFetching = false;
    }
  }

  Future<void> _callPhone(String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: cleaned);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  void _backToMenu() {
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        builder: (_) => const MainNavigationScreen(initialIndex: 1),
      ),
          (route) => false,
    );
  }

  void _onEditOrderPressed() {
    if (!_canEditOrder || _isSavingEdit) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'This order has already been accepted and can no longer be edited.',
            ),
          ),
        );
      return;
    }

    if (widget.onEditOrder != null) {
      widget.onEditOrder!.call();
      return;
    }

    final tracking = _tracking;
    final hasItems = tracking != null && tracking.items.isNotEmpty;
    final slug = (tracking?.restaurantSlug ?? MenuApiService.activeRestaurantSlug)
        .trim();
    final restName =
    (tracking?.restaurantName ?? MenuApiService.activeRestaurantName)
        .trim();
    final fee = tracking?.deliveryFee ?? 0;

    showModalBottomSheet(
      context: context,
      backgroundColor: ChoorlukColors.brandAlabaster,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(ChoorlukRadius.xl),
        ),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: ChoorlukColors.lightOutlineVariant,
                    borderRadius: ChoorlukRadius.badgeBorderRadius,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Edit order',
                          style: ChoorlukTypography.titleMd(
                            color: ChoorlukColors.brandEspresso,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$_activeOrderId · Available until restaurant accepts',
                          style: ChoorlukTypography.bodySm(
                            color: ChoorlukColors.lightOnSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.close,
                      color: ChoorlukColors.brandEspresso,
                    ),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: ChoorlukColors.lightSurfaceContainerLowest,
                  borderRadius: ChoorlukRadius.cardBorderRadius,
                  border: Border.all(color: ChoorlukColors.lightOutlineVariant),
                ),
                child: hasItems
                    ? Column(
                  children: tracking.items
                      .map(
                        (item) => Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${item.qty} × ${item.name}',
                              style: ChoorlukTypography.bodyMd(
                                color: ChoorlukColors.brandEspresso,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            ChoorlukTheme.formatPrice(item.lineTotal),
                            style: ChoorlukTypography.monoMd(
                              color: ChoorlukColors.brandEspresso,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                      .toList(),
                )
                    : Text(
                  '${widget.itemCount} ${widget.itemCount == 1 ? 'item' : 'items'} in this order',
                  style: ChoorlukTypography.bodyMd(
                    color: ChoorlukColors.brandEspresso,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: ChoorlukColors.brandEspresso,
                        side: const BorderSide(
                          color: ChoorlukColors.lightOutlineVariant,
                        ),
                        minimumSize: const Size(0, 46),
                        shape: const StadiumBorder(),
                      ),
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Close'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.shopping_bag_outlined, size: 18),
                      label: const Text('Edit in cart'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: ChoorlukColors.brandCrimson,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        minimumSize: const Size(0, 46),
                        shape: const StadiumBorder(),
                      ),
                      onPressed: () async {
                        Navigator.pop(ctx);
                        if (!mounted) return;

                        final editableCart = <MenuItem, int>{};
                        if (tracking != null) {
                          for (var i = 0; i < tracking.items.length; i++) {
                            final tItem = tracking.items[i];
                            final idPart = tItem.itemId > 0 ? tItem.itemId : i;
                            final menuItem = MenuItem(
                              id: '${slug}_$idPart',
                              title: tItem.name,
                              subtitle: tItem.note ?? '',
                              price: tItem.unitPrice,
                              category: 'Order',
                              imagePath: '',
                              restaurantSlug: slug,
                              restaurantName: restName,
                              restaurantDeliveryFee: fee,
                            );
                            editableCart[menuItem] = tItem.qty;
                          }
                        }

                        final updatedItems =
                        await Navigator.push<List<OrderItemPayload>>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => CartScreen(
                              cart: editableCart,
                              editingOrderCode: _activeOrderId,
                              editingTrackingToken: _activeTrackingToken,
                            ),
                          ),
                        );

                        if (updatedItems == null ||
                            updatedItems.isEmpty ||
                            !mounted) {
                          return;
                        }

                        setState(() => _isSavingEdit = true);
                        try {
                          final updatedTracking =
                          await OrderApiService.updateOrder(
                            code: _activeOrderId,
                            trackingToken: _activeTrackingToken,
                            items: updatedItems,
                            restaurantSlug: slug,
                          );
                          if (!mounted) return;
                          setState(() {
                            _tracking = updatedTracking;
                            _error = null;
                            _recordStepTime(updatedTracking.status);
                          });
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(
                              const SnackBar(content: Text('Order updated.')),
                            );
                        } catch (e) {
                          if (!mounted) return;
                          final msg = e
                              .toString()
                              .replaceFirst('Exception: ', '');
                          if (msg.contains('409') || msg.contains('422')) {
                            await _fetchStatus();
                          }
                          if (!mounted) return;
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(
                              SnackBar(
                                content: Text(msg),
                                backgroundColor: ChoorlukColors.brandCrimson,
                              ),
                            );
                        } finally {
                          if (mounted) setState(() => _isSavingEdit = false);
                        }
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openRiderLocationSheet() {
    final lat = _tracking?.riderLat;
    final lng = _tracking?.riderLng;
    final riderName = _tracking?.riderName ?? 'Rider';

    if (lat == null || lng == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Rider live location is not available yet.'),
          ),
        );
      return;
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: ChoorlukColors.brandAlabaster,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(ChoorlukRadius.xl),
        ),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: ChoorlukColors.lightOutlineVariant,
                borderRadius: ChoorlukRadius.badgeBorderRadius,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '$riderName • Live Location',
                  style: ChoorlukTypography.titleMd(
                    color: ChoorlukColors.brandEspresso,
                  ),
                ),
                IconButton(
                  icon: const Icon(
                    Icons.close,
                    color: ChoorlukColors.brandEspresso,
                  ),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
            const SizedBox(height: ChoorlukSpacing.gutterSm),
            RiderLiveMapCard(
              riderLat: lat,
              riderLng: lng,
              riderName: riderName,
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: ChoorlukColors.brandEspresso,
                  side: const BorderSide(
                    color: ChoorlukColors.lightOutlineVariant,
                  ),
                  shape: const StadiumBorder(),
                ),
                onPressed: () async {
                  final uri = Uri.parse(
                    'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
                  );
                  if (await canLaunchUrl(uri)) {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                },
                icon: const Icon(Icons.open_in_new, size: 18),
                label: Text(
                  'Open in Google Maps',
                  style: ChoorlukTypography.labelLg(
                    color: ChoorlukColors.brandEspresso,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _bannerSubtitleForStatus(String status) {
    if (_activeOrderId.isEmpty) {
      return 'Enter an order ID above to start live tracking.';
    }
    if (status == 'completed') {
      return '$_activeOrderId · Paid in cash';
    }
    if (_tracking?.cancelReason != null &&
        _tracking!.cancelReason!.trim().isNotEmpty) {
      return _tracking!.cancelReason!.trim();
    }
    switch (status) {
      case 'placed':
      case 'received':
        return 'Waiting for the restaurant to accept your order.';
      case 'accepted':
        return 'The restaurant accepted your order.';
      case 'preparing':
        return 'The kitchen is preparing your food.';
      case 'ready':
        return _isDelivery
            ? 'Your order is ready for rider pickup.'
            : 'Your order is ready.';
      case 'out_for_delivery':
        return 'Your rider has picked up your order.';
      default:
        return _isDelivery
            ? 'Tracking your delivery order.'
            : 'Tracking your order.';
    }
  }

  String get _effectiveOrderType => _tracking?.type ?? widget.orderType;

  bool get _isDelivery => _effectiveOrderType.toLowerCase() == 'delivery';

  bool get _isDineIn {
    final normalized = _effectiveOrderType.toLowerCase().replaceAll('_', '-');
    return normalized == 'dine-in';
  }

  List<({String key, String title, String subtitle})> get _steps {
    if (_isDelivery) {
      return const [
        (
        key: 'placed',
        title: 'Sent to restaurant',
        subtitle: 'Waiting for the restaurant to confirm.',
        ),
        (
        key: 'accepted',
        title: 'Order accepted',
        subtitle: 'The restaurant has confirmed your order.',
        ),
        (
        key: 'preparing',
        title: 'Being prepared',
        subtitle: 'The kitchen is cooking your food.',
        ),
        (
        key: 'ready',
        title: 'Ready',
        subtitle: 'Packed and ready for rider pickup.',
        ),
        (
        key: 'out_for_delivery',
        title: 'On the way',
        subtitle: 'Your rider is heading to your address.',
        ),
        (
        key: 'completed',
        title: 'Delivered',
        subtitle: 'Enjoy your meal!',
        ),
      ];
    }
    return [
      const (
      key: 'placed',
      title: 'Sent to restaurant',
      subtitle: 'Waiting for the restaurant to confirm.',
      ),
      const (
      key: 'accepted',
      title: 'Order accepted',
      subtitle: 'The restaurant has confirmed your order.',
      ),
      const (
      key: 'preparing',
      title: 'Being prepared',
      subtitle: 'The kitchen is cooking your food.',
      ),
      const (
      key: 'ready',
      title: 'Ready',
      subtitle: 'Your order is ready at the counter.',
      ),
      (
      key: 'completed',
      title: _isDineIn ? 'Served' : 'Picked up',
      subtitle: 'Enjoy your meal!',
      ),
    ];
  }

  int _currentStepIndex(String status) {
    if (_isDelivery) {
      switch (status) {
        case 'placed':
        case 'received':
          return 0;
        case 'accepted':
          return 1;
        case 'preparing':
          return 2;
        case 'ready':
          return 3;
        case 'out_for_delivery':
          return 4;
        case 'completed':
          return 5;
        default:
          return 0;
      }
    } else {
      switch (status) {
        case 'placed':
        case 'received':
          return 0;
        case 'accepted':
          return 1;
        case 'preparing':
          return 2;
        case 'ready':
          return 3;
        case 'completed':
          return 4;
        default:
          return 0;
      }
    }
  }

  Widget _buildEditOrderCard({required bool isTerminated}) {
    if (_activeOrderId.isEmpty || isTerminated || _tracking == null) {
      return const SizedBox.shrink();
    }

    final acceptedTime = _stepTimestamps['accepted'];

    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeInOut,
      alignment: Alignment.topCenter,
      child: _canEditOrder
          ? Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: ChoorlukColors.lightSurfaceContainerLowest,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: ChoorlukColors.brandCrimson.withValues(alpha: 0.28),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: const BoxDecoration(
                color: softRoseBg,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.edit_note_rounded,
                size: 20,
                color: ChoorlukColors.brandCrimson,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Need to change your order?',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ChoorlukTypography.titleMd(
                      color: ChoorlukColors.brandEspresso,
                    ).copyWith(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    'Editable until the restaurant accepts.',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ChoorlukTypography.bodySm(
                      color: ChoorlukColors.lightOnSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton.icon(
              onPressed: _isSavingEdit ? null : _onEditOrderPressed,
              icon: _isSavingEdit
                  ? const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
                  : const Icon(Icons.edit_outlined, size: 15),
              label: Text(_isSavingEdit ? 'Saving' : 'Edit'),
              style: ElevatedButton.styleFrom(
                backgroundColor: ChoorlukColors.brandCrimson,
                foregroundColor: ChoorlukColors.lightOnPrimary,
                elevation: 0,
                minimumSize: Size.zero,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: const StadiumBorder(),
                textStyle: ChoorlukTypography.labelMd(
                  color: ChoorlukColors.lightOnPrimary,
                ).copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      )
          : Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: ChoorlukColors.lightSurfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: ChoorlukColors.lightOutlineVariant),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.lock_outline_rounded,
              size: 15,
              color: ChoorlukColors.lightOnSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                acceptedTime != null
                    ? 'Order accepted at ${_formatStepTime(acceptedTime)} · Editing closed'
                    : 'Order accepted · Editing is now closed',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ChoorlukTypography.bodySm(
                  color: ChoorlukColors.lightOnSurfaceVariant,
                ).copyWith(
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBillRow({required String label, required String value}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: ChoorlukTypography.bodyMd(
            color: ChoorlukColors.lightOnSurfaceVariant,
          ),
        ),
        Text(
          value,
          style: ChoorlukTypography.monoMd(
            color: ChoorlukColors.brandEspresso,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = _tracking?.status ?? 'placed';
    final statusLabel = _tracking?.statusLabel ?? 'Sent to restaurant';
    final isCompletedOrder = status == 'completed' || _reviewSubmitted;
    final isTerminated = status == 'cancelled' || status == 'rejected';
    final activeStep = _currentStepIndex(status);
    final total = _tracking?.total ?? widget.totalAmount;
    final subtotal = _tracking?.subtotal ?? 0;
    final deliveryFee = _tracking?.deliveryFee ?? 0;
    final extraCharges = _tracking != null
        ? (total - subtotal - deliveryFee).clamp(0, 1 << 30)
        : 0;
    final hasRiderCoords =
        _tracking?.riderLat != null && _tracking?.riderLng != null;
    final restaurantSlug =
    (_tracking?.restaurantSlug ?? MenuApiService.activeRestaurantSlug)
        .trim();
    final restaurantTitle = (_tracking?.restaurantName ??
        (MenuApiService.activeRestaurantName.trim().isNotEmpty
            ? MenuApiService.activeRestaurantName.trim()
            : 'Restaurant'))
        .trim();
    final modeUpper =
    _isDelivery ? 'DELIVERY' : (_isDineIn ? 'DINE-IN' : 'PICKUP');

    if (status == 'completed' &&
        !_reviewSubmitted &&
        _activeTrackingToken.isNotEmpty) {
      return RateOrderScreen(
        orderCode: _activeOrderId,
        trackingToken: _activeTrackingToken,
        restaurantName: restaurantTitle,
        onSubmitted: () => setState(() => _reviewSubmitted = true),
        onSkip: () => setState(() => _reviewSubmitted = true),
      );
    }

    if (isCompletedOrder) {
      return CompletedOrderReviewsScreen(
        restaurantSlug: restaurantSlug,
        restaurantName: restaurantTitle,
        onBack: () {
          if (Navigator.canPop(context)) {
            Navigator.pop(context);
          } else {
            _backToMenu();
          }
        },
        onBackToMenu: _backToMenu,
      );
    }

    return Scaffold(
      backgroundColor: ChoorlukColors.brandAlabaster,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: RefreshIndicator(
                color: ChoorlukColors.brandCrimson,
                onRefresh: _fetchStatus,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
                  children: [
                    Row(
                      children: [
                        Material(
                          color: ChoorlukColors.lightSurfaceContainerLowest,
                          shape: const CircleBorder(
                            side: BorderSide(
                              color: ChoorlukColors.lightOutlineVariant,
                            ),
                          ),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () {
                              if (Navigator.canPop(context)) {
                                Navigator.pop(context);
                              } else {
                                Navigator.pushReplacement(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) =>
                                    const MainNavigationScreen(),
                                  ),
                                );
                              }
                            },
                            child: const SizedBox(
                              width: 40,
                              height: 40,
                              child: Icon(
                                Icons.arrow_back,
                                size: 18,
                                color: ChoorlukColors.brandEspresso,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Track order',
                                style: ChoorlukTypography.headlineSm(
                                  color: ChoorlukColors.brandEspresso,
                                ),
                              ),
                              if (_activeOrderId.isNotEmpty)
                                Text(
                                  _activeOrderId,
                                  style: ChoorlukTypography.monoMd(
                                    color: ChoorlukColors.lightOnSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (_activeOrderId.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: softGreenBg,
                              borderRadius: ChoorlukRadius.pillBorderRadius,
                            ),
                            child: Text(
                              'Live',
                              style: ChoorlukTypography.labelMd(
                                color: greenText,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        gradient: isTerminated
                            ? null
                            : const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            ChoorlukColors.brandBurgundy,
                            ChoorlukColors.brandEspresso,
                          ],
                        ),
                        color: isTerminated
                            ? ChoorlukColors.brandCrimson
                            : ChoorlukColors.brandEspresso,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '$modeUpper · ${restaurantTitle.toUpperCase()}',
                            style: ChoorlukTypography.labelMd(
                              color: isTerminated
                                  ? Colors.white70
                                  : ChoorlukColors.accentGold,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _activeOrderId.isEmpty
                                ? 'No active order yet'
                                : statusLabel,
                            style: ChoorlukTypography.headlineMd(
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _bannerSubtitleForStatus(status),
                            style: ChoorlukTypography.bodyMd(
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _buildEditOrderCard(isTerminated: isTerminated),
                    if (_isLoading)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(
                          child: CircularProgressIndicator(
                            color: ChoorlukColors.brandCrimson,
                          ),
                        ),
                      ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(
                          _error!,
                          style: ChoorlukTypography.bodyMd(
                            color: ChoorlukColors.brandCrimson,
                          ),
                        ),
                      ),
                    if (!isTerminated && _activeOrderId.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: ChoorlukColors.lightSurfaceContainerLowest,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: ChoorlukColors.lightOutlineVariant,
                          ),
                        ),
                        child: _ChoorlukOrderStepper(
                          currentStepIndex: activeStep,
                          isOrderFinished: status == 'completed',
                          steps: _steps.map((s) {
                            final stepTime = _stepTimestamps[s.key];
                            return (
                            title: s.title,
                            subtitle: s.subtitle,
                            timeText: stepTime != null
                                ? _formatStepTime(stepTime)
                                : null,
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                    if (_tracking?.riderName != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: ChoorlukColors.lightSurfaceContainerLowest,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: ChoorlukColors.lightOutlineVariant,
                          ),
                        ),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 38,
                                  height: 38,
                                  decoration: const BoxDecoration(
                                    color: softRoseBg,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.local_shipping_outlined,
                                    size: 18,
                                    color: ChoorlukColors.brandCrimson,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _tracking!.riderName!,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: ChoorlukTypography.titleMd(
                                          color: ChoorlukColors.brandEspresso,
                                        ),
                                      ),
                                      Text(
                                        'Delivery rider',
                                        style: ChoorlukTypography.bodySm(
                                          color: ChoorlukColors
                                              .lightOnSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                if (_tracking!.riderPhone != null) ...[
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () =>
                                          _callPhone(_tracking!.riderPhone!),
                                      icon: const Icon(
                                        Icons.phone_outlined,
                                        size: 15,
                                      ),
                                      label: const Text(
                                        'Call',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor:
                                        ChoorlukColors.brandEspresso,
                                        side: const BorderSide(
                                          color: ChoorlukColors
                                              .lightOutlineVariant,
                                        ),
                                        shape: const StadiumBorder(),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                Expanded(
                                  child: TextButton.icon(
                                    onPressed: _openRiderLocationSheet,
                                    icon: const Icon(
                                      Icons.location_on_outlined,
                                      size: 15,
                                    ),
                                    label: const Text(
                                      'Live map',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    style: TextButton.styleFrom(
                                      backgroundColor: softRoseBg,
                                      foregroundColor:
                                      ChoorlukColors.brandCrimson,
                                      shape: const StadiumBorder(),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (_isDelivery &&
                                status == 'out_for_delivery' &&
                                hasRiderCoords) ...[
                              const SizedBox(height: 12),
                              RiderLiveMapCard(
                                riderLat: _tracking!.riderLat!,
                                riderLng: _tracking!.riderLng!,
                                riderName: _tracking!.riderName ?? 'Rider',
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: ChoorlukColors.lightSurfaceContainerLowest,
                        borderRadius: ChoorlukRadius.cardBorderRadius,
                        border: Border.all(
                          color: ChoorlukColors.lightOutlineVariant,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          InkWell(
                            onTap: () => setState(
                                  () => _showManualTracker = !_showManualTracker,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Track another order',
                                        style: ChoorlukTypography.titleMd(
                                          color: ChoorlukColors.brandEspresso,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Use a saved order or open its private tracking link.',
                                        style: ChoorlukTypography.bodySm(
                                          color: ChoorlukColors
                                              .lightOnSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  _showManualTracker
                                      ? Icons.keyboard_arrow_up
                                      : Icons.keyboard_arrow_down,
                                  color: ChoorlukColors.lightOnSurfaceVariant,
                                ),
                              ],
                            ),
                          ),
                          if (_showManualTracker) ...[
                            const SizedBox(height: 10),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _trackIdController,
                                    onSubmitted: (_) => _trackByManualId(),
                                    style: ChoorlukTypography.bodyMd(
                                      color: ChoorlukColors.brandEspresso,
                                    ),
                                    decoration: InputDecoration(
                                      isDense: true,
                                      hintText:
                                      'Paste tracking ID (e.g. CH-ZRS3WU)',
                                      hintStyle: ChoorlukTypography.bodySm(
                                        color: ChoorlukColors
                                            .lightOnSurfaceVariant,
                                      ),
                                      filled: true,
                                      fillColor: ChoorlukColors.brandAlabaster,
                                      contentPadding:
                                      const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 11,
                                      ),
                                      border: OutlineInputBorder(
                                        borderRadius:
                                        ChoorlukRadius.inputBorderRadius,
                                        borderSide: const BorderSide(
                                          color: ChoorlukColors
                                              .lightOutlineVariant,
                                        ),
                                      ),
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius:
                                        ChoorlukRadius.inputBorderRadius,
                                        borderSide: const BorderSide(
                                          color: ChoorlukColors
                                              .lightOutlineVariant,
                                        ),
                                      ),
                                      focusedBorder: OutlineInputBorder(
                                        borderRadius:
                                        ChoorlukRadius.inputBorderRadius,
                                        borderSide: const BorderSide(
                                          color: ChoorlukColors.brandCrimson,
                                          width: 1.5,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: ChoorlukSpacing.gutterSm),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor:
                                    ChoorlukColors.brandCrimson,
                                    foregroundColor:
                                    ChoorlukColors.lightOnPrimary,
                                    minimumSize: const Size(0, 42),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 10,
                                    ),
                                    tapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                                    shape: RoundedRectangleBorder(
                                      borderRadius:
                                      ChoorlukRadius.inputBorderRadius,
                                    ),
                                  ),
                                  onPressed: _trackByManualId,
                                  child: Text(
                                    'Track',
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.fade,
                                    style: ChoorlukTypography.labelLg(
                                      color: ChoorlukColors.lightOnPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (_showTokenField) ...[
                              const SizedBox(height: 8),
                              TextField(
                                controller: _trackTokenController,
                                onSubmitted: (_) => _trackByManualId(),
                                style: ChoorlukTypography.bodyMd(
                                  color: ChoorlukColors.brandEspresso,
                                ),
                                decoration: InputDecoration(
                                  isDense: true,
                                  hintText:
                                  'Tracking token (optional if saved locally)',
                                  hintStyle: ChoorlukTypography.bodySm(
                                    color: ChoorlukColors
                                        .lightOnSurfaceVariant,
                                  ),
                                  filled: true,
                                  fillColor: ChoorlukColors.brandAlabaster,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 11,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius:
                                    ChoorlukRadius.inputBorderRadius,
                                    borderSide: const BorderSide(
                                      color: ChoorlukColors
                                          .lightOutlineVariant,
                                    ),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius:
                                    ChoorlukRadius.inputBorderRadius,
                                    borderSide: const BorderSide(
                                      color: ChoorlukColors
                                          .lightOutlineVariant,
                                    ),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius:
                                    ChoorlukRadius.inputBorderRadius,
                                    borderSide: const BorderSide(
                                      color: ChoorlukColors.brandCrimson,
                                      width: 1.5,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ],
                      ),
                    ),
                    if (_tracking?.restaurantName != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          color: ChoorlukColors.lightSurfaceContainerLowest,
                          borderRadius: ChoorlukRadius.cardBorderRadius,
                          border: Border.all(
                            color: ChoorlukColors.lightOutlineVariant,
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.phone_outlined,
                              size: 17,
                              color: ChoorlukColors.brandCrimson,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _tracking!.restaurantName!,
                                style: ChoorlukTypography.titleMd(
                                  color: ChoorlukColors.brandEspresso,
                                ),
                              ),
                            ),
                            if (_tracking!.restaurantPhone != null)
                              GestureDetector(
                                onTap: () =>
                                    _callPhone(_tracking!.restaurantPhone!),
                                child: Text(
                                  _tracking!.restaurantPhone!,
                                  style: ChoorlukTypography.bodySm(
                                    color: ChoorlukColors
                                        .lightOnSurfaceVariant,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                    if (_activeOrderId.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: ChoorlukColors.lightSurfaceContainerLowest,
                          borderRadius: ChoorlukRadius.cardBorderRadius,
                          border: Border.all(
                            color: ChoorlukColors.lightOutlineVariant,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            InkWell(
                              onTap: () => setState(
                                    () =>
                                _showReceiptExpanded = !_showReceiptExpanded,
                              ),
                              child: Row(
                                mainAxisAlignment:
                                MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Receipt',
                                    style: ChoorlukTypography.titleMd(
                                      color: ChoorlukColors.brandEspresso,
                                    ),
                                  ),
                                  Icon(
                                    _showReceiptExpanded
                                        ? Icons.keyboard_arrow_up
                                        : Icons.keyboard_arrow_down,
                                    color: ChoorlukColors.lightOnSurfaceVariant,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    (_tracking != null &&
                                        _tracking!.items.isNotEmpty)
                                        ? '${_tracking!.items.first.qty} × ${_tracking!.items.first.name}'
                                        : '${widget.itemCount} ${widget.itemCount == 1 ? 'item' : 'items'}',
                                    style: ChoorlukTypography.bodyMd(
                                      color:
                                      ChoorlukColors.lightOnSurfaceVariant,
                                    ),
                                  ),
                                ),
                                Text(
                                  ChoorlukTheme.formatPrice(total),
                                  style: ChoorlukTypography.monoMd(
                                    color: ChoorlukColors.brandEspresso,
                                  ),
                                ),
                              ],
                            ),
                            if (_showReceiptExpanded) ...[
                              const Divider(
                                height: 18,
                                color: ChoorlukColors.lightOutlineVariant,
                              ),
                              if (_tracking != null &&
                                  _tracking!.items.isNotEmpty)
                                ..._tracking!.items.map(
                                      (item) => Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: Row(
                                      mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '${item.qty} × ${item.name}',
                                            style: ChoorlukTypography.bodyMd(
                                              color:
                                              ChoorlukColors.brandEspresso,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          ChoorlukTheme.formatPrice(
                                            item.lineTotal,
                                          ),
                                          style: ChoorlukTypography.monoMd(
                                            color: ChoorlukColors.brandEspresso,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              if (_tracking != null) ...[
                                const SizedBox(height: 4),
                                _buildBillRow(
                                  label: 'Subtotal',
                                  value: ChoorlukTheme.formatPrice(subtotal),
                                ),
                                if (deliveryFee > 0) ...[
                                  const SizedBox(height: 6),
                                  _buildBillRow(
                                    label: 'Delivery fee',
                                    value:
                                    ChoorlukTheme.formatPrice(deliveryFee),
                                  ),
                                ],
                                if (extraCharges > 0) ...[
                                  const SizedBox(height: 6),
                                  _buildBillRow(
                                    label: 'Charges',
                                    value:
                                    ChoorlukTheme.formatPrice(extraCharges),
                                  ),
                                ],
                                const SizedBox(height: 8),
                                _buildBillRow(
                                  label: 'Total',
                                  value: ChoorlukTheme.formatPrice(total),
                                ),
                              ],
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class CompletedOrderReviewsScreen extends StatefulWidget {
  final String restaurantSlug;
  final String restaurantName;
  final VoidCallback? onBack;
  final VoidCallback? onBackToMenu;

  const CompletedOrderReviewsScreen({
    super.key,
    required this.restaurantSlug,
    required this.restaurantName,
    this.onBack,
    this.onBackToMenu,
  });

  @override
  State<CompletedOrderReviewsScreen> createState() =>
      _CompletedOrderReviewsScreenState();
}

class _CompletedOrderReviewsScreenState
    extends State<CompletedOrderReviewsScreen> {
  static const Color softRoseBg = Color(0xFFFDF1F2);
  static const Color barTrackBg = Color(0xFFF0ECE6);

  bool _isLoading = true;
  String? _error;
  double _averageRating = 0.0;
  int _totalReviews = 0;
  Map<int, int> _starCounts = const {5: 0, 4: 0, 3: 0, 2: 0, 1: 0};
  List<RestaurantReviewEntry> _reviews = const [];

  @override
  void initState() {
    super.initState();
    _fetchApiReviews();
  }

  Future<void> _fetchApiReviews() async {
    final slug = widget.restaurantSlug.trim();
    if (slug.isEmpty) {
      setState(() {
        _isLoading = false;
        _error = 'Restaurant slug not found.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final uri = Uri.parse(
        'https://hub.choorluk.com/api/v1/restaurants/$slug/reviews?page=1',
      );
      final response = await http
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 15));

      if (!mounted) return;

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final summary = (decoded['summary'] as Map<String, dynamic>?) ?? {};
        final starsJson = (summary['stars'] as Map<String, dynamic>?) ?? {};
        final dataList = (decoded['data'] as List?) ?? const [];
        final parsedReviews = dataList
            .whereType()
            .map(
              (e) => RestaurantReviewEntry.fromApiJson(
            Map<String, dynamic>.from(e),
          ),
        )
            .toList(growable: false);
        final parsedStars = <int, int>{
          5: (starsJson['5'] as num?)?.toInt() ?? 0,
          4: (starsJson['4'] as num?)?.toInt() ?? 0,
          3: (starsJson['3'] as num?)?.toInt() ?? 0,
          2: (starsJson['2'] as num?)?.toInt() ?? 0,
          1: (starsJson['1'] as num?)?.toInt() ?? 0,
        };

        setState(() {
          _averageRating = (summary['rating'] as num?)?.toDouble() ?? 0.0;
          _totalReviews =
              (summary['count'] as num?)?.toInt() ?? parsedReviews.length;
          _starCounts = parsedStars;
          _reviews = parsedReviews;
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = 'Failed to load reviews (${response.statusCode}).';
          _isLoading = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Something went wrong, please try again.';
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxCount = _starCounts.values.isEmpty
        ? 1
        : _starCounts.values.reduce((a, b) => a > b ? a : b).clamp(1, 1 << 30);

    return Scaffold(
      backgroundColor: ChoorlukColors.brandAlabaster,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              color: ChoorlukColors.brandAlabaster,
              child: Row(
                children: [
                  Material(
                    color: ChoorlukColors.lightSurfaceContainerLowest,
                    shape: const CircleBorder(
                      side: BorderSide(
                        color: ChoorlukColors.lightOutlineVariant,
                      ),
                    ),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: widget.onBack ?? () => Navigator.pop(context),
                      child: const SizedBox(
                        width: 40,
                        height: 40,
                        child: Icon(
                          Icons.arrow_back,
                          size: 18,
                          color: ChoorlukColors.brandEspresso,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Reviews',
                          style: ChoorlukTypography.headlineSm(
                            color: ChoorlukColors.brandEspresso,
                          ),
                        ),
                        Text(
                          widget.restaurantName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ChoorlukTypography.bodySm(
                            color: ChoorlukColors.lightOnSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _isLoading
                  ? const Center(
                child: CircularProgressIndicator(
                  color: ChoorlukColors.brandCrimson,
                ),
              )
                  : _error != null
                  ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: ChoorlukTypography.bodyMd(
                          color: ChoorlukColors.brandEspresso,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor:
                          ChoorlukColors.brandCrimson,
                          foregroundColor:
                          ChoorlukColors.lightOnPrimary,
                        ),
                        onPressed: _fetchApiReviews,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              )
                  : RefreshIndicator(
                color: ChoorlukColors.brandCrimson,
                onRefresh: _fetchApiReviews,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: ChoorlukColors
                            .lightSurfaceContainerLowest,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: ChoorlukColors.lightOutlineVariant,
                        ),
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment:
                            MainAxisAlignment.spaceBetween,
                            crossAxisAlignment:
                            CrossAxisAlignment.center,
                            children: [
                              Text(
                                _totalReviews > 0
                                    ? _averageRating.toStringAsFixed(1)
                                    : '0.0',
                                style: ChoorlukTypography.headlineLg(
                                  color: ChoorlukColors.brandEspresso,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: softRoseBg,
                                  borderRadius: ChoorlukRadius
                                      .pillBorderRadius,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.star_rounded,
                                      size: 14,
                                      color: ChoorlukColors
                                          .brandCrimson,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '$_totalReviews reviews',
                                      style:
                                      ChoorlukTypography.labelMd(
                                        color: ChoorlukColors
                                            .brandCrimson,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          ...List.generate(5, (idx) {
                            final star = 5 - idx;
                            final count = _starCounts[star] ?? 0;
                            final ratio = count / maxCount;
                            return Padding(
                              padding: EdgeInsets.only(
                                bottom: idx < 4 ? 10 : 0,
                              ),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 16,
                                    child: Text(
                                      '$star',
                                      style:
                                      ChoorlukTypography.monoMd(
                                        color: ChoorlukColors
                                            .lightOnSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: ClipRRect(
                                      borderRadius: ChoorlukRadius
                                          .pillBorderRadius,
                                      child: Container(
                                        height: 7,
                                        color: barTrackBg,
                                        alignment:
                                        Alignment.centerLeft,
                                        child: FractionallySizedBox(
                                          widthFactor:
                                          ratio.clamp(0.0, 1.0),
                                          child: Container(
                                            height: 7,
                                            decoration: BoxDecoration(
                                              color: ChoorlukColors
                                                  .brandCrimson,
                                              borderRadius:
                                              ChoorlukRadius
                                                  .pillBorderRadius,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  SizedBox(
                                    width: 24,
                                    child: Text(
                                      '$count',
                                      textAlign: TextAlign.right,
                                      style:
                                      ChoorlukTypography.monoMd(
                                        color: ChoorlukColors
                                            .lightOnSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                    if (_reviews.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: ChoorlukColors
                                .lightSurfaceContainerLowest,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: ChoorlukColors
                                  .lightOutlineVariant,
                            ),
                          ),
                          child: Text(
                            'No reviews yet for ${widget.restaurantName}.',
                            textAlign: TextAlign.center,
                            style: ChoorlukTypography.bodyMd(
                              color: ChoorlukColors
                                  .lightOnSurfaceVariant,
                            ),
                          ),
                        ),
                      )
                    else
                      ..._reviews.map(
                            (review) => Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: ChoorlukColors
                                  .lightSurfaceContainerLowest,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: ChoorlukColors
                                    .lightOutlineVariant,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment:
                              CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                  MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        review.reviewerName,
                                        maxLines: 1,
                                        overflow:
                                        TextOverflow.ellipsis,
                                        style: ChoorlukTypography
                                            .titleMd(
                                          color: ChoorlukColors
                                              .brandEspresso,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding:
                                      const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: ChoorlukColors
                                            .lightSurfaceContainerLow,
                                        borderRadius: ChoorlukRadius
                                            .pillBorderRadius,
                                      ),
                                      child: Text(
                                        review.badgeLabel,
                                        style: ChoorlukTypography
                                            .labelSm(
                                          color: ChoorlukColors
                                              .lightOnSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: List.generate(5, (i) {
                                    final filled = i < review.rating;
                                    return Icon(
                                      filled
                                          ? Icons.star_rounded
                                          : Icons.star_border_rounded,
                                      size: 15,
                                      color: filled
                                          ? ChoorlukColors
                                          .brandCrimson
                                          : ChoorlukColors
                                          .lightOnSurfaceVariant,
                                    );
                                  }),
                                ),
                                if (review.comment.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    review.comment,
                                    style: ChoorlukTypography.bodyMd(
                                      color: ChoorlukColors
                                          .lightOnSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              color: ChoorlukColors.brandAlabaster,
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: ChoorlukColors.brandCrimson,
                    foregroundColor: ChoorlukColors.lightOnPrimary,
                    elevation: 0,
                    shape: const StadiumBorder(),
                  ),
                  onPressed: widget.onBackToMenu,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'Back to menu',
                        style: ChoorlukTypography.labelLg(
                          color: ChoorlukColors.lightOnPrimary,
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Icon(Icons.chevron_right, size: 18),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class RiderLiveMapCard extends StatefulWidget {
  final double riderLat;
  final double riderLng;
  final String riderName;

  const RiderLiveMapCard({
    super.key,
    required this.riderLat,
    required this.riderLng,
    required this.riderName,
  });

  @override
  State<RiderLiveMapCard> createState() => _RiderLiveMapCardState();
}

class _RiderLiveMapCardState extends State<RiderLiveMapCard> {
  final MapController _mapController = MapController();

  @override
  void didUpdateWidget(covariant RiderLiveMapCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.riderLat != widget.riderLat ||
        oldWidget.riderLng != widget.riderLng) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _mapController.move(
          LatLng(widget.riderLat, widget.riderLng),
          _mapController.camera.zoom,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final riderPoint = LatLng(widget.riderLat, widget.riderLng);

    return Container(
      height: 150,
      decoration: BoxDecoration(
        color: ChoorlukColors.lightSurfaceContainerLowest,
        borderRadius: ChoorlukRadius.cardBorderRadius,
        border: Border.all(color: ChoorlukColors.lightOutlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(initialCenter: riderPoint, initialZoom: 15),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.choorluk.delicious_stop',
              ),
              MarkerLayer(
                markers: [
                  Marker(
                    point: riderPoint,
                    width: 42,
                    height: 42,
                    child: Container(
                      decoration: BoxDecoration(
                        color: ChoorlukColors.brandCrimson,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2.5),
                      ),
                      child: const Icon(
                        Icons.location_on,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          Positioned(
            left: 10,
            bottom: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: ChoorlukColors.lightSurfaceContainerLowest,
                borderRadius: ChoorlukRadius.badgeBorderRadius,
                border: Border.all(color: ChoorlukColors.lightOutlineVariant),
              ),
              child: Text(
                'Map preview',
                style: ChoorlukTypography.labelSm(
                  color: ChoorlukColors.brandEspresso,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChoorlukOrderStepper extends StatelessWidget {
  final List<({String title, String subtitle, String? timeText})> steps;
  final int currentStepIndex;
  final bool isOrderFinished;

  const _ChoorlukOrderStepper({
    required this.steps,
    required this.currentStepIndex,
    this.isOrderFinished = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(steps.length, (index) {
        final step = steps[index];
        final bool isCompleted = index < currentStepIndex ||
            (isOrderFinished && index == currentStepIndex);
        final bool isActive = !isCompleted && index == currentStepIndex;
        final bool isReached = isCompleted || isActive;
        final bool isLast = index == steps.length - 1;
        final bool lineIsCompleted = index < currentStepIndex;

        final Color titleColor = isReached
            ? ChoorlukColors.brandEspresso
            : (index == currentStepIndex + 1
            ? ChoorlukColors.brandEspresso.withValues(alpha: 0.72)
            : ChoorlukColors.brandEspresso.withValues(alpha: 0.35));

        final Color subtitleColor = isReached
            ? ChoorlukColors.lightOnSurfaceVariant
            : (index == currentStepIndex + 1
            ? ChoorlukColors.lightOnSurfaceVariant.withValues(alpha: 0.72)
            : ChoorlukColors.lightOnSurfaceVariant.withValues(alpha: 0.35));

        return IntrinsicHeight(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color:
              isActive ? ChoorlukColors.brandAlabaster : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isActive
                    ? ChoorlukColors.lightOutlineVariant
                    : Colors.transparent,
                width: 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 28,
                  child: Column(
                    children: [
                      const SizedBox(height: 6),
                      _StepNode(isCompleted: isCompleted, isActive: isActive),
                      if (!isLast) ...[
                        const SizedBox(height: 2),
                        Expanded(
                          child: Container(
                            width: lineIsCompleted ? 2.5 : 1.8,
                            margin: const EdgeInsets.only(bottom: 2),
                            decoration: BoxDecoration(
                              color: lineIsCompleted
                                  ? ChoorlukColors.brandCrimson
                                  : ChoorlukColors.lightOutlineVariant,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(top: 6, bottom: isLast ? 6 : 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                step.title,
                                style: ChoorlukTypography.titleMd(
                                  color: titleColor,
                                ).copyWith(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                  height: 1.15,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                step.subtitle,
                                style: ChoorlukTypography.bodySm(
                                  color: subtitleColor,
                                ).copyWith(fontSize: 12, height: 1.2),
                              ),
                            ],
                          ),
                        ),
                        if (isReached && step.timeText != null) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: isActive
                                  ? const Color(0xFFFDF1F2)
                                  : ChoorlukColors.lightSurfaceContainerLow,
                              borderRadius: ChoorlukRadius.pillBorderRadius,
                              border: Border.all(
                                color: isActive
                                    ? ChoorlukColors.brandCrimson
                                    .withValues(alpha: 0.28)
                                    : Colors.transparent,
                              ),
                            ),
                            child: Text(
                              step.timeText!,
                              style: ChoorlukTypography.labelSm(
                                color: isActive
                                    ? ChoorlukColors.brandCrimson
                                    : ChoorlukColors.lightOnSurfaceVariant,
                              ).copyWith(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }
}

class _StepNode extends StatelessWidget {
  final bool isCompleted;
  final bool isActive;

  const _StepNode({required this.isCompleted, required this.isActive});

  @override
  Widget build(BuildContext context) {
    if (isCompleted) {
      return Container(
        width: 22,
        height: 22,
        decoration: const BoxDecoration(
          color: ChoorlukColors.brandCrimson,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: const SizedBox(
          width: 7,
          height: 7,
          child: DecoratedBox(
            decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle),
          ),
        ),
      );
    }

    if (isActive) {
      return Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(
            color: ChoorlukColors.brandCrimson.withValues(alpha: 0.28),
            width: 3,
          ),
        ),
        alignment: Alignment.center,
        child: const SizedBox(
          width: 7,
          height: 7,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: ChoorlukColors.brandCrimson,
              shape: BoxShape.circle,
            ),
          ),
        ),
      );
    }

    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(
          color: ChoorlukColors.lightOutlineVariant,
          width: 1.5,
        ),
      ),
      alignment: Alignment.center,
      child: SizedBox(
        width: 6,
        height: 6,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: ChoorlukColors.lightOutlineVariant.withValues(alpha: 0.85),
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}
