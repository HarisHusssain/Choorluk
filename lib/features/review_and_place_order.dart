import 'dart:async';

import 'package:delicious_stop/features/location_picker.dart';
import 'package:delicious_stop/features/order_placed_screen.dart';
import 'package:delicious_stop/services/menu_api_services.dart';
import 'package:delicious_stop/services/order_api_service.dart';
import 'package:delicious_stop/theme/choorluk_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

enum Fulfilment { pickup, delivery }

class ReviewAndPlaceOrder extends StatefulWidget {
  final int itemCount;
  final int subtotal;
  final int? total;
  final int? deliveryFeeOverride;
  final int restaurantCount;
  final VoidCallback? onOrderPlaced;
  final String specialInstructions;
  final List<OrderItemPayload> items;
  final String? restaurantName;
  final double? customerLat;
  final double? customerLng;

  const ReviewAndPlaceOrder({
    super.key,
    required this.itemCount,
    required this.subtotal,
    this.total,
    this.deliveryFeeOverride,
    this.restaurantCount = 1,
    this.specialInstructions = '',
    this.onOrderPlaced,
    this.items = const [],
    this.restaurantName,
    this.customerLat,
    this.customerLng,
  });

  @override
  State<ReviewAndPlaceOrder> createState() => _ReviewAndPlaceOrderState();
}

class _ReviewAndPlaceOrderState extends State<ReviewAndPlaceOrder> {
  static const _paper = ChoorlukColors.brandAlabaster;
  static const _ink = ChoorlukColors.lightOnBackground;
  static const _muted = ChoorlukColors.lightOnSurfaceVariant;
  static const _line = ChoorlukColors.lightOutlineVariant;
  static const _crimson = ChoorlukColors.lightPrimary;
  static const _rose = ChoorlukColors.lightSurfaceContainerLow;
  static const _sand = ChoorlukColors.lightSurfaceDim;
  static const _surface = ChoorlukColors.lightSurfaceContainerLowest;
  static const _margin = ChoorlukSpacing.gridGutter;

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  Fulfilment _fulfilment = Fulfilment.delivery;
  bool _isSubmitting = false;
  bool _isLoadingQuote = false;
  String? _quoteError;
  String? _idempotencyKey;
  CartQuoteResponse? _liveCheckoutQuote;

  String? _street;
  String? _locality;

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _mobileController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();

  bool get _isMultiRestaurant => widget.restaurantCount > 1;

  String get _apiOrderType =>
      _fulfilment == Fulfilment.delivery ? 'delivery' : 'pickup';

  String get _displayCurrency {
    final raw = (_liveCheckoutQuote?.currency ?? 'PKR').toUpperCase();
    return raw == 'PKR' ? 'Rs' : raw;
  }

  String get _restaurantLabel {
    if (_isMultiRestaurant) return '${widget.restaurantCount} restaurants';
    final explicit = widget.restaurantName?.trim() ?? '';
    if (explicit.isNotEmpty) return explicit;
    final active = MenuApiService.activeRestaurantName.trim();
    return active.isNotEmpty ? active : 'Choorluk';
  }

  int get _deliveryFee {
    if (_fulfilment != Fulfilment.delivery) return 0;
    if (_liveCheckoutQuote != null) return _liveCheckoutQuote!.deliveryFee;
    return widget.deliveryFeeOverride ?? 0;
  }

  int get _subtotal => _liveCheckoutQuote?.subtotal ?? widget.subtotal;

  int get _total {
    if (_liveCheckoutQuote != null) return _liveCheckoutQuote!.total;
    if (_fulfilment != Fulfilment.delivery &&
        widget.total != null &&
        widget.total! > 0) {
      return widget.total!;
    }
    return _subtotal + _deliveryFee;
  }

  bool get _canPlaceOrder {
    if (_isSubmitting || _isLoadingQuote) return false;
    if (_quoteError != null) return false;
    if (_liveCheckoutQuote != null && !_liveCheckoutQuote!.ok) return false;
    return true;
  }

  String get fullPhoneNumber => '+92${_mobileController.text.trim()}';
  String get _combinedAddress => _addressController.text.trim();

  BoxDecoration _box(Color color, double radius, [Color? border]) => BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(radius),
    border: border == null ? null : Border.all(color: border),
  );

  Widget _card(Widget child, {double inset = ChoorlukSpacing.gutterSm}) =>
      Container(
        padding: EdgeInsets.symmetric(
          horizontal: inset,
          vertical: ChoorlukSpacing.gutterSm,
        ),
        decoration: _box(_surface, ChoorlukRadius.lg, _line),
        child: child,
      );

  Widget _heading(String label) =>
      Text(label, style: ChoorlukTypography.titleMd(color: _ink));

  @override
  void initState() {
    super.initState();
    _refreshCheckoutQuote();
  }

  @override
  void didUpdateWidget(covariant ReviewAndPlaceOrder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.itemCount != widget.itemCount ||
        oldWidget.subtotal != widget.subtotal ||
        oldWidget.total != widget.total ||
        oldWidget.deliveryFeeOverride != widget.deliveryFeeOverride ||
        oldWidget.restaurantCount != widget.restaurantCount ||
        oldWidget.specialInstructions != widget.specialInstructions ||
        oldWidget.items.length != widget.items.length) {
      _idempotencyKey = null;
      _refreshCheckoutQuote();
    }
  }

  Future<void> _refreshCheckoutQuote() async {
    if (widget.items.isEmpty) {
      setState(() {
        _liveCheckoutQuote = null;
        _quoteError = 'Your cart is empty. Add at least 1 item first.';
      });
      return;
    }

    setState(() {
      _isLoadingQuote = true;
      _quoteError = null;
    });

    try {
      final quote = _isMultiRestaurant
          ? await OrderApiService.quoteCheckout(
        type: _apiOrderType,
        items: widget.items,
      )
          : await OrderApiService.quoteCart(
        type: _apiOrderType,
        items: widget.items,
      );
      if (!mounted) return;
      setState(() {
        _liveCheckoutQuote = quote;
        _isLoadingQuote = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingQuote = false;
        _quoteError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  String? _validatePakistanPhone(String? value) {
    final digits = value?.trim() ?? '';
    if (digits.isEmpty) return 'Enter your mobile number';
    if (!RegExp(r'^3[0-9]{9}$').hasMatch(digits)) {
      return 'Enter 10 digits starting with 3 (e.g. 3337654321)';
    }
    return null;
  }

  String _formatPrice(int price) {
    return price.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (Match m) => '${m[1]},',
    );
  }

  void _invalidateIdempotencyKey() {
    _idempotencyKey = null;
  }

  Future<void> _onSelectOnMap() async {
    final String? pickedLocation = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (context) => const LocationPickerScreen()),
    );

    if (!mounted) return;
    if (pickedLocation != null && pickedLocation.trim().isNotEmpty) {
      _invalidateIdempotencyKey();
      final trimmed = pickedLocation.trim();
      final parts = trimmed
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      setState(() {
        _addressController.text = trimmed;
        if (parts.length > 1) {
          _street = parts.first;
          _locality = parts.sublist(1).join(', ');
        } else {
          _street = trimmed;
          _locality = null;
        }
      });
    }
  }

  void _onFulfilmentChanged(Fulfilment value) {
    if (_fulfilment == value) return;
    _invalidateIdempotencyKey();
    setState(() => _fulfilment = value);
    _refreshCheckoutQuote();
  }

  Future<void> _submitOrder() async {
    if (_isSubmitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    if (widget.items.isEmpty || widget.itemCount <= 0) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Your cart is empty.')));
      return;
    }

    if (_fulfilment == Fulfilment.delivery && _combinedAddress.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Enter or select your delivery address.'),
          ),
        );
      return;
    }

    if (_liveCheckoutQuote != null && !_liveCheckoutQuote!.ok) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              _liveCheckoutQuote!.errors.isNotEmpty
                  ? _liveCheckoutQuote!.errors.first
                  : 'Please fix cart issues before ordering.',
            ),
            backgroundColor: ChoorlukColors.lightError,
          ),
        );
      return;
    }

    _idempotencyKey ??= const Uuid().v4();

    final String trimmedAddress = _combinedAddress;
    final String locationDetail = _fulfilment == Fulfilment.delivery
        ? trimmedAddress
        : 'CHOORLUK. Counter Pickup, Peshawar';
    final String combinedNote = widget.specialInstructions.trim();

    setState(() => _isSubmitting = true);

    try {
      final result = await OrderApiService.placeOrder(
        orderType: _apiOrderType,
        uiOrderType: _fulfilment == Fulfilment.delivery ? 'Delivery' : 'Pickup',
        customerName: _nameController.text.trim(),
        phone: fullPhoneNumber,
        address: _fulfilment == Fulfilment.delivery ? trimmedAddress : null,
        customerLat: _fulfilment == Fulfilment.delivery ? widget.customerLat : null,
        customerLng: _fulfilment == Fulfilment.delivery ? widget.customerLng : null,
        note: combinedNote.isNotEmpty ? combinedNote : null,
        idempotencyKey: _idempotencyKey!,
        items: widget.items,
        restaurantName: _restaurantLabel,
      );

      if (!mounted) return;
      _idempotencyKey = null;
      widget.onOrderPlaced?.call();

      await Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => OrderPlacedScreen(
            orderId: result.code,
            trackingToken: result.trackingToken,
            orderType:
            _fulfilment == Fulfilment.delivery ? 'Delivery' : 'Pickup',
            customerName: _nameController.text.trim(),
            customerPhone: fullPhoneNumber,
            deliveryAddress: locationDetail,
            itemCount: widget.itemCount,
            totalAmount: result.total > 0 ? result.total : _total,
            specialInstructions: combinedNote,
          ),
        ),
      );
    } on TimeoutException {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Text('Request timed out. Tap Retry safely.'),
            backgroundColor: ChoorlukColors.lightError,
            action: SnackBarAction(
              label: 'RETRY',
              textColor: ChoorlukColors.lightOnError,
              onPressed: _submitOrder,
            ),
          ),
        );
    } catch (e) {
      if (!mounted) return;
      final errorText = e.toString().replaceFirst('Exception: ', '');
      if (errorText.startsWith('422:')) _refreshCheckoutQuote();

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              errorText.replaceFirst('422: ', ''),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            backgroundColor: ChoorlukColors.lightError,
            action: SnackBarAction(
              label: 'RETRY',
              textColor: ChoorlukColors.lightOnError,
              onPressed: _submitOrder,
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _mobileController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Widget _option(Fulfilment value, String label, IconData icon) {
    final selected = _fulfilment == value;
    final foreground = selected ? _crimson : _ink;
    final status = selected ? 'Selected' : 'Available';

    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? _rose : _surface,
          shape: RoundedRectangleBorder(
            borderRadius: ChoorlukRadius.cardBorderRadius,
            side: BorderSide(color: selected ? _crimson : _line),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _onFulfilmentChanged(value),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 18, color: selected ? _crimson : _muted),
                  const SizedBox(height: 3),
                  Text(label, style: ChoorlukTypography.labelLg(color: foreground)),
                  Text(
                    status,
                    style: ChoorlukTypography.labelSm(
                      color: selected ? _crimson : _muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _address() {
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: ChoorlukRadius.inputBorderRadius,
      borderSide: BorderSide(color: color),
    );

    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: _heading('Delivery address')),
              TextButton.icon(
                onPressed: _onSelectOnMap,
                icon: const Icon(Icons.location_on_outlined, size: 15),
                label: Text(
                  'Select on map',
                  style: ChoorlukTypography.labelSm(color: _crimson),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: _crimson,
                  backgroundColor: _rose,
                  minimumSize: const Size(0, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  shape: const StadiumBorder(),
                ),
              ),
            ],
          ),
          const SizedBox(height: ChoorlukSpacing.gutterSm),
          Semantics(
            label: 'Delivery address',
            child: TextFormField(
              controller: _addressController,
              minLines: 3,
              maxLines: 4,
              textInputAction: TextInputAction.newline,
              onChanged: (value) {
                _invalidateIdempotencyKey();
                final parts = value
                    .split(',')
                    .map((e) => e.trim())
                    .where((e) => e.isNotEmpty)
                    .toList();
                _street = parts.isNotEmpty ? parts.first : null;
                _locality =
                parts.length > 1 ? parts.sublist(1).join(', ') : null;
              },
              validator: (value) {
                if (_fulfilment == Fulfilment.delivery &&
                    (value == null || value.trim().isEmpty)) {
                  return 'Enter or select your delivery address';
                }
                return null;
              },
              style: ChoorlukTypography.bodyMd(color: _ink),
              decoration: InputDecoration(
                hintText: 'House, street, area',
                hintStyle: ChoorlukTypography.bodyMd(color: _muted),
                filled: true,
                fillColor: _paper,
                isDense: true,
                contentPadding: const EdgeInsets.fromLTRB(4, 12, 12, 12),
                prefixIcon: const Padding(
                  padding: EdgeInsets.only(top: 12, left: 10, right: 6),
                  child: Align(
                    alignment: Alignment.topCenter,
                    widthFactor: 1,
                    heightFactor: 1,
                    child: Icon(
                      Icons.location_on_outlined,
                      size: 18,
                      color: _muted,
                    ),
                  ),
                ),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 36,
                  minHeight: 40,
                ),
                enabledBorder: border(_line),
                focusedBorder: border(_crimson),
                errorBorder: border(ChoorlukColors.lightError),
                focusedErrorBorder: border(ChoorlukColors.lightError),
              ),
            ),
          ),
          if (_locality != null && _locality!.trim().isNotEmpty) ...[
            const SizedBox(height: ChoorlukSpacing.gutterXs),
            Text(
              _locality!.trim(),
              style: ChoorlukTypography.bodySm(color: _muted),
            ),
          ],
        ],
      ),
      inset: 12,
    );
  }

  Widget _field(
      String label,
      TextEditingController controller, {
        bool phone = false,
      }) {
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: ChoorlukRadius.inputBorderRadius,
      borderSide: BorderSide(color: color),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: ChoorlukTypography.labelSm(color: _muted)),
        const SizedBox(height: ChoorlukSpacing.gutterXs),
        Semantics(
          label: label,
          child: TextFormField(
            controller: controller,
            keyboardType: phone ? TextInputType.number : TextInputType.name,
            textInputAction: phone ? TextInputAction.done : TextInputAction.next,
            maxLength: phone ? 10 : null,
            onChanged: (_) => _invalidateIdempotencyKey(),
            inputFormatters: phone
                ? [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(10),
              TextInputFormatter.withFunction((oldValue, newValue) {
                if (newValue.text.startsWith('0')) {
                  final stripped =
                  newValue.text.replaceFirst(RegExp(r'^0+'), '');
                  return TextEditingValue(
                    text: stripped,
                    selection: TextSelection.collapsed(
                      offset: stripped.length,
                    ),
                  );
                }
                return newValue;
              }),
            ]
                : null,
            validator: phone
                ? _validatePakistanPhone
                : (value) => (value == null || value.trim().isEmpty)
                ? 'Enter your full name'
                : null,
            style: phone
                ? ChoorlukTypography.labelLg(color: _ink)
                : ChoorlukTypography.bodyMd(color: _ink),
            decoration: InputDecoration(
              counterText: phone ? '' : null,
              filled: true,
              fillColor: _paper,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
              prefixIcon: phone
                  ? Padding(
                padding: const EdgeInsets.only(left: 12, right: 8),
                child: Text(
                  '🇵🇰 +92',
                  style: ChoorlukTypography.labelLg(color: _ink),
                ),
              )
                  : null,
              prefixIconConstraints: const BoxConstraints(),
              enabledBorder: border(_line),
              focusedBorder: border(_crimson),
              errorBorder: border(ChoorlukColors.lightError),
              focusedErrorBorder: border(ChoorlukColors.lightError),
            ),
          ),
        ),
      ],
    );
  }

  Widget _amount(String label, String value, {bool emphasis = false}) => Row(
    children: [
      Expanded(
        child: Text(
          label,
          style: emphasis
              ? ChoorlukTypography.titleMd(color: _ink)
              : ChoorlukTypography.bodyMd(color: _muted),
        ),
      ),
      const SizedBox(width: ChoorlukSpacing.gutterSm),
      Text(
        value,
        style: emphasis
            ? ChoorlukTypography.headlineSm(color: _crimson)
            : ChoorlukTypography.labelLg(color: _ink),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final delivery = _fulfilment == Fulfilment.delivery;
    final items =
        '${widget.itemCount} ${widget.itemCount == 1 ? 'item' : 'items'}';
    final currency = _displayCurrency;
    final subtotalText = '$currency ${_formatPrice(_subtotal)}';
    final deliveryFeeText = '$currency ${_formatPrice(_deliveryFee)}';
    final totalText = '$currency ${_formatPrice(_total)}';
    final quoteErrors = _liveCheckoutQuote?.errors ?? const <String>[];

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: _surface,
      ),
      child: Scaffold(
        backgroundColor: _paper,
        body: SafeArea(
          bottom: false,
          child: Form(
            key: _formKey,
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: _margin),
                  constraints: const BoxConstraints(minHeight: 54),
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: _line)),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Back',
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.arrow_back, size: 18, color: _ink),
                        style: IconButton.styleFrom(
                          backgroundColor: _surface,
                          fixedSize: const Size(44, 44),
                          padding: EdgeInsets.zero,
                          side: const BorderSide(color: _line),
                        ),
                      ),
                      const SizedBox(width: ChoorlukSpacing.gridGutter),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Review & place order',
                              style: ChoorlukTypography.headlineMd(color: _ink),
                            ),
                            Text(
                              '$_restaurantLabel · $items',
                              style: ChoorlukTypography.labelSm(color: _muted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                      _margin,
                      ChoorlukSpacing.gutterSm,
                      _margin,
                      ChoorlukSpacing.gutterSm,
                    ),
                    children: [
                      Text(
                        '01  FULFILMENT',
                        style: ChoorlukTypography.labelMd(
                          color: _muted,
                        ).copyWith(letterSpacing: 0.7),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        'How would you like your order?',
                        style: ChoorlukTypography.titleLg(color: _ink),
                      ),
                      const SizedBox(height: 7),
                      Row(
                        children: [
                          _option(
                            Fulfilment.pickup,
                            'Pickup',
                            Icons.storefront_outlined,
                          ),
                          const SizedBox(width: ChoorlukSpacing.gutterSm),
                          _option(
                            Fulfilment.delivery,
                            'Delivery',
                            Icons.local_shipping_outlined,
                          ),
                        ],
                      ),
                      if (delivery) ...[
                        const SizedBox(height: 10),
                        _address(),
                      ],
                      const SizedBox(height: 10),
                      _card(
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _heading('Contact details'),
                            const SizedBox(height: 5),
                            _field('Full name', _nameController),
                            const SizedBox(height: 6),
                            _field(
                              'Mobile number',
                              _mobileController,
                              phone: true,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      _card(
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _heading('Order summary'),
                            const SizedBox(height: 5),
                            _amount('Subtotal', subtotalText),
                            if (delivery) ...[
                              const SizedBox(height: 5),
                              _amount('Delivery fee', deliveryFeeText),
                            ],
                            const Divider(
                              height: 11,
                              thickness: 1,
                              color: _line,
                            ),
                            _amount(
                              'Total',
                              _isLoadingQuote ? '...' : totalText,
                              emphasis: true,
                            ),
                          ],
                        ),
                        inset: 13,
                      ),
                      if (_quoteError != null ||
                          (_liveCheckoutQuote != null &&
                              !_liveCheckoutQuote!.ok &&
                              quoteErrors.isNotEmpty)) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: ChoorlukSpacing.gutterSm,
                          ),
                          decoration: _box(
                            _rose,
                            ChoorlukRadius.md,
                            ChoorlukColors.lightError.withValues(alpha: 0.35),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.error_outline,
                                size: 18,
                                color: ChoorlukColors.lightError,
                              ),
                              const SizedBox(width: ChoorlukSpacing.gutterSm),
                              Expanded(
                                child: Text(
                                  _quoteError ?? quoteErrors.first,
                                  style: ChoorlukTypography.bodySm(color: _ink),
                                ),
                              ),
                              if (_quoteError != null)
                                TextButton(
                                  onPressed: _refreshCheckoutQuote,
                                  child: Text(
                                    'Retry',
                                    style: ChoorlukTypography.labelSm(
                                      color: _crimson,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                      if (delivery) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: ChoorlukSpacing.gutterSm,
                          ),
                          decoration: _box(_sand, ChoorlukRadius.lg),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.payments_outlined,
                                size: 19,
                                color: _muted,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Cash on delivery',
                                      style: ChoorlukTypography.labelLg(
                                        color: _ink,
                                      ),
                                    ),
                                    Text(
                                      'Pay the rider when your order arrives.',
                                      style: ChoorlukTypography.bodyMd(
                                        color: _muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        bottomNavigationBar: Container(
          decoration: const BoxDecoration(
            color: _surface,
            border: Border(top: BorderSide(color: _line)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: _margin,
                vertical: ChoorlukSpacing.gutterSm,
              ),
              child: FilledButton(
                onPressed: _canPlaceOrder ? _submitOrder : null,
                style: FilledButton.styleFrom(
                  backgroundColor: ChoorlukColors.brandCrimson,
                  foregroundColor: ChoorlukColors.lightOnPrimary,
                  minimumSize: const Size.fromHeight(52),
                  shape: const StadiumBorder(),
                  textStyle: ChoorlukTypography.labelLg(
                    color: ChoorlukColors.lightOnPrimary,
                  ),
                ),
                child: _isSubmitting
                    ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    semanticsLabel: 'Placing order',
                  ),
                )
                    : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        'Place order · $totalText',
                        textAlign: TextAlign.center,
                      ),
                    ),
                    const SizedBox(width: ChoorlukSpacing.gutterSm),
                    const Icon(Icons.chevron_right, size: 15),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
