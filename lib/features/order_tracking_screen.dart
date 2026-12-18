  import 'dart:async';
  import 'dart:convert';
  import 'package:delicious_stop/features/main_navigation_screen.dart';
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

    final TextEditingController _trackIdController = TextEditingController();
    final TextEditingController _trackTokenController = TextEditingController();

    String _activeOrderId = '';
    String _activeTrackingToken = '';
    bool _showManualTracker = false;
    bool _showTokenField = false;
    bool _showReceiptExpanded = false;
    bool _reviewSubmitted = false;

    Timer? _pollTimer;
    OrderTrackingResponse? _tracking;
    bool _isLoading = true;
    bool _isFetching = false;
    String? _error;

    bool get _hasCredentials =>
        _activeOrderId.isNotEmpty && _activeTrackingToken.isNotEmpty;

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

    List<({String key, String title})> get _steps {
      if (_isDelivery) {
        return const [
          (key: 'placed', title: 'Sent to restaurant'),
          (key: 'accepted', title: 'Order accepted'),
          (key: 'preparing', title: 'Being prepared'),
          (key: 'ready', title: 'Ready'),
          (key: 'out_for_delivery', title: 'On the way'),
          (key: 'completed', title: 'Delivered'),
        ];
      }
      return [
        const (key: 'placed', title: 'Sent to restaurant'),
        const (key: 'accepted', title: 'Order accepted'),
        const (key: 'preparing', title: 'Being prepared'),
        const (key: 'ready', title: 'Ready'),
        (
        key: 'completed',
        title: _isDineIn ? 'Served' : 'Picked up',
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

    Widget _buildStepperNode({
      required bool isCompleted,
      required bool isCurrent,
      required bool isDeliveryStep,
    }) {
      if (isCompleted) {
        return Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: ChoorlukColors.success, width: 1.5),
            color: ChoorlukColors.lightSurfaceContainerLowest,
          ),
          child: const Icon(
            Icons.check,
            color: ChoorlukColors.success,
            size: 14,
          ),
        );
      }

      if (isCurrent) {
        return Container(
          width: 26,
          height: 26,
          decoration: const BoxDecoration(
            color: ChoorlukColors.brandCrimson,
            shape: BoxShape.circle,
          ),
          child: Icon(
            isDeliveryStep ? Icons.local_shipping_outlined : Icons.schedule,
            color: ChoorlukColors.lightSurfaceContainerLowest,
            size: 13,
          ),
        );
      }

      return Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          color: ChoorlukColors.lightSurfaceContainerLowest,
          shape: BoxShape.circle,
          border: Border.all(
            color: ChoorlukColors.lightOutlineVariant,
            width: 1.5,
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
      final restaurantSlug = (_tracking?.restaurantSlug ??
          MenuApiService.activeRestaurantSlug)
          .trim();
      final restaurantTitle = (_tracking?.restaurantName ??
          (MenuApiService.activeRestaurantName.trim().isNotEmpty
              ? MenuApiService.activeRestaurantName.trim()
              : 'Restaurant'))
          .trim();
      final modeUpper = _isDelivery ? 'DELIVERY' : 'PICKUP';


      if (status == 'completed' &&
          !_reviewSubmitted &&
          _activeTrackingToken.isNotEmpty) {
        return RateOrderScreen(
          orderCode: _activeOrderId,
          trackingToken: _activeTrackingToken,
          restaurantName: restaurantTitle,
          onSubmitted: () {
            setState(() {
              _reviewSubmitted = true;
            });
          },
          onSkip: () {
            setState(() {
              _reviewSubmitted = true;
            });
          },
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
                                      color:
                                      ChoorlukColors.lightOnSurfaceVariant,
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
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: ChoorlukColors.lightSurfaceContainerLowest,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: ChoorlukColors.lightOutlineVariant,
                            ),
                          ),
                          child: Column(
                            children: List.generate(_steps.length, (i) {
                              final isOrderFinished = status == 'completed';
                              final isCompleted = i < activeStep ||
                                  (isOrderFinished && i == activeStep);
                              final isCurrent = !isCompleted && i == activeStep;
                              final isDeliveryStep =
                                  _steps[i].key == 'out_for_delivery';

                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 7),
                                child: Row(
                                  children: [
                                    _buildStepperNode(
                                      isCompleted: isCompleted,
                                      isCurrent: isCurrent,
                                      isDeliveryStep: isDeliveryStep,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        _steps[i].title,
                                        style: ChoorlukTypography.bodyMd(
                                          color: isCurrent
                                              ? ChoorlukColors.brandCrimson
                                              : ChoorlukColors.brandEspresso,
                                        ).copyWith(
                                          fontWeight: isCurrent
                                              ? FontWeight.w800
                                              : FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    if (isCurrent)
                                      Text(
                                        'Current step',
                                        style: ChoorlukTypography.labelMd(
                                          color: ChoorlukColors.brandCrimson,
                                        ),
                                      ),
                                  ],
                                ),
                              );
                            }),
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
                                  if (_tracking!.riderPhone != null)
                                    OutlinedButton.icon(
                                      onPressed: () =>
                                          _callPhone(_tracking!.riderPhone!),
                                      icon: const Icon(
                                        Icons.phone_outlined,
                                        size: 15,
                                      ),
                                      label: const Text('Call'),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor:
                                        ChoorlukColors.brandEspresso,
                                        side: const BorderSide(
                                          color:
                                          ChoorlukColors.lightOutlineVariant,
                                        ),
                                        shape: const StadiumBorder(),
                                      ),
                                    ),
                                  const SizedBox(width: 6),
                                  TextButton.icon(
                                    onPressed: _openRiderLocationSheet,
                                    icon: const Icon(
                                      Icons.location_on_outlined,
                                      size: 15,
                                    ),
                                    label: const Text('Live map'),
                                    style: TextButton.styleFrom(
                                      backgroundColor: softRoseBg,
                                      foregroundColor: ChoorlukColors.brandCrimson,
                                      shape: const StadiumBorder(),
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
                                      backgroundColor: ChoorlukColors.brandCrimson,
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
                                      color:
                                      ChoorlukColors.lightOnSurfaceVariant,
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
                                        color:
                                        ChoorlukColors.lightOutlineVariant,
                                      ),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius:
                                      ChoorlukRadius.inputBorderRadius,
                                      borderSide: const BorderSide(
                                        color:
                                        ChoorlukColors.lightOutlineVariant,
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
                                      color:
                                      ChoorlukColors.lightOnSurfaceVariant,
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
                              Text(
                                'Receipt',
                                style: ChoorlukTypography.titleMd(
                                  color: ChoorlukColors.brandEspresso,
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
                                        color: ChoorlukColors
                                            .lightOnSurfaceVariant,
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
                                              color:
                                              ChoorlukColors.brandEspresso,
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
                                      label: 'Tax & charges',
                                      value: ChoorlukTheme.formatPrice(
                                        extraCharges,
                                      ),
                                    ),
                                  ],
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
              if (_activeOrderId.isNotEmpty)
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                  color: ChoorlukColors.brandAlabaster,
                  child: SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: ChoorlukColors.brandCrimson,
                        foregroundColor: ChoorlukColors.lightOnPrimary,
                        elevation: 0,
                        shape: const StadiumBorder(),
                      ),
                      onPressed: () => setState(
                            () => _showReceiptExpanded = !_showReceiptExpanded,
                      ),
                      icon: const Icon(Icons.receipt_long_outlined, size: 18),
                      label: Text(
                        _showReceiptExpanded ? 'Hide receipt' : 'View receipt',
                        style: ChoorlukTypography.labelLg(
                          color: ChoorlukColors.lightOnPrimary,
                        ),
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
              .where((e) => e is Map)
              .map((e) => RestaurantReviewEntry.fromApiJson(
            Map<String, dynamic>.from(e as Map),
          ))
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
                                    borderRadius:
                                    ChoorlukRadius.pillBorderRadius,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.star_rounded,
                                        size: 14,
                                        color:
                                        ChoorlukColors.brandCrimson,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        '$_totalReviews reviews',
                                        style: ChoorlukTypography.labelMd(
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
                                        style: ChoorlukTypography.monoMd(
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
                                          alignment: Alignment.centerLeft,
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
                                        style: ChoorlukTypography.monoMd(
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
                                color:
                                ChoorlukColors.lightOutlineVariant,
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
                                          style:
                                          ChoorlukTypography.titleMd(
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
                                          style:
                                          ChoorlukTypography.labelSm(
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
              options: MapOptions(
                initialCenter: riderPoint,
                initialZoom: 15,
              ),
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