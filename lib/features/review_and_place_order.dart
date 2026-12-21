import 'dart:async';

import 'package:delicious_stop/features/location_picker.dart';
import 'package:delicious_stop/features/order_placed_screen.dart';
import 'package:delicious_stop/services/order_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

class ReviewAndPlaceOrder extends StatefulWidget {
  final int itemCount;
  final int subtotal;
  final int? total;
  final int? deliveryFeeOverride;
  final int restaurantCount;
  final VoidCallback? onOrderPlaced;
  final String specialInstructions;
  final List<OrderItemPayload> items;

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
  });

  @override
  State<ReviewAndPlaceOrder> createState() => _ReviewAndPlaceOrderState();
}

class _ReviewAndPlaceOrderState extends State<ReviewAndPlaceOrder> {
  static const Color bgCream = Color(0xFFFAF8F5);
  static const Color darkCharcoal = Color(0xFF1C1815);
  static const Color primaryRed = Color(0xFFD81330);

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  String _selectedOrderType = 'Pickup';
  bool _isPlacingOrder = false;
  bool _isLoadingQuote = false;
  String? _quoteError;
  String? _idempotencyKey;
  CartQuoteResponse? _liveCheckoutQuote;

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();

  bool get _isMultiRestaurant => widget.restaurantCount > 1;

  String get _apiOrderType =>
      _selectedOrderType == 'Delivery' ? 'delivery' : 'pickup';

  String get _currency => _liveCheckoutQuote?.currency ?? 'PKR';

  int get _deliveryFee {
    if (_liveCheckoutQuote != null) return _liveCheckoutQuote!.deliveryFee;
    return widget.deliveryFeeOverride ?? 0;
  }

  int get _subtotal => _liveCheckoutQuote?.subtotal ?? widget.subtotal;

  int get _total {
    if (_liveCheckoutQuote != null) return _liveCheckoutQuote!.total;
    if (_selectedOrderType != 'Delivery' &&
        widget.total != null &&
        widget.total! > 0) {
      return widget.total!;
    }
    return _subtotal + _deliveryFee;
  }

  bool get _canPlaceOrder {
    if (_isPlacingOrder || _isLoadingQuote) return false;
    if (_quoteError != null) return false;
    if (_liveCheckoutQuote != null && !_liveCheckoutQuote!.ok) return false;
    return true;
  }

  String get fullPhoneNumber => '+92${_phoneController.text.trim()}';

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
        oldWidget.specialInstructions != widget.specialInstructions) {
      _idempotencyKey = null;
      _refreshCheckoutQuote();
    }
  }

  Future<void> _refreshCheckoutQuote() async {
    if (widget.items.isEmpty) return;
    setState(() {
      _isLoadingQuote = true;
      _quoteError = null;
    });
    try {
      final quote = await OrderApiService.quoteCheckout(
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
    if (digits.isEmpty) {
      return 'Enter your mobile number';
    }
    if (!RegExp(r'^3[0-9]{9}$').hasMatch(digits)) {
      return 'Enter a valid 10-digit number starting with 3 (e.g. 3001234567)';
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

  Future<void> _openLocationPicker() async {
    final String? pickedLocation = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (context) => const LocationPickerScreen(),
      ),
    );

    if (!mounted) return;
    if (pickedLocation != null && pickedLocation.trim().isNotEmpty) {
      _invalidateIdempotencyKey();
      setState(() {
        _addressController.text = pickedLocation.trim();
      });
    }
  }

  Future<void> _submitOrder() async {
    if (_isPlacingOrder) return;

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    if (widget.items.isEmpty || widget.itemCount <= 0) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Your cart is empty. Add at least 1 item first.'),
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
            backgroundColor: primaryRed,
          ),
        );
      return;
    }

    _idempotencyKey ??= const Uuid().v4();

    final String trimmedAddress = _addressController.text.trim();
    final String locationDetail = _selectedOrderType == 'Delivery'
        ? trimmedAddress
        : 'CHOORLUK. Counter Pickup, Peshawar';
    final String combinedNote = widget.specialInstructions.trim();

    setState(() {
      _isPlacingOrder = true;
    });

    try {
      final result = await OrderApiService.placeOrder(
        orderType: _apiOrderType,
        uiOrderType: _selectedOrderType,
        customerName: _nameController.text.trim(),
        phone: fullPhoneNumber,
        address: _selectedOrderType == 'Delivery' ? trimmedAddress : null,
        note: combinedNote.isNotEmpty ? combinedNote : null,
        idempotencyKey: _idempotencyKey!,
        items: widget.items,
        restaurantName:
        _isMultiRestaurant ? '${widget.restaurantCount} restaurants' : null,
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
            orderType: _selectedOrderType,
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
      debugPrint('=== ORDER TIMED OUT ===');
      if (!mounted) return;

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Text(
              'Request timed out (15s). Tap Retry safely.',
            ),
            backgroundColor: primaryRed,
            duration: const Duration(seconds: 6),
            action: SnackBarAction(
              label: 'RETRY',
              textColor: Colors.white,
              onPressed: _submitOrder,
            ),
          ),
        );
    } catch (e) {
      debugPrint('=== ORDER FAILED === $e');
      if (!mounted) return;

      final errorText = e.toString().replaceFirst('Exception: ', '');
      if (errorText.startsWith('422:')) {
        // Re-check live availability/pricing after a validation error
        _refreshCheckoutQuote();
      }

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              errorText.replaceFirst('422: ', ''),
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
            ),
            backgroundColor: primaryRed,
            duration: const Duration(seconds: 10),
            action: SnackBarAction(
              label: 'RETRY',
              textColor: Colors.white,
              onPressed: _submitOrder,
            ),
          ),
        );
    } finally {
      if (mounted) {
        setState(() {
          _isPlacingOrder = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final formattedSubtotal = _formatPrice(_subtotal);
    final formattedTotal = _formatPrice(_total);
    final itemLabel =
    widget.itemCount == 1 ? '1 item' : '${widget.itemCount} items';
    final restaurantLabel =
    _isMultiRestaurant ? ' · ${widget.restaurantCount} restaurants' : '';
    final quoteErrors = _liveCheckoutQuote?.errors ?? const <String>[];

    return Scaffold(
      backgroundColor: bgCream,
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.05),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.arrow_back_ios_new,
                          size: 16,
                          color: darkCharcoal,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    const Text(
                      'Review & place order',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: darkCharcoal,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$itemLabel$restaurantLabel · $_selectedOrderType',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey.shade700,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (_isMultiRestaurant) ...[
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF3EBDD),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: const Color(0xFFDCC9AE),
                            ),
                          ),
                          child: Text(
                            'Arrives in ${widget.restaurantCount} deliveries. Pay cash to each rider separately.',
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.grey.shade800,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                      Divider(color: Colors.grey.shade200, height: 24),
                      Text(
                        'ORDER TYPE',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: Colors.grey.shade600,
                          letterSpacing: 0.6,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _buildOrderTypeCard(
                              label: 'Pickup',
                              icon: Icons.shopping_basket_outlined,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildOrderTypeCard(
                              label: 'Delivery',
                              icon: Icons.local_shipping_outlined,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      if (_selectedOrderType == 'Delivery') ...[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Delivery address',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: Colors.grey.shade700,
                              ),
                            ),
                            GestureDetector(
                              onTap: _openLocationPicker,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: primaryRed.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.location_on,
                                      size: 16,
                                      color: primaryRed,
                                    ),
                                    SizedBox(width: 4),
                                    Text(
                                      'Select on Map',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: primaryRed,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _buildTextField(
                          controller: _addressController,
                          hint: 'House, street, area (or tap Select on Map)',
                          maxLines: 3,
                          onChanged: (_) => _invalidateIdempotencyKey(),
                          validator: (value) {
                            if (_selectedOrderType == 'Delivery' &&
                                (value == null || value.trim().isEmpty)) {
                              return 'Please enter or select your delivery address';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 22),
                      ],
                      Text(
                        'Contact details',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey.shade700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _buildTextField(
                        controller: _nameController,
                        hint: 'Full name',
                        onChanged: (_) => _invalidateIdempotencyKey(),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Enter your full name';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 10),
                      _buildPakistanPhoneField(),
                      const SizedBox(height: 24),
                      if (_quoteError != null) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          margin: const EdgeInsets.only(bottom: 16),
                          decoration: BoxDecoration(
                            color: primaryRed.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: primaryRed.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.error_outline,
                                color: primaryRed,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _quoteError!,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: darkCharcoal,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: _refreshCheckoutQuote,
                                child: const Text(
                                  'Retry',
                                  style: TextStyle(
                                    color: primaryRed,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ] else if (_liveCheckoutQuote != null &&
                          !_liveCheckoutQuote!.ok &&
                          quoteErrors.isNotEmpty) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          margin: const EdgeInsets.only(bottom: 16),
                          decoration: BoxDecoration(
                            color: primaryRed.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: primaryRed.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (final err in quoteErrors)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Text(
                                    '• $err',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: primaryRed,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Subtotal',
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.grey.shade700,
                            ),
                          ),
                          Text(
                            '$_currency $formattedSubtotal',
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.grey.shade700,
                            ),
                          ),
                        ],
                      ),
                      if (_selectedOrderType == 'Delivery' ||
                          _deliveryFee > 0) ...[
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              _isMultiRestaurant
                                  ? 'Delivery fees'
                                  : 'Delivery fee',
                              style: TextStyle(
                                fontSize: 14,
                                color: Colors.grey.shade700,
                              ),
                            ),
                            Text(
                              '$_currency ${_formatPrice(_deliveryFee)}',
                              style: TextStyle(
                                fontSize: 14,
                                color: Colors.grey.shade700,
                              ),
                            ),
                          ],
                        ),
                      ],
                      Divider(color: Colors.grey.shade200, height: 24),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Total',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              color: darkCharcoal,
                            ),
                          ),
                          _isLoadingQuote
                              ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: primaryRed,
                            ),
                          )
                              : Text(
                            '$_currency $formattedTotal',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              color: darkCharcoal,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF3EBDD),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: const Color(0xFFDCC9AE),
                            width: 1,
                          ),
                        ),
                        child: Text(
                          _selectedOrderType == 'Pickup'
                              ? 'Pay with cash when you pick up your order. Online card payment is coming soon.'
                              : 'Pay with cash when your order arrives. Online card payment is coming soon.',
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.45,
                            color: Colors.grey.shade800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: Colors.grey.shade200)),
                ),
                child: SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryRed,
                      disabledBackgroundColor:
                      primaryRed.withValues(alpha: 0.45),
                      foregroundColor: Colors.white,
                      disabledForegroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: _canPlaceOrder ? _submitOrder : null,
                    child: _isPlacingOrder
                        ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                        : Text(
                      'Place order — $_currency $formattedTotal',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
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

  Widget _buildPakistanPhoneField() {
    return TextFormField(
      controller: _phoneController,
      keyboardType: TextInputType.number,
      maxLength: 10,
      onChanged: (_) => _invalidateIdempotencyKey(),
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(10),
        TextInputFormatter.withFunction((oldValue, newValue) {
          if (newValue.text.startsWith('0')) {
            final stripped = newValue.text.replaceFirst(RegExp(r'^0+'), '');
            return TextEditingValue(
              text: stripped,
              selection: TextSelection.collapsed(offset: stripped.length),
            );
          }
          return newValue;
        }),
      ],
      validator: _validatePakistanPhone,
      decoration: InputDecoration(
        counterText: '',
        hintText: '300 1234567',
        hintStyle: TextStyle(color: Colors.grey.shade500, fontSize: 14),
        filled: true,
        fillColor: Colors.white,
        contentPadding:
        const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        prefixIcon: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('🇵🇰', style: TextStyle(fontSize: 18)),
              const SizedBox(width: 6),
              const Text(
                '+92',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  color: darkCharcoal,
                ),
              ),
              const SizedBox(width: 10),
              Container(
                height: 22,
                width: 1,
                color: Colors.grey.shade300,
              ),
            ],
          ),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.grey.shade200),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.grey.shade200),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: primaryRed, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: primaryRed, width: 1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: primaryRed, width: 1.5),
        ),
      ),
    );
  }

  Widget _buildOrderTypeCard({
    required String label,
    required IconData icon,
  }) {
    final bool isSelected = _selectedOrderType == label;

    return GestureDetector(
      onTap: () {
        if (_selectedOrderType != label) {
          _invalidateIdempotencyKey();
          setState(() => _selectedOrderType = label);
          _refreshCheckoutQuote();
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: isSelected ? primaryRed.withValues(alpha: 0.1) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? primaryRed : Colors.grey.shade200,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Column(
          children: [
            Icon(
              icon,
              color: isSelected ? primaryRed : Colors.grey.shade700,
              size: 22,
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: darkCharcoal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    TextInputType keyboardType = TextInputType.text,
    int maxLines = 1,
    ValueChanged<String>? onChanged,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      maxLines: maxLines,
      onChanged: onChanged,
      validator: validator,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: Colors.grey.shade500, fontSize: 14),
        filled: true,
        fillColor: Colors.white,
        contentPadding:
        const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.grey.shade200),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.grey.shade200),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: primaryRed, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: primaryRed, width: 1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: primaryRed, width: 1.5),
        ),
      ),
    );
  }
}
