import 'dart:async';
import 'dart:convert';
import 'package:delicious_stop/config/api_config.dart';
import 'package:delicious_stop/services/local_orders_storage.dart';
import 'package:delicious_stop/services/menu_api_services.dart';

import 'package:http/http.dart' as http;

typedef OrderItemPayload = Map<String, dynamic>;

class CartQuoteLine {
  final int itemId;
  final String name;
  final int unitPrice;
  final int qty;
  final int lineTotal;
  final String? note;

  const CartQuoteLine({
    required this.itemId,
    required this.name,
    required this.unitPrice,
    required this.qty,
    required this.lineTotal,
    this.note,
  });

  factory CartQuoteLine.fromJson(Map<String, dynamic> json) {
    return CartQuoteLine(
      itemId: (json['item_id'] as num?)?.toInt() ?? 0,
      name: json['name'] as String? ?? 'Item',
      unitPrice: (json['unit_price'] as num?)?.toInt() ?? 0,
      qty: (json['qty'] as num?)?.toInt() ?? 1,
      lineTotal: (json['line_total'] as num?)?.toInt() ?? 0,
      note: json['note'] as String?,
    );
  }
}

class CartQuoteResponse {
  final bool ok;
  final List<String> errors;
  final String currency;
  final List<CartQuoteLine> lines;
  final int subtotal;
  final int deliveryFee;
  final int total;

  const CartQuoteResponse({
    required this.ok,
    required this.errors,
    required this.currency,
    required this.lines,
    required this.subtotal,
    required this.deliveryFee,
    required this.total,
  });

  factory CartQuoteResponse.fromJson(Map<String, dynamic> json) {
    final data = json['data'] as Map<String, dynamic>? ?? {};
    final rawErrors = data['errors'] as List<dynamic>? ?? [];
    if (data['ok'] == true && data['total'] is! num)
      throw const FormatException('Missing quote total');
    final rawLines = data['lines'] as List<dynamic>? ?? [];

    return CartQuoteResponse(
      ok: data['ok'] as bool? ?? false,
      errors: rawErrors.map((e) => e.toString()).toList(),
      currency: data['currency'] as String? ?? '',
      lines:
      rawLines
          .map((e) => CartQuoteLine.fromJson(e as Map<String, dynamic>))
          .toList(),
      subtotal: (data['subtotal'] as num?)?.toInt() ?? 0,
      deliveryFee: (data['delivery_fee'] as num?)?.toInt() ?? 0,
      total: (data['total'] as num?)?.toInt() ?? 0,
    );
  }
}

class PlaceOrderResponse {
  final String code;
  final String trackingToken;
  final String status;
  final String statusLabel;
  final int total;
  final bool replayed;

  PlaceOrderResponse({
    required this.code,
    required this.trackingToken,
    required this.status,
    required this.statusLabel,
    required this.total,
    required this.replayed,
  });

  factory PlaceOrderResponse.fromJson(Map<String, dynamic> json) {
    final data = json['data'] as Map<String, dynamic>;
    return PlaceOrderResponse(
      code: data['code'] as String,
      trackingToken: data['tracking_token'] as String,
      status: data['status'] as String? ?? 'placed',
      statusLabel: data['status_label'] as String? ?? 'Sent to restaurant',
      total: (data['total'] as num).toInt(),
      replayed: data['replayed'] as bool? ?? false,
    );
  }
}

class OrderEditInfo {
  final String state; // pending | applied | rejected
  final String? message;
  final int? total;
  final String? at;

  const OrderEditInfo({required this.state, this.message, this.total, this.at});

  bool get isPending => state.trim().toLowerCase() == 'pending';
  bool get isRejected => state.trim().toLowerCase() == 'rejected';
  bool get isApplied => state.trim().toLowerCase() == 'applied';

  factory OrderEditInfo.fromJson(Map<String, dynamic> json) {
    return OrderEditInfo(
      state: (json['state'] ?? '').toString(),
      message: json['message'] as String?,
      total: (json['total'] as num?)?.toInt(),
      at: json['at'] as String?,
    );
  }
}

class OrderTimelineEntry {
  final String status;
  final String label;
  final String? note;
  final String? at;

  const OrderTimelineEntry({
    required this.status,
    required this.label,
    this.note,
    this.at,
  });

  factory OrderTimelineEntry.fromJson(Map<String, dynamic> json) {
    return OrderTimelineEntry(
      status: json['status'] as String? ?? '',
      label: json['label'] as String? ?? '',
      note: json['note'] as String?,
      at: json['at'] as String?,
    );
  }
}

class TrackedOrderItem {
  final String? thumb;
  final int itemId;
  final String name;
  final int qty;
  final int unitPrice;
  final int lineTotal;
  final String? note;

  const TrackedOrderItem({
    this.thumb,
    this.itemId = 0,
    required this.name,
    required this.qty,
    required this.unitPrice,
    required this.lineTotal,
    this.note,
  });

  factory TrackedOrderItem.fromJson(Map<String, dynamic> json) {
    final parsedId =
    json.containsKey('item_id')
        ? json['item_id']
        : json['menu_item_id'] ?? json['id'];
    return TrackedOrderItem(
      thumb: json["thumb"] as String?,
      itemId:
      parsedId is num
          ? parsedId.toInt()
          : (int.tryParse('${parsedId ?? ''}') ?? 0),
      name: json['name'] as String? ?? 'Item',
      qty: (json['qty'] as num?)?.toInt() ?? 1,
      unitPrice: (json['unit_price'] as num?)?.toInt() ?? 0,
      lineTotal: (json['line_total'] as num?)?.toInt() ?? 0,
      note: json['note'] as String?,
    );
  }
}

class OrderTrackingResponse {
  final double? riderLat;
  final double? riderLng;
  final String code;
  final String status;
  final String statusLabel;
  final bool isFinal;
  final String? cancelReason;
  final String type;
  final String? customerName;
  final String? address;
  final List<TrackedOrderItem> items;
  final int subtotal;
  final int deliveryFee;
  final int total;
  final String currency;
  final String? riderName;
  final String? riderPhone;
  final String? restaurantLogo;
  final String? paymentMethod;
  final String? paymentStatus;
  final int? payToRider;
  final bool hasSubtotal;
  final bool hasDeliveryFee;
  final String? riderLocationTime;
  final String? restaurantName;
  final String? restaurantSlug;
  final String? restaurantPhone;
  final List<OrderTimelineEntry> timeline;
  final String? placedAt;
  final bool canReview;
  final Map<String, dynamic>? review;
  final bool canEdit;
  final String? editReason;
  final OrderEditInfo? edit;
  final int? prepMinutes;
  final String? readyBy;
  final String? checkoutCode;

  OrderTrackingResponse({
    this.riderLat,
    this.riderLng,
    required this.code,
    required this.status,
    required this.statusLabel,
    required this.isFinal,
    this.cancelReason,
    required this.type,
    this.customerName,
    this.address,
    this.items = const [],
    this.subtotal = 0,
    this.deliveryFee = 0,
    required this.total,
    this.currency = 'PKR',
    this.riderName,
    this.riderPhone,
    this.restaurantLogo,
    this.paymentMethod,
    this.paymentStatus,
    this.payToRider,
    this.hasSubtotal = true,
    this.hasDeliveryFee = true,
    this.riderLocationTime,
    this.restaurantName,
    this.restaurantSlug,
    this.restaurantPhone,
    this.timeline = const [],
    this.placedAt,
    this.canReview = false,
    this.review,
    this.canEdit = false,
    this.editReason,
    this.edit,
    this.prepMinutes,
    this.readyBy,
    this.checkoutCode,
  });

  factory OrderTrackingResponse.fromJson(Map<String, dynamic> json) {
    final data = json['data'] as Map<String, dynamic>;
    final restaurant = data['restaurant'] as Map<String, dynamic>?;
    final payment = data['payment'] as Map<String, dynamic>?;
    final rider = data['rider'] as Map<String, dynamic>?;
    final riderLoc = rider?['location'] as Map<String, dynamic>?;
    final location = data['location'] as Map<String, dynamic>?;
    final rawItems = data['items'] as List<dynamic>? ?? [];
    final rawTimeline = data['timeline'] as List<dynamic>? ?? [];

    double? coordinate(Object? raw, int limit) {
      final result = double.tryParse(raw?.toString() ?? '');
      return result != null && result.isFinite && result.abs() <= limit
          ? result
          : null;
    }

    final updated = DateTime.tryParse(
      riderLoc?['updated_at']?.toString() ?? '',
    );
    final valid =
        data['status'] == 'out_for_delivery' &&
            (updated == null ||
                DateTime.now().difference(updated) <= const Duration(minutes: 15));
    final parsedRiderLat =
    valid
        ? coordinate(
      riderLoc?['lat'] ?? rider?['lat'] ?? location?['lat'],
      90,
    )
        : null;
    final parsedRiderLng =
    valid
        ? coordinate(
      riderLoc?['lng'] ?? rider?['lng'] ?? location?['lng'],
      180,
    )
        : null;

    return OrderTrackingResponse(
      riderLat: parsedRiderLat,
      riderLng: parsedRiderLng,
      code: data['code'] as String? ?? '',
      status: data['status'] as String? ?? '',
      statusLabel: data['status_label'] as String? ?? '',
      isFinal: data['is_final'] as bool? ?? false,
      cancelReason: data['cancel_reason'] as String?,
      type: data['type'] as String? ?? '',
      customerName: data['customer_name'] as String?,
      address: data['address'] as String?,
      items:
      rawItems
          .map((e) => TrackedOrderItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      subtotal: (data['subtotal'] as num?)?.toInt() ?? 0,
      deliveryFee: (data['delivery_fee'] as num?)?.toInt() ?? 0,
      total: (data['total'] as num?)?.toInt() ?? 0,
      currency: (data['currency'] ?? restaurant?['currency']) as String? ?? '',
      riderName: rider?['name'] as String?,
      riderPhone: rider?['phone'] as String?,
      restaurantLogo: restaurant?['logo'] as String?,
      paymentMethod: payment?['method'] as String?,
      paymentStatus: payment?['status'] as String?,
      payToRider: (data['pay_to_rider'] as num?)?.toInt(),
      hasSubtotal: data['subtotal'] is num,
      hasDeliveryFee: data['delivery_fee'] is num,
      riderLocationTime: riderLoc?['updated_at'] as String?,
      restaurantName: restaurant?['name'] as String?,
      restaurantSlug: restaurant?['slug'] as String?,
      restaurantPhone: restaurant?['phone'] as String?,
      timeline:
      rawTimeline
          .map(
            (e) => OrderTimelineEntry.fromJson(e as Map<String, dynamic>),
      )
          .toList(),
      placedAt: data['placed_at'] as String?,
      canReview: data['can_review'] as bool? ?? false,
      review: data['review'] as Map<String, dynamic>?,
      canEdit: data['can_edit'] as bool? ?? false,
      editReason: data['edit_reason'] as String?,
      edit:
      data['edit'] is Map<String, dynamic>
          ? OrderEditInfo.fromJson(data['edit'] as Map<String, dynamic>)
          : null,
      prepMinutes: (data['prep_minutes'] as num?)?.toInt(),
      readyBy: data['ready_by'] as String?,
      checkoutCode: data['checkout_code'] as String?,
    );
  }
}

class OrderApiService {
  static Map<String, List<OrderItemPayload>> groupItemsByRestaurant(
      List<OrderItemPayload> items, {
        String? fallbackSlug,
      }) {
    final defaultSlug =
    (fallbackSlug?.trim().isNotEmpty == true)
        ? fallbackSlug!.trim()
        : MenuApiService.activeRestaurantSlug.trim();

    final Map<String, List<OrderItemPayload>> grouped = {};
    for (final raw in items) {
      final rawSlug = raw['restaurant_slug']?.toString().trim() ?? '';
      final slug = rawSlug.isNotEmpty ? rawSlug : defaultSlug;
      if (slug.isEmpty) continue;

      final itemId = int.tryParse('${raw['item_id'] ?? ''}') ?? 0;
      final qty = int.tryParse('${raw['qty'] ?? ''}') ?? 0;
      if (itemId <= 0 || qty <= 0) continue;

      final sanitizedItem = <String, dynamic>{
        'item_id': itemId,
        'qty': qty,
        if (raw['note'] != null && raw['note'].toString().trim().isNotEmpty)
          'note': raw['note'].toString().trim(),
      };

      grouped.putIfAbsent(slug, () => []).add(sanitizedItem);
    }
    return grouped;
  }

  static Future<CartQuoteResponse> quoteCart({
    http.Client? client,
    required String type,
    required List<OrderItemPayload> items,
    String? restaurantSlug,
    String? locationId,
  }) async {
    final grouped = groupItemsByRestaurant(items, fallbackSlug: restaurantSlug);
    if (grouped.isEmpty) {
      throw Exception('Your cart is empty or missing valid item IDs.');
    }

    if (grouped.length > 1) {
      return quoteCheckout(
        type: type,
        items: items,
        restaurantSlug: restaurantSlug,
        locationId: locationId,
      );
    }

    final singleSlug = grouped.keys.first;
    final sanitizedItems = grouped.values.first;

    final uri = Uri.parse('${ApiConfig.baseUrl}/cart/quote');
    final body = {
      'restaurant': singleSlug,
      'type': type.toLowerCase(),
      'items': sanitizedItems,
    };

    final response = await (client?.post ?? http.post)(
      uri,
      headers: const {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: jsonEncode(body),
    )
        .timeout(ApiConfig.requestTimeout);

    Map<String, dynamic> decoded = {};
    try {
      decoded =
      jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      throw Exception('Something went wrong, please try again');
    }

    if (response.statusCode == 200) {
      return CartQuoteResponse.fromJson(decoded);
    } else if (response.statusCode == 422) {
      throw HubOrderError(decoded['message'] as String? ?? 'Invalid cart');
    } else if (response.statusCode == 429) {
      throw const HubOrderError(
        'Too many requests. Wait a few seconds and retry.',
        retryable: true,
      );
    } else {
      throw Exception('Something went wrong, please try again');
    }
  }

  static Future<CartQuoteResponse> quoteCheckout({
    required String type,
    required List<OrderItemPayload> items,
    String? restaurantSlug,
    String? locationId,
  }) async {
    final grouped = groupItemsByRestaurant(items, fallbackSlug: restaurantSlug);
    if (grouped.isEmpty) {
      throw Exception('Your cart is empty or missing valid item IDs.');
    }

    final cartsPayload =
    grouped.entries
        .take(3)
        .map(
          (entry) => <String, dynamic>{
        'restaurant': entry.key,
        'items': entry.value,
      },
    )
        .toList();

    final uri = Uri.parse('${ApiConfig.baseUrl}/checkouts/quote');
    final body = {'type': type.toLowerCase(), 'carts': cartsPayload};

    final response = await http
        .post(
      uri,
      headers: const {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: jsonEncode(body),
    )
        .timeout(ApiConfig.requestTimeout);

    if (response.statusCode == 404 && grouped.length == 1) {
      return quoteCart(
        type: type,
        items: grouped.values.first,
        restaurantSlug: grouped.keys.first,
        locationId: locationId,
      );
    }

    Map<String, dynamic> decoded = {};
    try {
      decoded =
      jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      throw Exception('Something went wrong, please try again');
    }

    if (response.statusCode == 200) {
      final data = decoded['data'] as Map<String, dynamic>? ?? {};
      if (data.containsKey('parts')) {
        final rawParts = data['parts'] as List<dynamic>? ?? const [];
        final lines = <CartQuoteLine>[];
        String currency = data['currency'] as String? ?? 'PKR';

        for (final rawPart in rawParts) {
          if (rawPart is! Map<String, dynamic>) continue;
          if (rawPart['currency'] is String) {
            currency = rawPart['currency'] as String;
          }
          final rawLines = rawPart['lines'] as List<dynamic>? ?? const [];
          for (final rawLine in rawLines) {
            if (rawLine is Map<String, dynamic>) {
              lines.add(CartQuoteLine.fromJson(rawLine));
            }
          }
        }

        return CartQuoteResponse(
          ok: data['ok'] as bool? ?? false,
          errors:
          (data['errors'] as List<dynamic>? ?? const [])
              .map((e) => e.toString())
              .toList(),
          currency: currency,
          lines: lines,
          subtotal: (data['subtotal'] as num?)?.toInt() ?? 0,
          deliveryFee: (data['delivery_fee'] as num?)?.toInt() ?? 0,
          total: (data['total'] as num?)?.toInt() ?? 0,
        );
      }
      return CartQuoteResponse.fromJson(decoded);
    } else if (response.statusCode == 422) {
      throw Exception(
        decoded['message'] as String? ?? 'Invalid checkout quote',
      );
    } else if (response.statusCode == 429) {
      throw const HubOrderError(
        'Too many requests. Wait a few seconds and retry.',
        retryable: true,
      );
    } else {
      throw Exception('Something went wrong, please try again');
    }
  }

  static Future<PlaceOrderResponse> placeOrder({
    required String orderType,
    required String uiOrderType,
    required String customerName,
    required String phone,
    String? address,
    double? customerLat,
    double? customerLng,
    String? note,
    required String idempotencyKey,
    required List<OrderItemPayload> items,
    String? restaurantSlug,
    String? restaurantName,
  }) async {
    final grouped = groupItemsByRestaurant(items, fallbackSlug: restaurantSlug);
    if (grouped.isEmpty) {
      throw Exception('Your cart is empty or missing valid item IDs.');
    }

    if (grouped.length > 1) {
      return placeCheckout(
        orderType: orderType,
        uiOrderType: uiOrderType,
        customerName: customerName,
        phone: phone,
        address: address,
        customerLat: customerLat,
        customerLng: customerLng,
        note: note,
        idempotencyKey: idempotencyKey,
        groupedItems: grouped,
      );
    }

    final singleSlug = grouped.keys.first;
    final sanitizedItems = grouped.values.first;
    final uri = Uri.parse('${ApiConfig.baseUrl}/orders');

    final Map<String, dynamic> body = {
      'restaurant': singleSlug,
      'type': orderType.toLowerCase(),
      'customer_name': customerName.trim(),
      'phone': phone.trim(),
      'idempotency_key': idempotencyKey,
      'items': sanitizedItems,
    };

    if (address != null && address.trim().isNotEmpty) {
      body['address'] = address.trim();
    }
    if (customerLat != null) {
      body['customer_lat'] = customerLat;
    }
    if (customerLng != null) {
      body['customer_lng'] = customerLng;
    }
    if (note != null && note.trim().isNotEmpty) {
      body['note'] = note.trim();
    }

    final response = await http
        .post(
      uri,
      headers: const {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: jsonEncode(body),
    )
        .timeout(ApiConfig.requestTimeout);

    Map<String, dynamic> decoded = {};
    try {
      decoded =
      jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      throw Exception('Something went wrong, please try again');
    }

    if (response.statusCode == 201 || response.statusCode == 200) {
      final orderResult = PlaceOrderResponse.fromJson(decoded);
      final resolvedName =
      (restaurantName?.trim().isNotEmpty == true)
          ? restaurantName!.trim()
          : (singleSlug == MenuApiService.activeRestaurantSlug &&
          MenuApiService.activeRestaurantName.trim().isNotEmpty
          ? MenuApiService.activeRestaurantName.trim()
          : singleSlug);

      final savedOrder = SavedOrder(
        code: orderResult.code,
        trackingToken: orderResult.trackingToken,
        restaurantName: resolvedName,
        placedAt: DateTime.now().toIso8601String(),
        total: orderResult.total,
        orderType: uiOrderType,
      );

      await LocalOrdersStorage.saveOrder(savedOrder);
      await LocalOrdersStorage.setActiveSessionOrder(savedOrder);
      return orderResult;
    } else if (response.statusCode == 422) {
      final msg = decoded['message'] as String? ?? 'Validation error';
      final errors = decoded['errors'];
      throw Exception('422: $msg${errors ?? ''}');
    } else if (response.statusCode == 429) {
      throw const HubOrderError(
        'Too many requests. Wait a few seconds and retry.',
        retryable: true,
      );
    } else {
      throw Exception('Something went wrong, please try again');
    }
  }

  static Future<PlaceOrderResponse> placeCheckout({
    required String orderType,
    required String uiOrderType,
    required String customerName,
    required String phone,
    String? address,
    double? customerLat,
    double? customerLng,
    String? note,
    required String idempotencyKey,
    required Map<String, List<OrderItemPayload>> groupedItems,
  }) async {
    final carts =
    groupedItems.entries
        .take(3)
        .map((e) => {'restaurant': e.key, 'items': e.value})
        .toList();

    final uri = Uri.parse('${ApiConfig.baseUrl}/checkouts');
    final Map<String, dynamic> body = {
      'type': orderType.toLowerCase(),
      'customer_name': customerName.trim(),
      'phone': phone.trim(),
      'idempotency_key': idempotencyKey,
      'carts': carts,
    };
    if (address != null && address.trim().isNotEmpty) {
      body['address'] = address.trim();
    }
    if (customerLat != null) {
      body['customer_lat'] = customerLat;
    }
    if (customerLng != null) {
      body['customer_lng'] = customerLng;
    }
    if (note != null && note.trim().isNotEmpty) {
      body['note'] = note.trim();
    }

    final response = await http
        .post(
      uri,
      headers: const {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: jsonEncode(body),
    )
        .timeout(ApiConfig.requestTimeout);

    Map<String, dynamic> decoded = {};
    try {
      decoded =
      jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      throw Exception('Something went wrong, please try again');
    }

    if (response.statusCode == 201 || response.statusCode == 200) {
      final data = decoded['data'] as Map<String, dynamic>;
      final res = PlaceOrderResponse(
        code: data['code'] as String,
        trackingToken: data['tracking_token'] as String,
        status: data['status'] as String? ?? 'placed',
        statusLabel: data['status_label'] as String? ?? 'Sent to restaurant',
        total: (data['total'] as num).toInt(),
        replayed: data['replayed'] as bool? ?? false,
      );

      final savedOrder = SavedOrder(
        code: res.code,
        trackingToken: res.trackingToken,
        partTokens: {
          for (final part
          in (data['orders'] as List? ?? const [])
              .whereType<Map<String, dynamic>>())
            if (part['code'] is String && part['tracking_token'] is String)
              part['code'] as String: part['tracking_token'] as String,
        },
        restaurantName: 'Multi-restaurant bill',
        placedAt: DateTime.now().toIso8601String(),
        total: res.total,
        orderType: uiOrderType,
      );
      await LocalOrdersStorage.saveOrder(savedOrder);
      await LocalOrdersStorage.setActiveSessionOrder(savedOrder);
      return res;
    } else if (response.statusCode == 422) {
      final msg = decoded['message'] as String? ?? 'Validation error';
      final errors = decoded['errors'];
      throw Exception('422: $msg${errors ?? ''}');
    } else if (response.statusCode == 429) {
      throw const HubOrderError(
        'Too many requests. Wait a few seconds and retry.',
        retryable: true,
      );
    } else {
      throw Exception(
        decoded['message'] as String? ??
            'Something went wrong, please try again',
      );
    }
  }

  /// Dec 24, 2026 API v1: PUT /orders/{code}/items
  static Future<OrderTrackingResponse> updateOrder({
    http.Client? client,
    required String code,
    required String trackingToken,
    required List<OrderItemPayload> items,
    String? restaurantSlug,
  }) async {
    final primaryCode = code.split(',').first.trim();
    final grouped = groupItemsByRestaurant(items, fallbackSlug: restaurantSlug);
    final sanitizedItems =
    grouped.values.isNotEmpty ? grouped.values.first : items;

    final uri = Uri.parse('${ApiConfig.baseUrl}/orders/$primaryCode/items');
    final Map<String, dynamic> body = {
      'token': trackingToken.trim(),
      'items': sanitizedItems,
    };

    final response = await (client?.put ?? http.put)(
      uri,
      headers: const {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: jsonEncode(body),
    )
        .timeout(ApiConfig.requestTimeout);

    Map<String, dynamic> decoded = {};
    try {
      decoded =
      jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      throw Exception('Something went wrong, please try again');
    }

    if (response.statusCode == 200 || response.statusCode == 202) {
      if (decoded['data'] is Map<String, dynamic>) {
        final data = decoded['data'] as Map<String, dynamic>;
        if (data['code'] != primaryCode)
          throw const FormatException('Order mismatch');
        if (response.statusCode == 202 && data['edit'] == null)
          data['edit'] = {'state': 'pending'};
        return OrderTrackingResponse.fromJson(decoded);
      }
      return fetchOrderTracking(
        client: client,
        code: primaryCode,
        trackingToken: trackingToken,
      );
    } else if (response.statusCode == 404) {
      throw Exception('Order not found (404)');
    } else if (response.statusCode == 409 || response.statusCode == 422) {
      final msg =
          decoded['message'] as String? ??
              'This order can no longer be edited.';
      throw HubOrderError(msg);
    } else if (response.statusCode == 429) {
      throw const HubOrderError(
        'Too many requests. Wait a few seconds and retry.',
        retryable: true,
      );
    } else {
      throw Exception(
        decoded['message'] as String? ?? 'Failed to update order.',
      );
    }
  }

  static Future<OrderTrackingResponse> fetchOrderTracking({
    http.Client? client,
    required String code,
    required String trackingToken,
  }) async {
    final primaryCode = code.split(',').first.trim();
    final uri = Uri.parse(
      '${ApiConfig.baseUrl}/orders/$primaryCode',
    ).replace(queryParameters: {'token': trackingToken});

    final response = await (client?.get ?? http.get)(
      uri,
      headers: const {'Accept': 'application/json'},
    )
        .timeout(ApiConfig.requestTimeout);

    if (response.statusCode == 200) {
      try {
        final decoded =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        return OrderTrackingResponse.fromJson(decoded);
      } catch (_) {
        throw Exception('Something went wrong, please try again');
      }
    } else if (response.statusCode == 404) {
      throw Exception('Order not found or invalid tracking token (404).');
    } else if (response.statusCode == 429) {
      throw Exception('429: Rate limit reached. Retrying shortly.');
    } else {
      throw Exception('Something went wrong, please try again');
    }
  }

  static Future<void> submitOrderReview({
    http.Client? client,
    required String code,
    required String trackingToken,
    required int rating,
    int? foodRating,
    String? comment,
  }) async {
    final primaryCode = code.split(',').first.trim();
    final uri = Uri.parse('${ApiConfig.baseUrl}/orders/$primaryCode/review');
    final Map<String, dynamic> body = {
      'token': trackingToken,
      'rating': rating,
    };
    if (foodRating != null) {
      body['food_rating'] = foodRating;
    }
    if (comment != null && comment.trim().isNotEmpty) {
      body['comment'] = comment.trim();
    }

    final response = await (client?.post ?? http.post)(
      uri,
      headers: const {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: jsonEncode(body),
    )
        .timeout(ApiConfig.requestTimeout);

    if (response.statusCode == 201 ||
        response.statusCode == 200 ||
        response.statusCode == 409) {
      return;
    } else if (response.statusCode == 422) {
      final decoded =
      jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      throw HubOrderError(
        decoded['message'] as String? ?? 'Order cannot be reviewed yet.',
      );
    } else if (response.statusCode == 429) {
      throw const HubOrderError(
        'Too many requests. Wait a few seconds and retry.',
        retryable: true,
      );
    } else {
      throw Exception('Something went wrong, please try again');
    }
  }
}

class HubMenuDish {
  final int id, price;
  final String name;
  final String? thumb;
  const HubMenuDish(this.id, this.name, this.price, this.thumb);
}

class HubOrderMenu {
  final String? logo, currency;
  final Map<int, HubMenuDish> dishes;
  const HubOrderMenu(this.logo, this.currency, this.dishes);
}

class HubOrderError implements Exception {
  final String message;
  final bool retryable;
  final bool notFound;
  const HubOrderError(
      this.message, {
        this.retryable = false,
        this.notFound = false,
      });
  @override
  String toString() => message;
}

const _invalid = HubOrderError(
  'Enter a tracking token, a private ID or a full tracking link.',
);
const _badResponse = HubOrderError(
  'The Hub returned incomplete tracking details. Try again.',
  retryable: true,
);
const _unresolved = HubOrderError(
  'This token could not be matched on this phone. Paste the full private ID (order code and token together) or tracking link.',
  notFound: true,
);
const _offline = HubOrderError(
  'Could not reach the Hub. Check your connection and try again.',
  retryable: true,
);

/// A private, portable ID. Never show the full token in lists or logs.
class PrivateOrderId {
  final String code;
  final String token;
  PrivateOrderId._(this.code, this.token);
  static final _code = RegExp(r'^C[HK]-[A-Z0-9_-]+$');
  static bool isCode(String text) => _code.hasMatch(text.trim().toUpperCase());
  static bool _validToken(String token) =>
      token.isNotEmpty &&
          token.length <= 512 &&
          !RegExp(r'[\s\x00-\x1F\x7F]').hasMatch(token);

  factory PrivateOrderId(String code, String token) {
    if (!isCode(code) || !_validToken(token.trim())) throw _invalid;
    return PrivateOrderId._(code.trim().toUpperCase(), token.trim());
  }
  bool get isBill => code.startsWith('CK-');
  String get portable => '$code:$token';
  String get masked =>
      token.length <= 8 ? '••••' : '••••${token.substring(token.length - 4)}';

  static Iterable<PrivateOrderId> saved(Iterable<SavedOrder> orders) sync* {
    for (final o in orders) {
      if (isCode(o.code) && _validToken(o.trackingToken))
        yield PrivateOrderId(o.code, o.trackingToken);
      for (final part in o.partTokens.entries) {
        if (isCode(part.key) && _validToken(part.value))
          yield PrivateOrderId(part.key, part.value);
      }
    }
  }
}

class TrackedRestaurantOrder {
  final PrivateOrderId id;
  final OrderTrackingResponse order;
  TrackedRestaurantOrder(this.id, this.order);
  bool get isFinal =>
      order.isFinal ||
          const {'completed', 'cancelled', 'rejected'}.contains(order.status);
}

class TrackedBill {
  final PrivateOrderId id;
  final List<TrackedRestaurantOrder> parts;
  final int total;
  final int? payable;
  final bool isFinal;
  final String? placedAt;
  TrackedBill._(
      this.id,
      this.parts,
      this.total,
      this.payable,
      this.isFinal,
      this.placedAt,
      );

  TrackedRestaurantOrder select(String? code) => parts.firstWhere(
        (e) => e.id.code == code,
    orElse:
        () => parts.firstWhere((e) => !e.isFinal, orElse: () => parts.first),
  );

  SavedOrder toSavedOrder() => SavedOrder(
    code: id.code,
    trackingToken: id.token,
    placedAt: placedAt ?? '',
    restaurantName:
    id.isBill
        ? 'Multi-restaurant bill'
        : parts.first.order.restaurantName ?? 'Restaurant',
    total: total,
    orderType: parts.first.order.type,
    isFinal: isFinal,
    partTokens:
    id.isBill
        ? {for (final part in parts) part.id.code: part.id.token}
        : const {},
  );

  factory TrackedBill.fromData(PrivateOrderId id, Map<String, dynamic> data) {
    if (data['code'] != id.code ||
        data['total'] is! num ||
        data['status'] is! String ||
        (data['status'] as String).isEmpty)
      throw _badResponse;
    final parts = <TrackedRestaurantOrder>[];
    if (id.isBill) {
      final rows = data['orders'];
      if (rows is! List || rows.isEmpty || rows.length > 3) throw _badResponse;
      final seen = <String>{};
      for (final row in rows) {
        if (row is! Map<String, dynamic> ||
            row['code'] is! String ||
            row['tracking_token'] is! String ||
            row['status'] is! String ||
            (row['status'] as String).isEmpty ||
            (row['total'] ?? row['pay_to_rider']) is! num) {
          throw _badResponse;
        }
        final child = PrivateOrderId(
          row['code'] as String,
          row['tracking_token'] as String,
        );
        if (child.isBill || !seen.add(child.code)) throw _badResponse;
        final order = OrderTrackingResponse.fromJson({
          'data': {
            ...row,
            'code': child.code,
            'type': row['type'] ?? data['type'],
            'address': row['address'] ?? data['address'],
            'payment': row['payment'] ?? data['payment'],
            'placed_at': row['placed_at'] ?? data['placed_at'],
            'currency': row['currency'] ?? data['currency'],
            'total': row['total'] ?? row['pay_to_rider'],
            'checkout_code': id.code,
          },
        });
        parts.add(TrackedRestaurantOrder(child, order));
      }
    } else {
      parts.add(
        TrackedRestaurantOrder(
          id,
          OrderTrackingResponse.fromJson({'data': data}),
        ),
      );
    }
    final finished =
        parts.every((e) => e.isFinal) ||
            (id.isBill &&
                const {
                  'completed',
                  'partly_completed',
                  'cancelled',
                }.contains(data['status']));
    return TrackedBill._(
      id,
      parts,
      (data['total'] as num).toInt(),
      (data['payable'] as num?)?.toInt(),
      finished,
      data['placed_at'] as String?,
    );
  }
}

/// Both pasted links and codes use ApiConfig. No URL supplied by a user is
/// requested directly. Requests containing credentials do not follow redirects.
class HubOrderTracker {
  final http.Client client;
  HubOrderTracker(this.client);

  // One public menu request per restaurant for thumbnail lookup. The editor
  // refreshes it on open and always uses a new Hub quote before an update.
  final _menus = <String, Future<HubOrderMenu>>{};
  Future<HubOrderMenu> menu(String slug, {bool refresh = false}) {
    if (refresh) _menus.remove(slug);
    return _menus.putIfAbsent(slug, () => _loadMenu(slug));
  }

  Future<HubOrderMenu> _loadMenu(String slug) async {
    final url = Uri.parse(
      '${ApiConfig.baseUrl}/restaurants/${Uri.encodeComponent(slug)}/menu',
    );
    final response = await client
        .get(url, headers: const {'Accept': 'application/json'})
        .timeout(ApiConfig.requestTimeout);
    if (response.statusCode != 200)
      throw const HubOrderError('Menu unavailable. Try again.');
    final data =
    jsonDecode(utf8.decode(response.bodyBytes))['data']
    as Map<String, dynamic>;
    final restaurant = data['restaurant'] as Map<String, dynamic>?;
    if (restaurant?['slug'] != null && restaurant!['slug'] != slug)
      throw _badResponse;
    final dishes = <int, HubMenuDish>{};
    for (final category in (data['categories'] as List).whereType<Map>()) {
      for (final item
      in (category['items'] as List? ?? const []).whereType<Map>()) {
        final id = item['id'], name = item['name'], price = item['price'];
        if (id is! int || id <= 0 || name is! String || price is! num) continue;
        dishes[id] = HubMenuDish(
          id,
          name,
          price.toInt(),
          item['thumb'] as String?,
        );
      }
    }
    return HubOrderMenu(
      restaurant?['logo'] as String?,
      restaurant?['currency'] as String?,
      dishes,
    );
  }

  Future<PrivateOrderId> resolve({
    String code = '',
    String token = '',
    Iterable<SavedOrder> saved = const [],
  }) async {
    code = code.trim();
    token = token.trim();
    if (code.isEmpty && token.isEmpty) throw _invalid;
    final raw = token.isNotEmpty ? token : code;
    if (raw.length > 2048) throw _invalid;

    PrivateOrderId? fromCombined(String value) {
      if (value.contains('://') ||
          RegExp(
            r'^/(?:api/v1/)?(?:track|orders|checkouts)/',
            caseSensitive: false,
          ).hasMatch(value)) {
        try {
          final uri = Uri.parse(value);
          if (uri.hasScheme && !const {'http', 'https'}.contains(uri.scheme))
            throw _invalid;
          final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
          if (segments.length < 2 ||
              !const {
                'track',
                'orders',
                'checkouts',
              }.contains(segments[segments.length - 2].toLowerCase())) {
            throw _invalid;
          }
          final tokens = [
            ...?uri.queryParametersAll['token'],
            ...?uri.queryParametersAll['tracking_token'],
          ];
          if (tokens.length != 1) throw _invalid;
          return PrivateOrderId(segments.last, tokens.single);
        } on FormatException {
          throw _invalid;
        }
      }
      final sep = value.indexOf(RegExp(r'[:|]'));
      if (sep > 0 && PrivateOrderId.isCode(value.substring(0, sep))) {
        return PrivateOrderId(
          value.substring(0, sep),
          value.substring(sep + 1),
        );
      }
      return null;
    }

    final known = PrivateOrderId.saved(saved);
    // Prefer exact saved tokens. Opaque token characters can also occur in links.
    if (code.isEmpty || token.isEmpty) {
      for (final entry in known) {
        if (entry.token == raw) return entry;
      }
    }
    final combined = fromCombined(raw);
    if (combined != null) {
      if (token.isNotEmpty &&
          code.isNotEmpty &&
          code.toUpperCase() != combined.code) {
        throw const HubOrderError(
          'The code does not match the private ID. Clear the code and try again.',
        );
      }
      return combined;
    }
    if (code.isNotEmpty && token.isNotEmpty) return PrivateOrderId(code, token);
    if (PrivateOrderId.isCode(raw)) {
      for (final entry in known) {
        if (entry.code == raw.toUpperCase()) return entry;
      }
      throw const HubOrderError(
        'Enter the private tracking token for this code.',
      );
    }
    if (!PrivateOrderId._validToken(raw)) throw _invalid;
    // Hub v1 cannot match an unfamiliar raw token without a code.
    throw _unresolved;
  }

  Future<TrackedBill> fetch(PrivateOrderId id) async {
    final path = id.isBill ? 'checkouts' : 'orders';
    final data = await _request('$path/${id.code}', id.token);
    try {
      return TrackedBill.fromData(id, data);
    } catch (_) {
      throw _badResponse;
    }
  }

  DateTime? _blockedUntil;
  Duration get retryAfter {
    final wait = _blockedUntil?.difference(DateTime.now()) ?? Duration.zero;
    return wait.isNegative ? Duration.zero : wait;
  }

  Future<Map<String, dynamic>> _request(String path, String token) async {
    const rateLimited = HubOrderError(
      'The Hub is busy. Retrying shortly.',
      retryable: true,
    );
    if (retryAfter > Duration.zero) throw rateLimited;
    final base = ApiConfig.baseUrl.replaceFirst(RegExp(r'/+$'), '');
    final uri = Uri.parse('$base/$path');
    final req =
    http.Request('GET', uri.replace(queryParameters: {'token': token}))
      ..followRedirects = false
      ..headers['Accept'] = 'application/json'
      ..headers['Cache-Control'] = 'no-cache';
    try {
      final response = await client
          .send(req)
          .then(http.Response.fromStream)
          .timeout(ApiConfig.requestTimeout);
      final status = response.statusCode;
      if (status == 429) {
        final seconds =
            int.tryParse(response.headers['retry-after'] ?? '') ?? 12;
        _blockedUntil = DateTime.now().add(
          Duration(seconds: seconds.clamp(5, 3600)),
        );
        throw rateLimited;
      }
      if (status == 404 ||
          status == 405 ||
          status == 401 ||
          status == 403 ||
          status == 422) {
        throw const HubOrderError(
          'Order not found. Check the code and tracking token.',
          notFound: true,
        );
      }
      if (status != 200) {
        throw const HubOrderError(
          'Tracking is temporarily unavailable. Try again shortly.',
          retryable: true,
        );
      }
      final json = jsonDecode(utf8.decode(response.bodyBytes));
      if (json is! Map<String, dynamic> ||
          json['data'] is! Map<String, dynamic>) {
        throw _badResponse;
      }
      return json['data'] as Map<String, dynamic>;
    } on HubOrderError {
      rethrow;
    } on FormatException {
      throw _badResponse;
    } catch (_) {
      // Transport errors may contain the full URL and private token.
      throw _offline;
    }
  }
}
