import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:delicious_stop/services/local_orders_storage.dart';
import 'package:delicious_stop/services/order_api_service.dart';
import 'package:delicious_stop/features/main_navigation_screen.dart';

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
  static const Color bgCream = Color(0xFFFAF8F5);
  static const Color darkCharcoal = Color(0xFF1C1815);
  static const Color primaryRed = Color(0xFFD81330);
  static const Color nextStepBorder = Color(0xFF9CA3AF);
  static const Color inactiveTrack = Color(0xFFD1D5DB);
  static const Duration _pollInterval = Duration(seconds: 10);

  final TextEditingController _trackIdController = TextEditingController();
  final TextEditingController _trackTokenController = TextEditingController();

  String _activeOrderId = '';
  String _activeTrackingToken = '';
  bool _showTokenField = false;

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
      backgroundColor: bgCream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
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
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '$riderName • Live Location',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: darkCharcoal,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: darkCharcoal),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
            const SizedBox(height: 8),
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
                  foregroundColor: darkCharcoal,
                  side: BorderSide(color: Colors.grey.shade300),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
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
                label: const Text(
                  'Open in Google Maps',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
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
        (key: 'placed', title: 'Order received'),
        (key: 'accepted', title: 'Accepted by kitchen'),
        (key: 'preparing', title: 'Preparing your food'),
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
    required bool isUpcomingNext,
  }) {
    if (isCompleted) {
      return Container(
        width: 28,
        height: 28,
        decoration: const BoxDecoration(
          color: primaryRed,
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.check, color: Colors.white, size: 15),
      );
    }

    if (isCurrent) {
      return Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: primaryRed, width: 2.5),
        ),
        child: Center(
          child: Container(
            width: 10,
            height: 10,
            decoration: const BoxDecoration(
              color: primaryRed,
              shape: BoxShape.circle,
            ),
          ),
        ),
      );
    }

    if (isUpcomingNext) {
      return Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: nextStepBorder, width: 2),
        ),
        child: Center(
          child: Container(
            width: 10,
            height: 10,
            decoration: const BoxDecoration(
              color: inactiveTrack,
              shape: BoxShape.circle,
            ),
          ),
        ),
      );
    }

    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: inactiveTrack, width: 2),
      ),
    );
  }

  Future<void> _openReviewDialog() async {
    int overallRating = 5;
    int foodRating = 5;
    final commentController = TextEditingController();

    final submitted = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Rate your order'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Overall experience'),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: List.generate(5, (i) {
                      final star = i + 1;
                      return IconButton(
                        icon: Icon(
                          star <= overallRating ? Icons.star : Icons.star_border,
                          color: Colors.amber,
                        ),
                        onPressed: () =>
                            setDialogState(() => overallRating = star),
                      );
                    }),
                  ),
                ),
                const SizedBox(height: 8),
                const Text('Food quality'),
                Row(
                  children: List.generate(5, (i) {
                    final star = i + 1;
                    return IconButton(
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 34,
                        minHeight: 34,
                      ),
                      icon: Icon(
                        star <= foodRating ? Icons.star : Icons.star_border,
                        color: Colors.amber,
                        size: 24,
                      ),
                      onPressed: () => setDialogState(() => foodRating = star),
                    );
                  }),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: commentController,
                  maxLines: 2,
                  maxLength: 1000,
                  decoration: const InputDecoration(
                    hintText: 'Write a quick comment (optional)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: primaryRed),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Submit', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );

    if (submitted == true && mounted) {
      try {
        await OrderApiService.submitOrderReview(
          code: _activeOrderId,
          trackingToken: _activeTrackingToken,
          rating: overallRating,
          foodRating: foodRating,
          comment: commentController.text,
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Thanks for your review!')),
        );
        _fetchStatus();
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: primaryRed,
            content: Text(e.toString().replaceFirst('Exception: ', '')),
          ),
        );
      }
    }
    commentController.dispose();
  }

  String _formatPrice(int price) {
    return price.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (Match m) => '${m[1]},',
    );
  }

  Widget _buildBillRow({required String label, required String value}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
            color: Colors.grey.shade600,
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: darkCharcoal,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = _tracking?.status ?? 'placed';
    final statusLabel = _tracking?.statusLabel ?? 'Sent to restaurant';
    final isTerminated = status == 'cancelled' || status == 'rejected';
    final activeStep = _currentStepIndex(status);
    final currency =
    (_tracking?.currency.isNotEmpty ?? false) ? _tracking!.currency : 'PKR';
    final total = _tracking?.total ?? widget.totalAmount;
    final subtotal = _tracking?.subtotal ?? 0;
    final deliveryFee = _tracking?.deliveryFee ?? 0;
    final extraCharges = _tracking != null
        ? (total - subtotal - deliveryFee).clamp(0, 1 << 30)
        : 0;
    final hasRiderCoords =
        _tracking?.riderLat != null && _tracking?.riderLng != null;

    return Scaffold(
      backgroundColor: bgCream,
      body: SafeArea(
        child: RefreshIndicator(
          color: primaryRed,
          onRefresh: _fetchStatus,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  GestureDetector(
                    onTap: () {
                      if (Navigator.canPop(context)) {
                        Navigator.pop(context);
                      } else {
                        Navigator.pushReplacement(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const MainNavigationScreen(),
                          ),
                        );
                      }
                    },
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.arrow_back_ios_new,
                        size: 16,
                        color: darkCharcoal,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _activeOrderId.isNotEmpty
                              ? 'Order $_activeOrderId'
                              : 'Order Tracking',
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                            color: darkCharcoal,
                          ),
                        ),
                        Text(
                          _effectiveOrderType,
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Track an order by ID',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: darkCharcoal,
                          ),
                        ),
                        GestureDetector(
                          onTap: () =>
                              setState(() => _showTokenField = !_showTokenField),
                          child: Text(
                            _showTokenField ? 'Hide token' : 'Add token',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: primaryRed,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _trackIdController,
                            onSubmitted: (_) => _trackByManualId(),
                            decoration: InputDecoration(
                              isDense: true,
                              hintText: 'Paste tracking ID (e.g. CH-ZRS3WU)',
                              filled: true,
                              fillColor: bgCream,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 11,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide:
                                BorderSide(color: Colors.grey.shade300),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide:
                                BorderSide(color: Colors.grey.shade300),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          height: 40,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: primaryRed,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: _trackByManualId,
                            child: const Text(
                              'Track',
                              style: TextStyle(fontWeight: FontWeight.bold),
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
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: 'Tracking token (optional if saved locally)',
                          filled: true,
                          fillColor: bgCream,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: Colors.grey.shade300),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: Colors.grey.shade300),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: isTerminated ? primaryRed : darkCharcoal,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _activeOrderId.isEmpty
                          ? 'No active order yet'
                          : statusLabel,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    if (_tracking?.cancelReason != null &&
                        _tracking!.cancelReason!.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        _tracking!.cancelReason!,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (_isLoading)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(
                    child: CircularProgressIndicator(color: primaryRed),
                  ),
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: primaryRed, fontSize: 13),
                  ),
                ),
              if (!isTerminated && _activeOrderId.isNotEmpty) ...[
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: List.generate(_steps.length, (i) {
                      final isLast = i == _steps.length - 1;
                      final isOrderFinished = status == 'completed';
                      final isCompleted =
                          i < activeStep || (isOrderFinished && i == activeStep);
                      final isCurrent = !isCompleted && i == activeStep;
                      final isUpcomingNext =
                          !isCompleted && !isCurrent && i == activeStep + 1;
                      return IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(
                              width: 28,
                              child: Column(
                                children: [
                                  _buildStepperNode(
                                    isCompleted: isCompleted,
                                    isCurrent: isCurrent,
                                    isUpcomingNext: isUpcomingNext,
                                  ),
                                  if (!isLast)
                                    Expanded(
                                      child: Container(
                                        width: 2,
                                        color: isCompleted
                                            ? primaryRed
                                            : inactiveTrack,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Padding(
                                padding: EdgeInsets.only(
                                  top: 3,
                                  bottom: isLast ? 0 : 18,
                                ),
                                child: Text(
                                  _steps[i].title,
                                  style: TextStyle(
                                    fontWeight: (isCompleted || isCurrent)
                                        ? FontWeight.bold
                                        : FontWeight.w500,
                                    color: (isCompleted || isCurrent)
                                        ? darkCharcoal
                                        : Colors.grey.shade600,
                                  ),
                                ),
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
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      const CircleAvatar(
                        backgroundColor: bgCream,
                        child: Icon(Icons.delivery_dining, color: primaryRed),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _tracking!.riderName!,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                            if (_tracking!.riderPhone != null)
                              Text(
                                _tracking!.riderPhone!,
                                style: TextStyle(color: Colors.grey.shade600),
                              ),
                          ],
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              color: hasRiderCoords
                                  ? primaryRed.withValues(alpha: 0.1)
                                  : Colors.grey.shade100,
                              shape: BoxShape.circle,
                            ),
                            child: IconButton(
                              tooltip: 'View rider map',
                              icon: Icon(
                                Icons.location_on,
                                color: hasRiderCoords
                                    ? primaryRed
                                    : Colors.grey.shade400,
                              ),
                              onPressed: _openRiderLocationSheet,
                            ),
                          ),
                          if (_tracking!.riderPhone != null) ...[
                            const SizedBox(width: 8),
                            Container(
                              decoration: BoxDecoration(
                                color: primaryRed.withValues(alpha: 0.1),
                                shape: BoxShape.circle,
                              ),
                              child: IconButton(
                                tooltip: 'Call rider',
                                icon: const Icon(Icons.call, color: primaryRed),
                                onPressed: () =>
                                    _callPhone(_tracking!.riderPhone!),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ],
              if (_isDelivery &&
                  status == 'out_for_delivery' &&
                  hasRiderCoords) ...[
                const SizedBox(height: 14),
                RiderLiveMapCard(
                  riderLat: _tracking!.riderLat!,
                  riderLng: _tracking!.riderLng!,
                  riderName: _tracking!.riderName ?? 'Rider',
                ),
              ],
              if (_tracking?.restaurantName != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _tracking!.restaurantName!,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                            if (_tracking!.restaurantPhone != null)
                              Text(
                                _tracking!.restaurantPhone!,
                                style: TextStyle(color: Colors.grey.shade600),
                              ),
                          ],
                        ),
                      ),
                      if (_tracking!.restaurantPhone != null)
                        IconButton(
                          icon: const Icon(Icons.call, color: darkCharcoal),
                          onPressed: () =>
                              _callPhone(_tracking!.restaurantPhone!),
                        ),
                    ],
                  ),
                ),
              ],
              if (_tracking?.canReview == true) ...[
                const SizedBox(height: 16),
                SizedBox(
                  height: 48,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryRed,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: _openReviewDialog,
                    icon: const Icon(Icons.star_outline),
                    label: const Text(
                      'Rate your order',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
              if (_activeOrderId.isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Order summary',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (_tracking != null && _tracking!.items.isNotEmpty)
                        ..._tracking!.items.map(
                              (item) => Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text('${item.qty}x ${item.name}'),
                                ),
                                Text(
                                  '$currency ${_formatPrice(item.lineTotal)}',
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (_tracking != null) ...[
                        const Divider(height: 20),
                        _buildBillRow(
                          label: 'Subtotal',
                          value: '$currency ${_formatPrice(subtotal)}',
                        ),
                        if (deliveryFee > 0) ...[
                          const SizedBox(height: 6),
                          _buildBillRow(
                            label: 'Delivery fee',
                            value: '$currency ${_formatPrice(deliveryFee)}',
                          ),
                        ],
                        if (extraCharges > 0) ...[
                          const SizedBox(height: 6),
                          _buildBillRow(
                            label: 'Tax & charges',
                            value: '$currency ${_formatPrice(extraCharges)}',
                          ),
                        ],
                      ],
                      const Divider(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Total (Cash)',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 16,
                            ),
                          ),
                          Text(
                            '$currency ${_formatPrice(total)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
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
      height: 210,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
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
                    width: 48,
                    height: 48,
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFFD81330),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 3),
                        boxShadow: const [
                          BoxShadow(
                            color: Colors.black26,
                            blurRadius: 8,
                            offset: Offset(0, 3),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.delivery_dining,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          Positioned(
            top: 10,
            left: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFF1C1815).withValues(alpha: 0.88),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.circle,
                    size: 8,
                    color: Color(0xFF4ADE80),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${widget.riderName} • Live',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}