import 'dart:async';
import 'dart:convert';

import 'package:delicious_stop/features/main_navigation_screen.dart';
import 'package:delicious_stop/services/local_orders_storage.dart';
import 'package:delicious_stop/services/order_api_service.dart';
import 'package:delicious_stop/theme/choorluk_theme.dart';
import 'package:delicious_stop/config/api_config.dart';
import 'package:flutter/material.dart';

import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:url_launcher/url_launcher.dart';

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

// Short references are local lookups. Only the original private credential
// is sent to the Hub, even for a restaurant inside a combined checkout.
Future<PrivateOrderId> _resolveTrackingInput(
    HubOrderTracker hub,
    String code,
    String token,
    List<SavedOrder> history,
    Iterable<PrivateOrderId> liveIds,
    ) async {
  final c = code.trim();
  final t = token.trim();
  final input = t.isEmpty ? c : t;
  if ((c.isEmpty || t.isEmpty) && PrivateOrderId.isCode(input)) {
    final key = input.toUpperCase();
    for (final id in liveIds.followedBy(PrivateOrderId.saved(history))) {
      if (id.code == key) return id;
    }
    // A legacy opaque token can itself look like a short order code.
    for (final id in PrivateOrderId.saved(history)) {
      if (id.token == input) return id;
    }
    throw const HubOrderError(
      'Code not saved on this phone. Check the code or paste the private ID '
          'from Order details & activity on the original phone.',
    );
  }
  return hub.resolve(code: c, token: t, saved: history);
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
  final VoidCallback? onEditOrder;

  /// Optional caller-owned client for testing or app-wide networking.
  final http.Client? trackingClient;

  const OrderTrackingScreen({
    super.key,
    this.orderId = '',
    this.trackingToken = '',
    this.orderType = '',
    this.customerName = '',
    this.customerPhone = '',
    this.deliveryAddress = '',
    this.itemCount = 0,
    this.totalAmount = 0,
    this.specialInstructions = '',
    this.onEditOrder,
    this.trackingClient,
  });

  @override
  State<OrderTrackingScreen> createState() => _OrderTrackingScreenState();
}

class _OrderTrackingScreenState extends State<OrderTrackingScreen>
    with WidgetsBindingObserver {
  late http.Client _client;
  late HubOrderTracker _hub;
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _live = ValueNotifier<TrackedBill?>(null);
  final _activeList = ValueNotifier<List<TrackedBill>>([]);
  final _active = <String, TrackedBill>{};
  final _prompted = <String>{};
  final _rated = <String>{};
  Timer? _timer;
  String? _partCode, _error, _refreshError;
  bool _foreground = true,
      _visible = true,
      _scanning = false,
      _busy = false,
      _modal = false;
  int _version = 0;
  int _removalVersion = 0;
  bool _managing = false;
  PrivateOrderId? _retryId;
  TrackedBill? get _current => _live.value;
  bool get _running => mounted && _foreground && (_visible || _modal);
  bool _valid(int version) => mounted && version == _version;

  @override
  void initState() {
    super.initState();
    _client = widget.trackingClient ?? http.Client();
    _hub = HubOrderTracker(_client);
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.of(context);
    if (_visible != visible) {
      _visible = visible;
      _visibilityChanged();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _visibilityChanged();
  }

  void _visibilityChanged() {
    _timer?.cancel();
    if (_running) {
      _timer = Timer(const Duration(milliseconds: 250), () {
        if (!_running) return;
        _maybeRate();
        _tick();
      });
    }
  }

  @override
  void didUpdateWidget(OrderTrackingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final clientChanged = oldWidget.trackingClient != widget.trackingClient;
    if (clientChanged) {
      if (oldWidget.trackingClient == null) _client.close();
      _client = widget.trackingClient ?? http.Client();
      _hub = HubOrderTracker(_client);
      _active.clear();
      _activeList.value = [];
    }
    if (clientChanged ||
        oldWidget.orderId != widget.orderId ||
        oldWidget.trackingToken != widget.trackingToken) {
      _version++;
      _live.value = null;
      _retryId = null;
      _partCode = null;
      _start();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _input.dispose();
    _scroll.dispose();
    _activeList.dispose();
    _live.dispose();
    if (widget.trackingClient == null) _client.close();
    super.dispose();
  }

  Future<List<SavedOrder>> _saved() async {
    try {
      final orders = await LocalOrdersStorage.getOrders();
      final session = await LocalOrdersStorage.getActiveSessionOrder();
      if (session != null && !orders.any((o) => o.code == session.code))
        orders.insert(0, session);
      return orders;
    } catch (_) {
      return [];
    }
  }

  Future<void> _start() async {
    _busy = true;
    _error = null;
    _refreshError = null;
    final version = ++_version;
    final saved = await _saved();
    if (!_valid(version)) return;
    if (widget.orderId.trim().isNotEmpty ||
        widget.trackingToken.trim().isNotEmpty) {
      await _open(
        code: widget.orderId.split(',').first,
        token: widget.trackingToken,
      );
    } else {
      SavedOrder? session;
      try {
        session = await LocalOrdersStorage.getActiveSessionOrder();
      } catch (_) {}
      if (!_valid(version)) return;
      if (session != null &&
          !session.isFinal &&
          !saved.any((o) => o.code == session!.code && o.isFinal)) {
        await _open(code: session.code, token: session.trackingToken);
      } else {
        setState(() => _busy = false);
      }
    }
    if (!mounted) return;
    await _scan(selectFirst: _current == null && _error == null);
    _schedule();
  }

  Future<void> _remember(TrackedBill value, {required bool insert}) async {
    try {
      await LocalOrdersStorage.recordTracking(
        value.toSavedOrder(),
        allowInsert: insert,
      );
    } catch (_) {
      if (mounted && insert)
        _message('Tracking is open. Could not save it on this device.');
    }
  }

  // Only verified active orders go into the sidebar. A bill owns its parts.
  void _cache(TrackedBill snap) {
    _unavailable.remove(snap.id.code);
    if (snap.isFinal) {
      _active.remove(snap.id.code);
    } else {
      _active[snap.id.code] = snap;
    }
    _activeList.value = _entries;
  }

  List<TrackedBill> get _entries {
    final children = {
      for (final parent in _active.values.where((o) => o.id.isBill))
        for (final part in parent.parts) part.id.code,
    };
    return _active.values.where((e) => !children.contains(e.id.code)).toList();
  }

  void _display(TrackedBill snap, {String? code}) {
    if (!mounted) return;
    setState(() {
      _cache(snap);
      _partCode = snap.select(code).id.code;
      _live.value = snap;
      _refreshError = null;
    });
    _maybeRate();
  }

  Future<void> _open({
    String code = '',
    String token = '',
    String? part,
  }) async {
    final version = ++_version;
    PrivateOrderId? requested;
    _retryId = null;
    _timer?.cancel();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final history = await _saved();
      if (!_valid(version)) return;
      final current = _current;
      final id = await _resolveTrackingInput(_hub, code, token, history, [
        for (final bill in [
          if (current != null) current,
          ..._active.values,
        ]) ...[bill.id, for (final part in bill.parts) part.id],
      ]);
      if (!_valid(version)) return;
      requested = id;
      final snap = await _hub.fetch(id);
      if (!_valid(version)) return;
      _input.clear();
      _display(snap, code: part);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_valid(version) && _scroll.hasClients) _scroll.jumpTo(0);
      });
      await _remember(snap, insert: true);
    } on HubOrderError catch (e) {
      if (_valid(version))
        setState(() {
          _error = e.message;
          if (_current == null && e.retryable) _retryId = requested;
        });
    } finally {
      if (_valid(version)) {
        setState(() => _busy = false);
        _schedule();
        _maybeRate();
      }
    }
  }

  // Avoid repeatedly requesting retired credentials from old histories.
  final _unavailable = <String, String>{};
  Future<void> _scan({bool selectFirst = false}) async {
    if (_scanning || !_running) return;
    final atStart = _removalVersion;
    setState(() => _scanning = true);
    bool incomplete = false;
    try {
      final saved = await _saved();
      if (!_running || atStart != _removalVersion) return;
      final codes = saved
          .where((o) => !o.isFinal)
          .map((o) => o.code.toUpperCase())
          .toSet();
      setState(
            () => _active.removeWhere(
              (key, _) => !codes.contains(key) && key != _current?.id.code,
        ),
      );
      for (final order in saved) {
        if (!_running ||
            atStart != _removalVersion ||
            _hub.retryAfter > Duration.zero) {
          break;
        }
        if (order.isFinal ||
            _unavailable[order.code] == order.trackingToken ||
            order.code == _current?.id.code ||
            order.trackingToken.isEmpty)
          continue;
        final version = _version;
        try {
          final id = PrivateOrderId(order.code, order.trackingToken);
          final snap = await _hub.fetch(id);
          if (!_valid(version) || id.code == _current?.id.code) continue;
          if (selectFirst && !snap.isFinal && !_busy && _current == null) {
            _display(snap);
          } else {
            setState(() => _cache(snap));
          }
          await _remember(snap, insert: false);
        } on HubOrderError catch (e) {
          if (!_valid(version)) continue;
          if (e.notFound) {
            _unavailable[order.code] = order.trackingToken;
            setState(() => _active.remove(order.code));
          }
          if (e.retryable) {
            incomplete = true;
            break;
          }
        }
      }
    } finally {
      _scanning = false;
      if (mounted && atStart != _removalVersion && _running) {
        unawaited(_scan().whenComplete(_schedule));
      }
      if (mounted) _activeList.value = _entries;
      if (mounted)
        setState(
              () => _scanIncomplete = incomplete || _hub.retryAfter > Duration.zero,
        );
    }
  }

  bool _scanIncomplete = false;
  void _schedule() {
    _timer?.cancel();
    if (!_running || _busy || _managing) return;
    final s = _current;
    if ((s == null || s.isFinal) &&
        _active.isEmpty &&
        !_scanIncomplete &&
        _retryId == null)
      return;
    final pending =
        s?.parts.any((p) => p.order.edit?.isPending == true) ?? false;
    final interval = Duration(seconds: pending ? 5 : 12);
    _timer = Timer(
      _hub.retryAfter > interval ? _hub.retryAfter : interval,
      _tick,
    );
  }

  Future<void> _tick({bool manual = false}) async {
    if (!_running || _busy || _managing) return;
    if (manual) _unavailable.clear();
    final retry = _retryId;
    if (retry != null && _current == null) {
      await _open(code: retry.code, token: retry.token);
      return;
    }
    final old = _current;
    if (old != null && (manual || !old.isFinal)) await _reload();
    if (!_running) return;
    if (manual ||
        old == null ||
        old.isFinal ||
        !(old.parts.any((p) => p.order.edit?.isPending == true))) {
      unawaited(
        _scan(selectFirst: _current == null && _error == null)
            .whenComplete(_schedule),
      );
    }
    _schedule();
  }

  Future<TrackedBill?> _reload() async {
    final before = _current;
    if (before == null || !mounted || _busy) return null;
    final version = ++_version;
    _timer?.cancel();
    try {
      final snap = await _hub.fetch(before.id);
      if (!_valid(version)) return null;
      _display(snap, code: _partCode);
      await _remember(snap, insert: false);
      return _valid(version) ? snap : null;
    } on HubOrderError catch (e) {
      if (!_valid(version)) return null;
      setState(() {
        _refreshError = e.message;
        if (e.notFound) {
          _active.remove(before.id.code);
          _activeList.value = _entries;
          _live.value = null;
          _partCode = null;
          _error = e.message;
          _refreshError = null;
        }
      });
      return null;
    } finally {
      if (_valid(version)) _schedule();
    }
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _copy(PrivateOrderId id, {bool privateId = false}) async {
    try {
      await Clipboard.setData(
        ClipboardData(text: privateId ? id.portable : id.code),
      );
      _message(
        privateId
            ? 'Private ID copied. Share only with someone you trust.'
            : 'Code copied. Use it on this phone.',
      );
    } catch (_) {
      _message('Could not copy tracking details.');
    }
  }

  void _submit() {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    if (_input.text.trim().isEmpty) {
      setState(() => _error = 'Enter your CH- order code or CK- bill code.');
      return;
    }
    _open(token: _input.text);
  }

  Future<T?> _panel<T>(Widget content) async {
    if (_modal || !mounted) return null;
    _modal = true;
    FocusScope.of(context).unfocus();
    final theme = _trackingTheme();
    final body = _HubScope(_hub, child: content);
    try {
      if (MediaQuery.sizeOf(context).width >= 600) {
        return await showDialog<T>(
          context: context,
          builder: (ctx) => Dialog(
            backgroundColor: Colors.white,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            child: SizedBox(
              width: 490,
              child: Theme(data: theme, child: body),
            ),
          ),
        );
      }
      return await showModalBottomSheet<T>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (ctx) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          child: Theme(data: theme, child: body),
        ),
      );
    } finally {
      _modal = false;
      if (mounted) _maybeRate();
    }
  }

  void _maybeRate() {
    if (_drawerOpen || !_running || _modal || _busy) return;
    final part = _current?.select(_partCode);
    if (part == null || !_canRate(part) || _prompted.contains(part.id.code))
      return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_drawerOpen ||
          !_running ||
          _modal ||
          _busy ||
          ModalRoute.of(context)?.isCurrent != true)
        return;
      final latest = _current?.select(_partCode);
      if (latest != null &&
          part.id.code == latest.id.code &&
          _canRate(latest) &&
          !_prompted.contains(latest.id.code)) {
        _rate(latest);
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  bool _canRate(TrackedRestaurantOrder p) =>
      p.order.status == 'completed' &&
          p.order.canReview &&
          p.order.review == null &&
          !_rated.contains(p.id.code);
  Future<void> _rate(TrackedRestaurantOrder p) async {
    if (!_canRate(p) || _modal) return;
    _prompted.add(p.id.code);
    final ok = await _panel<bool>(_Rating(part: p, client: _client));
    if (!mounted || ok != true) return;
    setState(() => _rated.add(p.id.code));
    _message('Thanks for your feedback.');
    await _reload();
  }

  Future<void> _edit(TrackedRestaurantOrder part) async {
    if (!_editable(part) || _busy) return;
    if (widget.onEditOrder != null &&
        part.id.code == widget.orderId.trim().toUpperCase() &&
        part.id.token == widget.trackingToken.trim()) {
      final checked = await _reload();
      if (!mounted || checked == null) return;
      final latest = checked.select(part.id.code);
      if (latest.id.code == part.id.code && _editable(latest))
        widget.onEditOrder!();
      return;
    }
    final message = await _panel<String>(
      _Editor(part: part, hub: _hub, live: _live, refresh: _reload),
    );
    if (!mounted || message == null) return;
    _message(message);
    await _reload();
  }

  final _scaffold = GlobalKey<ScaffoldState>();
  bool _drawerOpen = false;

  void _back() {
    final nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
    } else {
      nav.pushReplacement(
        MaterialPageRoute(builder: (_) => const MainNavigationScreen()),
      );
    }
  }

  void _selectBill(TrackedBill bill) {
    _scaffold.currentState?.closeEndDrawer();
    if (_busy) return;
    _open(
      code: bill.id.code,
      token: bill.id.token,
      part: bill.id.code == _current?.id.code ? _partCode : null,
    );
  }

  // This list comes from the phone, including entries the Hub cannot load.
  // Pause polling so an old response cannot put a removed row back on screen.
  Future<void> _manageSavedOrders() async {
    if (_modal || _managing || _busy) return;
    _managing = true;
    _modal = true;
    _timer?.cancel();
    _scaffold.currentState?.closeEndDrawer();
    try {
      final saved = await LocalOrdersStorage.getOrders();
      final session = await LocalOrdersStorage.getActiveSessionOrder();
      if (!mounted) return;
      if (session != null &&
          !saved.any(
                (o) =>
            o.code.toUpperCase() == session.code.toUpperCase() &&
                o.trackingToken == session.trackingToken,
          )) {
        saved.insert(0, session);
      }
      saved.removeWhere((order) => order.isFinal);
      if (saved.isEmpty) {
        _message('No unfinished orders saved on this device.');
        return;
      }
      final selected = <SavedOrder>{};
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => Theme(
          data: _trackingTheme(),
          child: StatefulBuilder(
            builder: (context, update) => AlertDialog(
              title: Text('Manage saved orders', style: _heading(20)),
              scrollable: true,
              content: SizedBox(
                width: 390,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Select the unfinished orders to remove from this phone. '
                          'This does not cancel them. Keep the private tracking IDs '
                          'if you may need them again.',
                      style: _body(14, _muted),
                    ),
                    _h(12),
                    for (final order in saved)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        activeColor: _red,
                        title: Text(order.code, style: _heading(15)),
                        subtitle: Text(
                          order.restaurantName,
                          style: _body(13, _muted),
                        ),
                        value: selected.contains(order),
                        onChanged: (checked) => update(() {
                          if (checked == true) {
                            selected.add(order);
                          } else {
                            selected.remove(order);
                          }
                        }),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: selected.isEmpty
                      ? null
                      : () => Navigator.pop(ctx, true),
                  child: Text('Remove (${selected.length})'),
                ),
              ],
            ),
          ),
        ),
      );
      if (!mounted || confirmed != true || selected.isEmpty) return;
      await LocalOrdersStorage.forgetOrders(selected);
      if (!mounted) return;
      bool removed(PrivateOrderId? id) =>
          id != null &&
              selected.any(
                    (o) =>
                o.code.toUpperCase() == id.code && o.trackingToken == id.token,
              );
      setState(() {
        _removalVersion++;
        _version++;
        _busy = false;
        _active.removeWhere((_, bill) => removed(bill.id));
        for (final order in selected) {
          _unavailable.remove(order.code);
        }
        if (removed(_current?.id)) {
          _live.value = null;
          _partCode = null;
          _refreshError = null;
        }
        if (removed(_retryId)) _retryId = null;
        if (_current == null && _retryId == null) _error = null;
        _activeList.value = _entries;
      });
      _message(
        selected.length == 1
            ? 'Order removed from this device.'
            : '${selected.length} orders removed from this device.',
      );
    } catch (_) {
      _message('Could not update saved orders. Reopen the list and try again.');
    } finally {
      _managing = false;
      _modal = false;
      if (mounted) {
        _schedule();
        _maybeRate();
      }
    }
  }

  Future<void> _trackAnother() async {
    if (_modal || _busy) return;
    _scaffold.currentState?.closeEndDrawer();
    final saved = await _panel<TrackedBill>(
      _FindOrder(
        entries: _activeList,
        onLookup: (text) async {
          await _open(token: text);
          return _error;
        },
      ),
    );
    if (!mounted) return;
    if (saved != null) {
      _selectBill(saved);
    } else if (_current != null && _error != null) {
      setState(() => _error = null);
    }
  }

  Future<void> _showOrder(
      TrackedRestaurantOrder part, {
        bool details = false,
      }) async {
    await _panel<void>(
      ValueListenableBuilder<TrackedBill?>(
        valueListenable: _live,
        builder: (context, bill, _) {
          final latest = bill?.select(part.id.code);
          if (bill == null ||
              latest == null ||
              latest.id.code != part.id.code ||
              latest.id.token != part.id.token) {
            return _Sheet(
              title: details ? 'Order details & activity' : 'Order receipt',
              body: const Text('This order is no longer available.'),
            );
          }
          return _Receipt(
            part: latest,
            bill: bill,
            details: details,
            onCopy: () => _copy(latest.id),
            onPrivateCopy: () => _copy(latest.id, privateId: true),
            onBillCopy: () => _copy(bill.id, privateId: true),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bill = _current;
    final part = bill?.select(_partCode);
    final order = part?.order;
    final editing =
        part != null && !_busy && _refreshError == null && _editable(part);
    final rated =
        part != null &&
            (_rated.contains(part.id.code) || part.order.review != null);
    final entries = _entries;
    final gap = MediaQuery.sizeOf(context).width < 360 ? 12.0 : 16.0;
    final state = part == null
        ? null
        : _busy
        ? 'Updating'
        : _refreshError != null
        ? 'Offline'
        : part.isFinal
        ? null
        : 'Live';
    return _HubScope(
      _hub,
      child: Theme(
        data: _trackingTheme(),
        child: Scaffold(
          key: _scaffold,
          backgroundColor: _paper,
          drawerScrimColor: const Color(0x700e0b09),
          onEndDrawerChanged: (open) {
            _drawerOpen = open;
            if (!open) _maybeRate();
          },
          endDrawer: _TokenDrawer(
            entries: entries,
            selected: bill,
            loading: _scanning && entries.isEmpty,
            incomplete: _scanIncomplete,
            onSelect: _selectBill,
            onClose: () => _scaffold.currentState?.closeEndDrawer(),
            onTrack: _trackAnother,
            onManage: _busy ? null : _manageSavedOrders,
            onRetry: () => _tick(manual: true),
          ),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: gap),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _TrackingHeader(
                        code: part?.id.code,
                        badge: state,
                        onBack: _back,
                        onCopy: part == null ? null : () => _copy(part.id),
                        onTokens: () {
                          FocusScope.of(context).unfocus();
                          _scaffold.currentState?.openEndDrawer();
                        },
                      ),
                      Expanded(
                        child: RefreshIndicator(
                          color: _red,
                          onRefresh: () => _tick(manual: true),
                          child: SingleChildScrollView(
                            controller: _scroll,
                            physics: const AlwaysScrollableScrollPhysics(),
                            keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (bill == null ||
                                    part == null ||
                                    order == null) ...[
                                  _Lookup(
                                    controller: _input,
                                    busy: _busy,
                                    error: _error,
                                    track: _submit,
                                  ),
                                  if (_scanning && entries.isEmpty) ...[
                                    _h(18),
                                    const LinearProgressIndicator(minHeight: 2),
                                  ],
                                  if (entries.isNotEmpty) ...[
                                    _h(18),
                                    Text('Active orders', style: _heading(18)),
                                    _h(10),
                                    for (final item in entries) ...[
                                      _TokenTile(
                                        bill: item,
                                        viewing: false,
                                        onSelect: () => _selectBill(item),
                                      ),
                                      _h(8),
                                    ],
                                  ],
                                  _h(18),
                                ] else ...[
                                  if (bill.id.isBill) ...[
                                    _Parts(
                                      snap: bill,
                                      chosen: part,
                                      onCopy: () => _copy(bill.id),
                                      onSelect: (p) {
                                        setState(() => _partCode = p.id.code);
                                        _maybeRate();
                                      },
                                    ),
                                    _h(11),
                                  ],
                                  _StatusHero(order),
                                  if (_refreshError != null ||
                                      (_error != null && !_modal))
                                    _Warning(_refreshError ?? _error!),
                                  _h(11),
                                  _ProgressCard(
                                    order: order,
                                    onEdit: editing ? () => _edit(part) : null,
                                  ),
                                  if (order.edit?.isPending == true ||
                                      order.edit?.isRejected == true)
                                    _Warning(
                                      _present(order.edit?.message) ??
                                          (order.edit!.isPending
                                              ? 'Sending your change to the restaurant…'
                                              : 'Your changes were not accepted. The original order still stands.'),
                                    ),
                                  if (order.status == 'out_for_delivery' &&
                                      (order.riderName != null ||
                                          order.riderPhone != null ||
                                          order.riderLat != null)) ...[
                                    _h(11),
                                    _Rider(order),
                                  ],
                                  if (_canRate(part) || rated) ...[
                                    _h(11),
                                    _Button(
                                      rated ? 'Rated' : 'Rate order',
                                      _canRate(part) ? () => _rate(part) : null,
                                      icon: 'star',
                                    ),
                                  ],
                                  _h(11),
                                  _OrderLink(
                                    icon: Icons.receipt_long_outlined,
                                    title: 'Order details & activity',
                                    subtitle:
                                    'Items, payment, and status history',
                                    onTap: () =>
                                        _showOrder(part, details: true),
                                  ),
                                  _h(11),
                                  _OrderLink(
                                    icon: Icons.add_rounded,
                                    title: 'Track another order',
                                    subtitle: 'Enter a CH- or CK- code saved on this phone.',
                                    onTap: _trackAnother,
                                  ),
                                  _h(6),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (part != null && order != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 10, bottom: 8),
                          child: _PillAction(
                            label:
                            'View receipt · ${_money(order.total, order.currency)}',
                            icon: Icons.receipt_long_outlined,
                            onTap: () => _showOrder(part),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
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
        '${ApiConfig.baseUrl}/restaurants/$slug/reviews?page=1',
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
        setState(() {
          _averageRating = (summary['rating'] as num?)?.toDouble() ?? 0.0;
          _totalReviews =
              (summary['count'] as num?)?.toInt() ?? dataList.length;
          _starCounts = {
            5: (starsJson['5'] as num?)?.toInt() ?? 0,
            4: (starsJson['4'] as num?)?.toInt() ?? 0,
            3: (starsJson['3'] as num?)?.toInt() ?? 0,
            2: (starsJson['2'] as num?)?.toInt() ?? 0,
            1: (starsJson['1'] as num?)?.toInt() ?? 0,
          };
          _reviews = dataList
              .whereType<Map<String, dynamic>>()
              .map(
                (e) => RestaurantReviewEntry.fromApiJson(
              Map<String, dynamic>.from(e),
            ),
          )
              .toList(growable: false);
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
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: widget.onBack ?? () => Navigator.pop(context),
                  icon: const Icon(Icons.arrow_back),
                ),
                Text(
                  'Reviews · ${widget.restaurantName}',
                  style: ChoorlukTypography.titleMd(
                    color: ChoorlukColors.brandEspresso,
                  ),
                ),
              ],
            ),
            if (_isLoading)
              const Center(child: CircularProgressIndicator())
            else if (_error != null)
              Text(_error!)
            else ...[
                Text(
                  '${_averageRating.toStringAsFixed(1)} ($_totalReviews reviews)',
                  style: ChoorlukTypography.headlineSm(
                    color: ChoorlukColors.brandEspresso,
                  ),
                ),
                ...List.generate(5, (i) {
                  final star = 5 - i;
                  final count = _starCounts[star] ?? 0;
                  return LinearProgressIndicator(
                    value: (count / maxCount).clamp(0.0, 1.0),
                  );
                }),
                ..._reviews.map(
                      (r) => ListTile(
                    title: Text(r.reviewerName),
                    subtitle: Text(r.comment),
                    trailing: Text('${r.rating}★'),
                  ),
                ),
              ],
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
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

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
      height: 185,
      decoration: BoxDecoration(
        color: ChoorlukColors.lightSurfaceContainerLowest,
        borderRadius: BorderRadius.circular(18),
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
                    width: 44,
                    height: 44,
                    child: Container(
                      decoration: BoxDecoration(
                        color: ChoorlukColors.brandCrimson,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2.5),
                      ),
                      child: const Icon(
                        Icons.local_shipping_outlined,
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
            top: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: ChoorlukColors.lightSurfaceContainerLowest,
                borderRadius: ChoorlukRadius.pillBorderRadius,
                border: Border.all(color: ChoorlukColors.lightOutlineVariant),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.location_on_outlined,
                    size: 14,
                    color: ChoorlukColors.brandCrimson,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Delivery route',
                    style: ChoorlukTypography.labelSm(
                      color: ChoorlukColors.brandEspresso,
                    ),
                  ),
                ],
              ),
            ),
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

const _red = ChoorlukColors.lightPrimary,
    _ink = ChoorlukColors.brandEspresso,
    _muted = Color(0xff645b56),
    _line = Color(0xffe4ded9),
    _paper = ChoorlukColors.brandAlabaster,
    _blush = Color(0xfffff1f2),
    _green = ChoorlukColors.success,
    _gold = Color(0xfff3c470),
    _white = Colors.white;

ThemeData _trackingTheme() => ThemeData(
  useMaterial3: true,
  brightness: Brightness.light,
  colorScheme: ColorScheme.fromSeed(
    seedColor: _red,
    primary: _red,
    onPrimary: _white,
    surface: _white,
    onSurface: _ink,
  ),
  dividerColor: _line,
  dividerTheme: const DividerThemeData(color: _line),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: _white,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(vertical: 13, horizontal: 12),
    hintStyle: _body(14, _muted),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Color(0xffdacfd0)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _red, width: 1.5),
    ),
  ),
);

TextStyle _body(
    double size, [
      Color color = _ink,
      FontWeight weight = FontWeight.w500,
    ]) {
  final base = weight.value >= 700
      ? ChoorlukTypography.labelMd(color: color)
      : weight.value >= 600
      ? ChoorlukTypography.labelLg(color: color)
      : ChoorlukTypography.bodyMd(color: color);
  return base.copyWith(
    fontWeight: weight,
    fontSize: size,
    height: 1.32,
    letterSpacing: 0,
    fontVariations: [FontVariation('wght', weight.value.toDouble())],
  );
}

TextStyle _heading(double size, [Color color = _ink]) =>
    ChoorlukTypography.headlineSm(color: color).copyWith(
      fontSize: size,
      letterSpacing: -.15,
      height: 1.26,
      fontVariations: const [FontVariation('wght', 700)],
    );
TextStyle _codeStyle() =>
    ChoorlukTypography.monoMd(color: _muted)
        .copyWith(fontSize: 12.6, height: 1.3, letterSpacing: .15);

Widget _h(double v) => SizedBox(height: v);
Widget _w(double v) => SizedBox(width: v);
String _money(int n, String currency) {
  final prefix = currency.trim();
  if (prefix.toUpperCase() == 'PKR') return ChoorlukTheme.formatPrice(n);
  return '$prefix ${n.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (m) => '${m[1]},')}'
      .trim();
}

String _count(int n) => '$n ${n == 1 ? 'item' : 'items'}';
String _name(OrderTrackingResponse o) =>
    _present(o.restaurantName) ?? _present(o.restaurantSlug) ?? o.code;
String? _present(String? s) => s == null || s.trim().isEmpty ? null : s.trim();
String? _time(BuildContext c, String? iso) {
  final dt = DateTime.tryParse(iso ?? '')?.toLocal();
  return dt == null ? null : TimeOfDay.fromDateTime(dt).format(c);
}

bool _pickup(OrderTrackingResponse o) => o.type == 'pickup';
String? _payment(OrderTrackingResponse o) {
  final method = _present(o.paymentMethod);
  if (method == null) return null;
  return switch (method.toLowerCase()) {
    'cod' || 'cash' => _pickup(o) ? 'Cash on pickup' : 'Cash on delivery',
    _ => method.replaceAll('_', ' '),
  };
}

bool _editable(TrackedRestaurantOrder p) =>
    !p.isFinal &&
        p.order.canEdit &&
        p.order.edit?.isPending != true &&
        const {'placed', 'received'}.contains(p.order.status) &&
        _present(p.order.restaurantSlug) != null;
String _status(OrderTrackingResponse o) =>
    _present(o.statusLabel) ?? o.status.replaceAll('_', ' ');

class _Surface extends StatelessWidget {
  final Widget child;
  final double inset;
  const _Surface(this.child, {this.inset = 15});
  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.all(inset),
    decoration: BoxDecoration(
      color: _white,
      border: Border.all(color: _line),
      borderRadius: BorderRadius.circular(16),
      boxShadow: const [
        BoxShadow(
          color: Color(0x031c1714),
          offset: Offset(0, 4),
          blurRadius: 14,
        ),
      ],
    ),
    child: child,
  );
}

class _Button extends StatelessWidget {
  final String text;
  final String? icon;
  final VoidCallback? onTap;
  final bool loading;
  const _Button(this.text, this.onTap, {this.icon, this.loading = false});
  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !loading;
    final color = enabled ? _white : _muted;
    return FilledButton(
      onPressed: enabled ? onTap : null,
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 10),
        minimumSize: const Size(0, 46),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        backgroundColor: _red,
        disabledBackgroundColor: const Color(0xfff0ebeb),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (loading) ...[
              const SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              _w(7),
            ] else if (icon != null) ...[
              _icon(icon!, 18, color),
              _w(6),
            ],
            Text(text, style: _body(14.7, color, FontWeight.w800)),
          ],
        ),
      ),
    );
  }
}

class _Warning extends StatelessWidget {
  final String message;
  const _Warning(this.message);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Semantics(
      liveRegion: true,
      child: Text(message, style: _body(13, _red, FontWeight.w600)),
    ),
  );
}

class _HubScope extends InheritedWidget {
  final HubOrderTracker hub;
  const _HubScope(this.hub, {required super.child});
  static HubOrderTracker of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_HubScope>()!.hub;
  @override
  bool updateShouldNotify(_HubScope old) => old.hub != hub;
}

// Match the actual ordered item by its Hub ID. No category or dish-name guesses.
Widget _food(OrderTrackingResponse o, [double size = 44]) {
  return Builder(
    builder: (context) {
      final slug = _present(o.restaurantSlug);
      final direct = o.items
          .map((i) => _present(i.thumb))
          .whereType<String>()
          .firstOrNull;
      final hub = _HubScope.of(context);
      Widget photo(String? url) {
        final uri = url == null ? null : Uri.tryParse(url);
        final placeholder = ColoredBox(
          color: _blush,
          child: Center(
            child: Icon(
              Icons.restaurant_rounded,
              color: _red,
              size: size * .47,
            ),
          ),
        );
        return ClipRRect(
          borderRadius: BorderRadius.circular(size * .29),
          child: SizedBox.square(
            dimension: size,
            child:
            uri?.scheme == 'https' &&
                uri!.host.isNotEmpty &&
                uri.userInfo.isEmpty
                ? Image.network(
              url!,
              fit: BoxFit.cover,
              cacheWidth: (size * 3).ceil(),
              errorBuilder: (_, error, stack) => placeholder,
              frameBuilder: (context, child, frame, sync) =>
              frame != null ? child : placeholder,
            )
                : placeholder,
          ),
        );
      }

      if (direct != null || slug == null || _present(o.restaurantLogo) != null)
        return photo(direct ?? o.restaurantLogo);
      return FutureBuilder<HubOrderMenu>(
        key: ValueKey(slug),
        future: hub.menu(slug),
        builder: (context, menu) {
          final data = menu.data;
          final thumb = o.items
              .map((i) => _present(data?.dishes[i.itemId]?.thumb))
              .whereType<String>()
              .firstOrNull;
          return photo(thumb ?? data?.logo);
        },
      );
    },
  );
}

Widget _icon(String name, [double size = 18, Color color = _red]) => Icon(
  switch (name) {
    'shopping-bag' => Icons.shopping_bag_outlined,
    'store' => Icons.storefront_outlined,
    'clock-3' => Icons.schedule_rounded,
    'circle-check' => Icons.check_circle_outline_rounded,
    'clipboard-check' => Icons.assignment_turned_in_outlined,
    'chef-hat' => Icons.soup_kitchen_outlined,
    'package-check' => Icons.inventory_2_outlined,
    'moped' => Icons.delivery_dining_rounded,
    'house' => Icons.home_outlined,
    'receipt-text' => Icons.receipt_long_outlined,
    'pencil-line' => Icons.edit_outlined,
    'copy' => Icons.copy_rounded,
    'ticket' => Icons.confirmation_number_outlined,
    'check' => Icons.check_rounded,
    'lock-keyhole' => Icons.lock_outline_rounded,
    'banknote' => Icons.payments_outlined,
    'map-pin' => Icons.location_on_outlined,
    'star' => Icons.star_border_rounded,
    _ => Icons.restaurant_outlined,
  },
  size: size,
  color: color,
);

class _CircleAction extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool accent;
  const _CircleAction(
      this.icon,
      this.tooltip,
      this.onTap, {
        this.accent = false,
      });
  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: accent ? _blush : _white,
      shape: CircleBorder(
        side: BorderSide(color: accent ? const Color(0xffeedcde) : _line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox.square(
          dimension: 42,
          child: Icon(
            icon,
            color: accent ? _red : _ink,
            size: accent ? 17 : 18,
          ),
        ),
      ),
    ),
  );
}

class _TrackingHeader extends StatelessWidget {
  final String? code, badge;
  final VoidCallback onBack, onTokens;
  final VoidCallback? onCopy;
  const _TrackingHeader({
    this.code,
    this.badge,
    required this.onBack,
    required this.onTokens,
    this.onCopy,
  });
  @override
  Widget build(BuildContext context) {
    final active = badge == 'Live';
    final color = active ? _green : _muted;
    return Padding(
      padding: const EdgeInsets.only(top: 9, bottom: 13),
      child: Row(
        children: [
          _CircleAction(Icons.arrow_back_rounded, 'Back', onBack),
          _w(10),
          Expanded(
            child: Tooltip(
              message: code == null ? 'Track order' : 'Copy tracking code',
              child: InkWell(
                onTap: onCopy,
                borderRadius: BorderRadius.circular(10),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 43),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Track order',
                        style: _heading(20).copyWith(height: 1.21),
                      ),
                      if (code != null) ...[
                        _h(2),
                        Text(
                          code!,
                          style: _codeStyle(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (badge != null) ...[
            _w(4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: active
                    ? const Color(0xffecf1e8)
                    : const Color(0xffeeeae7),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  _w(5),
                  Text(badge!, style: _body(11, color, FontWeight.w600)),
                ],
              ),
            ),
          ],
          _w(10),
          _CircleAction(
            Icons.dns_outlined,
            'Active orders',
            onTokens,
            accent: true,
          ),
        ],
      ),
    );
  }
}

class _StatusHero extends StatelessWidget {
  final OrderTrackingResponse order;
  const _StatusHero(this.order);
  @override
  Widget build(BuildContext context) {
    final o = order;
    final time = _time(context, o.readyBy);
    final note = _present(
      o.timeline.where((t) => t.status == o.status).lastOrNull?.note,
    );
    final message =
        _present(o.cancelReason) ??
            note ??
            switch (o.status) {
              'placed' ||
              'received' => 'Waiting for the restaurant to accept your order.',
              'accepted' || 'preparing' =>
              time != null
                  ? 'Ready by $time.'
                  : (o.prepMinutes ?? 0) > 0
                  ? 'Ready in about ${o.prepMinutes} min.'
                  : o.status == 'accepted'
                  ? 'The restaurant has confirmed your order.'
                  : 'The kitchen is preparing your order.',
              'ready' =>
              _pickup(o)
                  ? 'Your order is ready to collect.'
                  : 'Your order is ready for the rider.',
              'out_for_delivery' =>
              _present(o.riderName) != null
                  ? 'Your rider is ${o.riderName}.'
                  : 'Your order is on the way.',
              'completed' =>
              _pickup(o)
                  ? 'Your order has been collected.'
                  : 'Your order has been delivered.',
              'cancelled' || 'rejected' => 'This order is closed.',
              _ => null,
            };
    final meta = [
      if (o.type.isNotEmpty) o.type,
      _name(o),
    ].join('  ·  ').toUpperCase();
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      decoration: BoxDecoration(
        color: _ink,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 14,
                height: 2,
                decoration: BoxDecoration(
                  color: const Color(0xffff737c),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              _w(8),
              Expanded(
                child: Text(
                  meta,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: _body(
                    11.75,
                    _gold,
                    FontWeight.w700,
                  ).copyWith(letterSpacing: .65),
                ),
              ),
            ],
          ),
          _h(8),
          Semantics(
            liveRegion: true,
            child: Text(
              _status(o),
              style: _heading(
                23.5,
                _white,
              ).copyWith(height: 1.28, letterSpacing: .05),
            ),
          ),
          if (message != null) ...[
            _h(8),
            Text(
              message,
              style: _body(
                13.5,
                const Color(0xffeee6e1),
                FontWeight.w400,
              ).copyWith(height: 1.37),
            ),
          ],
        ],
      ),
    );
  }
}

class _ProgressCard extends StatelessWidget {
  final OrderTrackingResponse order;
  final VoidCallback? onEdit;
  const _ProgressCard({required this.order, required this.onEdit});
  @override
  Widget build(BuildContext context) {
    final o = order;
    final pickup = _pickup(o);
    final stopped = const {'cancelled', 'rejected'}.contains(o.status);
    final steps = <(String, String)>[
      ('placed', 'Sent to restaurant'),
      ('received', 'Restaurant received your order'),
      ('accepted', 'Order accepted'),
      ('preparing', 'Being prepared'),
      ('ready', 'Ready'),
      if (!pickup) ('out_for_delivery', 'On the way'),
      ('completed', pickup ? 'Picked up' : 'Delivered'),
    ];
    var current = steps.indexWhere((s) => s.$1 == o.status);
    if (current < 0) {
      // A declined/cancelled order has no future delivery steps.
      final history = o.timeline.where((e) => e.status != o.status);
      steps.clear();
      for (final event in history) {
        if (!steps.any((s) => s.$1 == event.status)) {
          steps.add((
          event.status,
          _present(event.label) ?? event.status.replaceAll('_', ' '),
          ));
        }
      }
      steps.add((o.status, _status(o)));
      current = steps.length - 1;
    }
    return _Surface(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Order progress',
                  style: _body(15.5, _ink, FontWeight.w600),
                ),
              ),
              _w(6),
              Text(
                stopped ? 'Closed' : '${current + 1} of ${steps.length} steps',
                style: _body(11.5, _muted, FontWeight.w600),
              ),
            ],
          ),
          _h(8),
          for (var i = 0; i < steps.length; i++)
            _ProgressStep(
              label: i == current && !(pickup && o.status == 'completed')
                  ? _status(o)
                  : steps[i].$2,
              current: i == current,
              done: i < current || i == current && o.status == 'completed',
              stopped: stopped && i == current,
              first: i == 0,
              last: i == steps.length - 1,
              edit: i == 0 ? onEdit : null,
            ),
        ],
      ),
      inset: 13.5,
    );
  }
}

class _ProgressStep extends StatelessWidget {
  final String label;
  final bool current, done, stopped, first, last;
  final VoidCallback? edit;
  const _ProgressStep({
    required this.label,
    required this.current,
    required this.done,
    required this.stopped,
    required this.first,
    required this.last,
    this.edit,
  });
  @override
  Widget build(BuildContext context) {
    final active = current && !done;
    final track = done ? const Color(0xff849775) : const Color(0xffcabeb7);
    return Semantics(
      selected: current,
      child: Stack(
        children: [
          if (!first)
            Positioned(
              left: 15,
              top: 0,
              bottom: 0,
              width: 2,
              child: FractionallySizedBox(
                heightFactor: .5,
                alignment: Alignment.topCenter,
                child: ColoredBox(
                  color: done || active
                      ? const Color(0xff849775)
                      : const Color(0xffcabeb7),
                ),
              ),
            ),
          if (!last)
            Positioned(
              left: 15,
              top: 0,
              bottom: 0,
              width: 2,
              child: FractionallySizedBox(
                heightFactor: .5,
                alignment: Alignment.bottomCenter,
                child: ColoredBox(color: track),
              ),
            ),
          if (current)
            Positioned.fill(
              top: 1,
              bottom: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: done ? const Color(0xffeef3eb) : _blush,
                  borderRadius: BorderRadius.circular(7),
                ),
              ),
            ),
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: edit == null ? 36 : 44),
            child: Row(
              children: [
                SizedBox(
                  width: 32,
                  child: Center(
                    child: Container(
                      width: 17,
                      height: 17,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: done
                            ? const Color(0xffecf1e9)
                            : active
                            ? _red
                            : const Color(0xfff2eae7),
                      ),
                      child: done
                          ? const Icon(
                        Icons.check_rounded,
                        color: _green,
                        size: 11,
                      )
                          : stopped
                          ? const Icon(Icons.close, color: _white, size: 12)
                          : Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: active ? _white : _muted,
                        ),
                      ),
                    ),
                  ),
                ),
                _w(2),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Text(
                      label,
                      style: _body(
                        13.7,
                        active
                            ? _red
                            : current
                            ? _green
                            : done
                            ? _ink
                            : _muted,
                        active
                            ? FontWeight.w700
                            : done
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                ),
                if (edit != null) ...[
                  _w(4),
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Material(
                      color: _blush,
                      shape: const StadiumBorder(
                        side: BorderSide(color: Color(0xffeadadc)),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: edit,
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 42),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.edit_outlined,
                                size: 12,
                                color: _red,
                              ),
                              _w(5),
                              Text(
                                'Edit',
                                style: _body(12, _red, FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ] else
                  _w(4),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderLink extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final VoidCallback onTap;
  const _OrderLink({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) => Material(
    color: _white,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: const BorderSide(color: _line),
    ),
    child: InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 65),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Row(
          children: [
            _IconTile(icon),
            _w(10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: _body(14, _ink, FontWeight.w600)),
                  _h(2),
                  Text(subtitle, style: _body(12, _muted, FontWeight.w400)),
                ],
              ),
            ),
            _w(6),
            const Icon(Icons.chevron_right_rounded, size: 17, color: _muted),
          ],
        ),
      ),
    ),
  );
}

class _IconTile extends StatelessWidget {
  final IconData icon;
  const _IconTile(this.icon);
  @override
  Widget build(BuildContext context) => Container(
    width: 35,
    height: 35,
    decoration: BoxDecoration(
      color: _blush,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Icon(icon, color: _red, size: 17),
  );
}

class _PillAction extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  const _PillAction({
    required this.label,
    required this.icon,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onTap,
    style: FilledButton.styleFrom(
      backgroundColor: _red,
      foregroundColor: _white,
      minimumSize: const Size.fromHeight(48),
      shape: const StadiumBorder(),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
    ),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 17),
        _w(8),
        Flexible(
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: _body(15, _white, FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}

class _CallButton extends StatelessWidget {
  final String label, phone;
  const _CallButton(this.label, this.phone);
  @override
  Widget build(BuildContext context) => TextButton.icon(
    icon: const Icon(Icons.phone_outlined, size: 18),
    label: Text('$label · $phone'),
    onPressed: () async {
      try {
        if (await launchUrl(
          Uri(scheme: 'tel', path: phone.replaceAll(RegExp('[^0-9+]'), '')),
        ))
          return;
      } catch (_) {}
      if (context.mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Call $phone')));
    },
  );
}

class _Rider extends StatelessWidget {
  final OrderTrackingResponse order;
  const _Rider(this.order);
  @override
  Widget build(BuildContext context) {
    final name = _present(order.riderName) ?? 'Delivery rider';
    return _Surface(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _icon('moped', 22),
              _w(9),
              Expanded(child: Text(name, style: _heading(17))),
            ],
          ),
          if (_present(order.riderPhone) != null)
            _CallButton('Call rider', order.riderPhone!),
          _h(6),
          if (order.riderLat != null && order.riderLng != null)
            RiderLiveMapCard(
              key: ValueKey(order.code),
              riderLat: order.riderLat!,
              riderLng: order.riderLng!,
              riderName: name,
            )
          else
            Text('Live location is unavailable.', style: _body(13, _muted)),
        ],
      ),
    );
  }
}

class _Parts extends StatelessWidget {
  final TrackedBill snap;
  final TrackedRestaurantOrder chosen;
  final VoidCallback onCopy;
  final ValueChanged<TrackedRestaurantOrder> onSelect;
  const _Parts({
    required this.snap,
    required this.chosen,
    required this.onCopy,
    required this.onSelect,
  });
  @override
  Widget build(BuildContext context) => _Surface(
    Column(
      children: [
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: onCopy,
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        'Bill ${snap.id.code}',
                        style: _body(14, _ink, FontWeight.w800),
                      ),
                    ),
                    _w(5),
                    _icon('copy', 15),
                  ],
                ),
              ),
            ),
            Text(
              snap.payable == null
                  ? 'Total ${_money(snap.total, chosen.order.currency)}'
                  : 'Payable ${_money(snap.payable!, chosen.order.currency)}',
              style: _body(14, _red, FontWeight.w700),
            ),
          ],
        ),
        _h(8),
        Align(
          alignment: Alignment.centerLeft,
          child: Wrap(
            spacing: 7,
            children: [
              for (final p in snap.parts)
                ChoiceChip(
                  label: Text(_name(p.order)),
                  showCheckmark: false,
                  selected: p.id.code == chosen.id.code,
                  selectedColor: _blush,
                  side: BorderSide(
                    color: p.id.code == chosen.id.code ? _red : _line,
                  ),
                  onSelected: (_) => onSelect(p),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _TokenDrawer extends StatelessWidget {
  final List<TrackedBill> entries;
  final TrackedBill? selected;
  final bool loading, incomplete;
  final ValueChanged<TrackedBill> onSelect;
  final VoidCallback onTrack, onClose, onRetry;
  final VoidCallback? onManage;
  const _TokenDrawer({
    required this.entries,
    required this.selected,
    required this.loading,
    required this.incomplete,
    required this.onSelect,
    required this.onTrack,
    required this.onManage,
    required this.onClose,
    required this.onRetry,
  });
  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return Drawer(
      width: (width - 57).clamp(width * .83, width * .92).clamp(0.0, 390.0),
      backgroundColor: _paper,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(left: Radius.circular(23)),
      ),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        left: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(15, 13, 15, 11),
              child: Row(
                children: [
                  const _IconTile(Icons.dns_outlined),
                  _w(9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Active orders', style: _heading(20)),
                        _h(1),
                        Text(
                          'Saved on this device',
                          style: _body(12, _muted, FontWeight.w400),
                        ),
                      ],
                    ),
                  ),
                  _w(4),
                  _CircleAction(
                    Icons.close_rounded,
                    'Close active orders',
                    onClose,
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            if (loading) const LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(15, 11, 15, 10),
                children: [
                  if (!loading && entries.isEmpty && !incomplete)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 32),
                      child: Text(
                        'No active orders on this device.',
                        textAlign: TextAlign.center,
                        style: _body(14, _muted),
                      ),
                    ),
                  for (final item in entries) ...[
                    _TokenTile(
                      bill: item,
                      viewing:
                      selected?.id.code == item.id.code ||
                          item.parts.any((p) => p.id.code == selected?.id.code),
                      onSelect: () => onSelect(item),
                    ),
                    _h(8),
                  ],
                  if (incomplete)
                    TextButton.icon(
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retry loading active orders'),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(15, 0, 15, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Divider(height: 1),
                  TextButton.icon(
                    onPressed: onManage,
                    icon: const Icon(Icons.delete_outline_rounded, size: 19),
                    label: const Text('Manage saved orders'),
                  ),
                  Row(
                    children: [
                      const Icon(
                        Icons.lock_outline_rounded,
                        size: 13,
                        color: _muted,
                      ),
                      _w(6),
                      Expanded(
                        child: Text(
                          'Short codes work for orders saved on this phone.',
                          style: _body(11.5, _muted, FontWeight.w400),
                        ),
                      ),
                    ],
                  ),
                  _h(9),
                  _PillAction(
                    label: 'Track another order',
                    icon: Icons.add_rounded,
                    onTap: onTrack,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TokenTile extends StatelessWidget {
  final TrackedBill bill;
  final bool viewing;
  final VoidCallback onSelect;
  const _TokenTile({
    required this.bill,
    required this.viewing,
    required this.onSelect,
  });
  @override
  Widget build(BuildContext context) {
    final o = bill.select(null).order;
    final count = bill.parts.where((p) => !p.isFinal).length;
    final summary = !bill.id.isBill
        ? _status(o)
        : _pickup(o)
        ? count == 1
        ? 'One pickup remaining'
        : '$count pickups remaining'
        : count == 1
        ? 'One delivery still coming'
        : '$count deliveries still coming';
    return Semantics(
      selected: viewing,
      button: true,
      child: Material(
        color: viewing ? _blush : _white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: viewing ? const Color(0xffe5c8ce) : _line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onSelect,
          child: Container(
            constraints: const BoxConstraints(minHeight: 79),
            padding: const EdgeInsets.fromLTRB(12, 10, 11, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              bill.id.isBill ? 'Combined bill' : _name(o),
                              style: _body(
                                14,
                                viewing ? _red : _ink,
                                FontWeight.w600,
                              ),
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            ),
                          ),
                          if (viewing) ...[
                            _w(6),
                            Text(
                              'Viewing',
                              style: _body(11, _red, FontWeight.w600),
                            ),
                          ],
                        ],
                      ),
                      _h(2),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              bill.id.code,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _codeStyle(),
                            ),
                          ),
                        ],
                      ),
                      _h(3),
                      Text(
                        summary,
                        style: _body(12, _muted, FontWeight.w400),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                _w(5),
                Icon(
                  Icons.chevron_right_rounded,
                  color: viewing ? _red : _muted,
                  size: 17,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FindOrder extends StatefulWidget {
  final ValueNotifier<List<TrackedBill>> entries;
  final Future<String?> Function(String) onLookup;
  const _FindOrder({required this.entries, required this.onLookup});
  @override
  State<_FindOrder> createState() => _FindOrderState();
}

class _FindOrderState extends State<_FindOrder> {
  final _controller = TextEditingController();
  bool _waiting = false;
  String? _error;
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_waiting) return;
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() => _error = 'Enter your CH- order code or CK- bill code.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _waiting = true;
      _error = null;
    });
    final error = await widget.onLookup(text);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _waiting = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) => _Sheet(
    title: 'Track another order',
    busy: _waiting,
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Lookup(
          controller: _controller,
          busy: _waiting,
          error: _error,
          track: _submit,
          embedded: true,
        ),
        _h(8),
        Text(
          'Use a saved CH- or CK- code. For a new phone, paste the private ID or tracking link.',
          style: _body(13, _muted),
        ),
        ValueListenableBuilder<List<TrackedBill>>(
          valueListenable: widget.entries,
          builder: (context, entries, _) => entries.isEmpty
              ? const SizedBox.shrink()
              : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _h(18),
              Text('Saved orders', style: _heading(16)),
              _h(10),
              for (final bill in entries) ...[
                _TokenTile(
                  bill: bill,
                  viewing: false,
                  onSelect: () {
                    if (!_waiting) Navigator.of(context).pop(bill);
                  },
                ),
                _h(8),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

class _Activity extends StatelessWidget {
  final OrderTrackingResponse order;
  final VoidCallback onCopy;
  const _Activity(this.order, this.onCopy);
  @override
  Widget build(BuildContext context) {
    final events = order.timeline;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 28),
        Text('Status history', style: _heading(17)),
        _h(10),
        if (events.isEmpty) Text(_status(order), style: _body(14)),
        for (final e in events)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.history_rounded, size: 18, color: _red),
                _w(8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _present(e.label) ?? e.status.replaceAll('_', ' '),
                        style: _body(14, _ink, FontWeight.w600),
                      ),
                      if (_present(e.note) != null)
                        Text(
                          e.note!,
                          style: _body(13, _muted, FontWeight.w400),
                        ),
                    ],
                  ),
                ),
                _w(6),
                Text(_time(context, e.at) ?? '', style: _body(12, _muted)),
              ],
            ),
          ),
        if (_present(order.cancelReason) != null) _Warning(order.cancelReason!),
        if (_present(order.edit?.message) != null)
          Text(order.edit!.message!, style: _body(13, _muted)),
        if (_present(order.editReason) != null &&
            !order.canEdit &&
            !order.isFinal)
          Text(order.editReason!, style: _body(13, _muted)),
        if (_present(order.restaurantPhone) != null)
          _CallButton('Call restaurant', order.restaurantPhone!),
        if (_present(order.riderPhone) != null)
          _CallButton('Call rider', order.riderPhone!),
        TextButton.icon(
          icon: const Icon(Icons.copy_rounded, size: 16),
          label: const Text('Copy tracking code'),
          onPressed: onCopy,
        ),
      ],
    );
  }
}

class _Lookup extends StatelessWidget {
  final TextEditingController controller;
  final String? error;
  final bool busy, embedded;
  final VoidCallback track;
  const _Lookup({
    required this.controller,
    required this.error,
    required this.busy,
    this.embedded = false,
    required this.track,
  });
  @override
  Widget build(BuildContext context) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!embedded) Text('Enter tracking code', style: _heading(17)),
        _h(10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                key: const ValueKey('tracking-token'),
                enabled: !busy,
                textInputAction: TextInputAction.go,
                autocorrect: false,
                enableSuggestions: false,
                smartDashesType: SmartDashesType.disabled,
                smartQuotesType: SmartQuotesType.disabled,
                onSubmitted: (_) => track(),
                style: _body(14),
                decoration: InputDecoration(
                  hintText: 'CH-… or CK-…',
                  prefixIcon: Padding(
                    padding: const EdgeInsets.all(12),
                    child: _icon('ticket', 18, _muted),
                  ),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 40,
                    minHeight: 44,
                  ),
                ),
              ),
            ),
            _w(9),
            SizedBox(width: 83, child: _Button('Track', track, loading: busy)),
          ],
        ),
        if (error != null) _Warning(error!),
      ],
    );
    return embedded ? content : _Surface(content);
  }
}

class _Sheet extends StatelessWidget {
  final String title;
  final Widget body;
  final Widget? footer;
  final bool busy;
  const _Sheet({
    required this.title,
    required this.body,
    this.footer,
    this.busy = false,
  });
  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !busy,
      child: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, box) {
            final compact =
                box.maxHeight < 450 ||
                    MediaQuery.textScalerOf(context).scale(16) > 22;
            final bottom = Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
                  child: footer,
                ),
              ],
            );
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 9, 12, 9),
                  child: Row(
                    children: [
                      Expanded(child: Text(title, style: _heading(21))),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: busy ? null : () => Navigator.pop(context),
                        style: IconButton.styleFrom(
                          side: const BorderSide(color: _line),
                        ),
                        icon: const Icon(Icons.close_rounded, size: 20),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Padding(padding: const EdgeInsets.all(20), child: body),
                        if (footer != null && compact) bottom,
                      ],
                    ),
                  ),
                ),
                if (footer != null && !compact) bottom,
              ],
            );
          },
        ),
      ),
    );
  }
}

Widget _lineItem(
    String label,
    String amount, {
      bool bold = false,
      bool faded = false,
    }) {
  final style = bold ? _heading(18) : _body(15, faded ? _muted : _ink);
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Expanded(child: Text(label, style: style)),
        _w(9),
        Text(
          amount,
          style: bold ? style : style.copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}

class _Receipt extends StatelessWidget {
  final TrackedRestaurantOrder part;
  final TrackedBill bill;
  final bool details;
  final VoidCallback onCopy;
  final VoidCallback onPrivateCopy, onBillCopy;
  const _Receipt({
    required this.onPrivateCopy,
    required this.onBillCopy,
    required this.part,
    required this.bill,
    required this.details,
    required this.onCopy,
  });
  @override
  Widget build(BuildContext context) {
    final o = part.order;
    final time = _time(context, o.placedAt ?? bill.placedAt);
    String price(int n) => _money(n, o.currency);
    final address = _present(o.address);
    return _Sheet(
      title: details ? 'Order details & activity' : 'Order receipt',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _food(o, 55),
              _w(13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_name(o), style: _heading(18)),
                    _h(4),
                    Text(
                      [o.code, if (time != null) 'Placed at $time'].join(' · '),
                      style: _body(13, _muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 32),
          for (final item in o.items) ...[
            _lineItem('${item.qty} × ${item.name}', price(item.lineTotal)),
            if (_present(item.note) != null)
              Text(item.note!, style: _body(13, _muted)),
          ],
          const Divider(height: 28),
          if (o.hasSubtotal)
            _lineItem('Subtotal', price(o.subtotal), faded: true),
          if (o.hasDeliveryFee && (!_pickup(o) || o.deliveryFee != 0))
            _lineItem('Delivery fee', price(o.deliveryFee), faded: true),
          _lineItem('Total', price(o.total), bold: true),
          if (bill.id.isBill) ...[
            const Divider(height: 23),
            _lineItem('Bill ${bill.id.code}', price(bill.total)),
            if (o.payToRider != null && !_pickup(o))
              _lineItem('Pay to this rider', price(o.payToRider!)),
            if (bill.payable != null)
              _lineItem('Total payable', price(bill.payable!), bold: true),
          ],
          if (_payment(o) != null ||
              _present(o.paymentStatus) != null ||
              (address != null && !_pickup(o))) ...[
            _h(13),
            Container(
              decoration: BoxDecoration(
                color: _paper,
                borderRadius: BorderRadius.circular(13),
              ),
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  if (_payment(o) != null || _present(o.paymentStatus) != null)
                    Row(
                      children: [
                        _icon('banknote', 19, _muted),
                        _w(10),
                        Expanded(
                          child: Text(
                            [
                              _payment(o),
                              _present(o.paymentStatus),
                            ].whereType<String>().join(' · '),
                            style: _body(14),
                          ),
                        ),
                      ],
                    ),
                  if (address != null && !_pickup(o)) ...[
                    _h(10),
                    Row(
                      children: [
                        _icon('map-pin', 19, _muted),
                        _w(10),
                        Expanded(child: Text(address, style: _body(14))),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (details) ...[
            _Activity(o, onCopy),
            TextButton.icon(
              icon: const Icon(Icons.lock_outline, size: 16),
              label: const Text('Copy private ID for another phone'),
              onPressed: onPrivateCopy,
            ),
            if (bill.id.isBill)
              TextButton.icon(
                icon: const Icon(Icons.lock_outline, size: 16),
                label: const Text('Copy private ID for the whole bill'),
                onPressed: onBillCopy,
              ),
          ],
        ],
      ),
      footer: _Button('Done', () => Navigator.pop(context)),
    );
  }
}

class _Rating extends StatefulWidget {
  final TrackedRestaurantOrder part;
  final http.Client client;
  const _Rating({required this.part, required this.client});
  @override
  State<_Rating> createState() => _RatingState();
}

class _RatingState extends State<_Rating> {
  final _comment = TextEditingController();
  final _traits = <String>{};
  int _stars = 0;
  String? _error;
  bool _sending = false;
  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_sending || _stars == 0) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    final message = [
      if (_traits.isNotEmpty) _traits.join(', '),
      if (_comment.text.trim().isNotEmpty) _comment.text.trim(),
    ].join('\n');
    try {
      await OrderApiService.submitOrderReview(
        client: widget.client,
        code: widget.part.id.code,
        trackingToken: widget.part.id.token,
        rating: _stars,
        comment: message.isEmpty ? null : message,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted)
        setState(() {
          _sending = false;
          _error = e is HubOrderError
              ? e.message
              : 'Could not submit your rating. Please try again.';
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.part.order;
    final time = _time(
      context,
      o.timeline.where((e) => e.status == 'completed').lastOrNull?.at,
    );
    final traits = _stars >= 4
        ? ['Tasty food', 'On time', 'Well packed']
        : [
      'Food quality',
      _pickup(o) ? 'Wait time' : 'Delivery time',
      'Packaging',
    ];
    return _Sheet(
      title: 'Rate your order',
      busy: _sending,
      body: Column(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              _food(o, 78),
              Positioned(
                right: -5,
                bottom: -4,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _green,
                    border: Border.all(color: _white, width: 3),
                  ),
                  child: _icon('check', 16, _white),
                ),
              ),
            ],
          ),
          _h(15),
          Text('How was your meal?', style: _heading(22)),
          _h(5),
          Text(
            [
              _name(o),
              if (time != null)
                '${_pickup(o) ? 'Collected' : 'Delivered'} at $time',
            ].join(' · '),
            textAlign: TextAlign.center,
            style: _body(14, _muted),
          ),
          _h(13),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (int i = 1; i <= 5; i++)
                  IconButton(
                    tooltip: '$i ${i == 1 ? 'star' : 'stars'}',
                    onPressed: _sending
                        ? null
                        : () => setState(() {
                      _stars = i;
                      _traits.clear();
                    }),
                    iconSize: 39,
                    padding: const EdgeInsets.all(5),
                    icon: Icon(
                      i <= _stars
                          ? Icons.star_rounded
                          : Icons.star_border_rounded,
                      color: i <= _stars
                          ? const Color(0xfff5ab20)
                          : const Color(0xffcebfc0),
                    ),
                  ),
              ],
            ),
          ),
          Text(
            const [
              'Tap a star to rate',
              'Poor',
              'Fair',
              'Okay',
              'Good',
              'Excellent',
            ][_stars],
            style: _body(14, _stars == 0 ? _muted : _ink, FontWeight.w700),
          ),
          if (_stars > 0) ...[
            _h(12),
            Wrap(
              spacing: 6,
              alignment: WrapAlignment.center,
              children: [
                for (final label in traits)
                  FilterChip(
                    showCheckmark: false,
                    label: Text(
                      label,
                      style: _body(
                        12.5,
                        _traits.contains(label) ? _red : _ink,
                        FontWeight.w700,
                      ),
                    ),
                    selected: _traits.contains(label),
                    selectedColor: _blush,
                    side: BorderSide(
                      color: _traits.contains(label) ? _red : _line,
                    ),
                    onSelected: _sending
                        ? null
                        : (v) => setState(() {
                      if (v) {
                        _traits.add(label);
                      } else {
                        _traits.remove(label);
                      }
                    }),
                  ),
              ],
            ),
          ],
          _h(18),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Your feedback (optional)',
              style: _body(14, _ink, FontWeight.w700),
            ),
          ),
          _h(9),
          TextField(
            controller: _comment,
            enabled: !_sending,
            maxLines: 3,
            maxLength: 500,
            style: _body(14),
            decoration: const InputDecoration(
              hintText: 'Tell us about your order',
              counterText: '',
            ),
          ),
          if (_error != null) _Warning(_error!),
        ],
      ),
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _Button(
            'Submit rating',
            _stars == 0 ? null : _submit,
            loading: _sending,
          ),
          TextButton(
            onPressed: _sending ? null : () => Navigator.pop(context),
            child: Text(
              'Maybe later',
              style: _body(14, _muted, FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

class _Dish {
  final int id;
  final String name;
  int price, qty;
  String note;
  _Dish(this.id, this.name, this.price, this.qty, [this.note = '']);
  OrderItemPayload get payload => {
    'item_id': id,
    'qty': qty,
    if (note.trim().isNotEmpty) 'note': note.trim(),
  };
}

class _Editor extends StatefulWidget {
  final TrackedRestaurantOrder part;
  final HubOrderTracker hub;
  final ValueNotifier<TrackedBill?> live;
  final Future<TrackedBill?> Function() refresh;
  const _Editor({
    required this.part,
    required this.hub,
    required this.live,
    required this.refresh,
  });
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  final _dishes = <_Dish>[];
  final _menu = <_Dish>[];
  String? _error, _menuError;
  bool _busy = false, _quoting = true, _loadingMenu = true, _adding = false;
  Timer? _debounce;
  int _sequence = 0;
  CartQuoteResponse? _price;
  late final String _initial;
  late String _currency;
  OrderTrackingResponse get _order => widget.part.order;
  String get _slug => _order.restaurantSlug!.trim();
  List<OrderItemPayload> get _items => [
    for (final d in _dishes)
      if (d.qty > 0) d.payload,
  ];
  bool get _changed => jsonEncode(_items) != _initial;
  String _fingerprint(OrderTrackingResponse o) => jsonEncode([
    o.restaurantSlug,
    o.type,
    for (final item in o.items) [item.itemId, item.qty, item.note],
  ]);
  String? _lock(TrackedBill? snapshot) {
    final p = snapshot?.select(widget.part.id.code);
    if (p == null ||
        p.id.code != widget.part.id.code ||
        p.id.token != widget.part.id.token) {
      return 'Close this panel and check the order again.';
    }
    if (!_editable(p))
      return _present(p.order.editReason) ??
          'Editing has closed for this order.';
    if (_fingerprint(p.order) != _fingerprint(_order))
      return 'This order changed. Reopen the editor to see the new items.';
    return null;
  }

  @override
  void initState() {
    super.initState();
    _currency = _order.currency;
    for (final item in _order.items) {
      if (item.itemId > 0)
        _dishes.add(
          _Dish(
            item.itemId,
            item.name,
            item.unitPrice,
            item.qty,
            item.note ?? '',
          ),
        );
    }
    _initial = jsonEncode(_items);
    _loadMenu();
    _quote(++_sequence);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _loadMenu() async {
    try {
      final data = await widget.hub.menu(_slug, refresh: true);
      if (!mounted) return;
      final menu = [
        for (final d in data.dishes.values) _Dish(d.id, d.name, d.price, 0),
      ];
      _currency = _present(data.currency) ?? _order.currency;
      setState(() {
        _menu.clear();
        _menu.addAll(menu);
        _loadingMenu = false;
        _menuError = null;
      });
    } catch (_) {
      if (mounted)
        setState(() {
          _loadingMenu = false;
          _menuError = 'Menu unavailable. Retry';
        });
    }
  }

  void _change(VoidCallback action) {
    if (_busy) return;
    _debounce?.cancel();
    final version = ++_sequence;
    setState(() {
      action();
      _error = null;
      _quoting = true;
      _price = null;
    });
    _debounce = Timer(const Duration(milliseconds: 380), () => _quote(version));
  }

  Future<CartQuoteResponse?> _quote(int version) async {
    final items = _items;
    CartQuoteResponse? price;
    String? failure;
    if (items.isEmpty || items.length > 40) {
      failure = 'Choose between 1 and 40 items.';
    } else {
      try {
        price = await OrderApiService.quoteCart(
          client: widget.hub.client,
          type: _order.type,
          restaurantSlug: _slug,
          items: items,
        );
        if (!price.ok)
          failure = price.errors.isEmpty
              ? 'Some items are unavailable.'
              : price.errors.join('\n');
      } catch (e) {
        failure = e is HubOrderError
            ? e.message
            : 'Could not update the total. Check your connection and retry.';
      }
    }
    if (!mounted || version != _sequence) return null;
    setState(() {
      _price = price;
      _quoting = false;
      _error = failure;
      if (price != null) {
        _currency = _present(price.currency) ?? _currency;
        for (final line in price.lines) {
          for (final d in _dishes.where((d) => d.id == line.itemId)) {
            d.price = line.unitPrice;
          }
        }
      }
    });
    return failure == null ? price : null;
  }

  Future<void> _save() async {
    if (_busy ||
        _quoting ||
        !_changed ||
        _price?.ok != true ||
        _lock(widget.live.value) != null)
      return;
    final quoted = _price!;
    setState(() {
      _busy = true;
      _error = null;
    });
    FocusScope.of(context).unfocus();
    try {
      final price = await _quote(++_sequence);
      if (price == null || !mounted) return;
      if (price.total != quoted.total || price.currency != quoted.currency) {
        setState(
              () =>
          _error = 'The price changed. Review the new total before saving.',
        );
        return;
      }
      // The order could have been accepted or edited on another phone while
      // this sheet was open. Read the same bill and match this exact part.
      final latest = await widget.refresh();
      if (!mounted) return;
      if (latest == null) {
        setState(
              () => _error = 'Could not confirm the order status. Try again.',
        );
        return;
      }
      if (_lock(latest) != null) return;
      final result = await OrderApiService.updateOrder(
        client: widget.hub.client,
        code: widget.part.id.code,
        trackingToken: widget.part.id.token,
        restaurantSlug: _slug,
        items: _items,
      );
      if (!mounted) return;
      if (result.code != widget.part.id.code) throw const FormatException();
      Navigator.pop(
        context,
        result.edit?.isPending == true
            ? 'Sending your change to the restaurant…'
            : 'Order updated.',
      );
    } catch (e) {
      if (!mounted) return;
      // Never resend automatically. Even a timeout may follow an applied PUT.
      final latest = await widget.refresh();
      if (!mounted) return;
      final current = latest?.select(widget.part.id.code);
      if (current != null &&
          current.id.code == widget.part.id.code &&
          current.order.edit?.isPending == true) {
        Navigator.pop(context, 'Sending your change to the restaurant…');
        return;
      }
      final msg = e.toString();
      final validation = msg.endsWith('(422)') || msg.endsWith('(409)');
      setState(
            () => _error = e is HubOrderError
            ? e.message
            : validation
            ? msg.replaceFirst('Exception: ', '')
            : 'Could not confirm your changes. Check the receipt before trying again.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _row(_Dish dish, bool locked) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 9),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(dish.name, style: _body(15, _ink, FontWeight.w800)),
                  if (dish.price > 0)
                    Text(
                      '${_money(dish.price, _currency)} each',
                      style: _body(13, _muted),
                    ),
                ],
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                color: _paper,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _line),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Remove one ${dish.name}',
                    visualDensity: VisualDensity.compact,
                    onPressed: locked || dish.qty <= 0
                        ? null
                        : () => _change(() => dish.qty--),
                    icon: const Icon(Icons.remove_rounded, size: 19),
                  ),
                  Text('${dish.qty}', style: _body(15, _ink, FontWeight.w800)),
                  IconButton(
                    tooltip: 'Add one ${dish.name}',
                    visualDensity: VisualDensity.compact,
                    onPressed: locked || dish.qty >= 30
                        ? null
                        : () => _change(() => dish.qty++),
                    icon: const Icon(Icons.add_rounded, size: 19),
                    color: _red,
                  ),
                ],
              ),
            ),
          ],
        ),
        if (dish.qty > 0) ...[
          _h(8),
          TextFormField(
            key: ObjectKey(dish),
            initialValue: dish.note,
            enabled: !locked,
            style: _body(14),
            maxLength: 150,
            decoration: const InputDecoration(
              hintText: 'Kitchen note (optional)',
              counterText: '',
              contentPadding: EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
            ),
            onChanged: (value) => _change(() => dish.note = value),
          ),
        ],
      ],
    ),
  );
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<TrackedBill?>(
    valueListenable: widget.live,
    builder: (context, snapshot, _) {
      final reason = _lock(snapshot);
      final locked = _busy || reason != null;
      final count = _dishes.fold<int>(0, (total, d) => total + d.qty);
      final candidates = _menu
          .where((m) => !_dishes.any((d) => d.id == m.id))
          .toList();
      return _Sheet(
        title: 'Edit order',
        busy: _busy,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Make changes before ${_name(_order)} accepts your order.',
              style: _body(14, _muted),
            ),
            if (_order.items.any((i) => i.itemId <= 0))
              const _Warning(
                'A dish was removed from the menu. Saving will leave it out.',
              ),
            _h(6),
            for (final d in _dishes) _row(d, locked),
            const Divider(height: 20),
            if (_loadingMenu)
              const LinearProgressIndicator(minHeight: 2)
            else if (_menuError != null)
              TextButton(
                onPressed: locked
                    ? null
                    : () {
                  setState(() => _loadingMenu = true);
                  _loadMenu();
                },
                child: Text(_menuError!),
              )
            else if (candidates.isNotEmpty) ...[
                TextButton.icon(
                  onPressed: locked
                      ? null
                      : () => setState(() => _adding = !_adding),
                  icon: Icon(_adding ? Icons.expand_less : Icons.add),
                  label: Text(_adding ? 'Hide menu' : 'Add items'),
                ),
                if (_adding)
                  for (final dish in candidates)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        dish.name,
                        style: _body(14, _ink, FontWeight.w700),
                      ),
                      subtitle: Text(_money(dish.price, _currency)),
                      trailing: const Icon(Icons.add_circle_outline, color: _red),
                      onTap: locked
                          ? null
                          : () => _change(() {
                        dish.qty = 1;
                        _dishes.add(dish);
                        _adding = false;
                      }),
                    ),
              ],
            if (_present(_order.restaurantPhone) != null && reason != null)
              _CallButton('Call restaurant', _order.restaurantPhone!),
          ],
        ),
        footer: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (reason != null)
              _Warning(reason)
            else if (_error != null)
              _Warning(_error!),
            if (!locked && !_quoting && _price == null && count > 0)
              TextButton(
                onPressed: () => _change(() {}),
                child: const Text('Retry quote'),
              ),
            _lineItem(
              '${_count(count)}${_pickup(_order) ? '' : ' with delivery'}',
              _quoting
                  ? 'Updating…'
                  : _price?.ok == true
                  ? _money(_price!.total, _currency)
                  : '—',
              bold: true,
            ),
            _h(8),
            _Button(
              'Save changes',
              !locked && !_quoting && _changed && _price?.ok == true
                  ? _save
                  : null,
              loading: _busy,
            ),
          ],
        ),
      );
    },
  );
}
