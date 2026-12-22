import 'dart:async';
import 'dart:convert';
import 'package:delicious_stop/config/api_config.dart';
import 'package:delicious_stop/services/local_orders_storage.dart';
import 'package:delicious_stop/services/menu_api_services.dart';
import 'package:flutter/foundation.dart';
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
    final rawLines = data['lines'] as List<dynamic>? ?? [];

    return CartQuoteResponse(
      ok: data['ok'] as bool? ?? false,
      errors: rawErrors.map((e) => e.toString()).toList(),
      currency: data['currency'] as String? ?? 'PKR',
      lines: rawLines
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
      status: data['status'] as String,
      statusLabel: data['status_label'] as String,
      total: (data['total'] as num).toInt(),
      replayed: data['replayed'] as bool? ?? false,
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
  final int itemId;
  final String name;
  final int qty;
  final int unitPrice;
  final int lineTotal;
  final String? note;

  const TrackedOrderItem({
    this.itemId = 0,
    required this.name,
    required this.qty,
    required this.unitPrice,
    required this.lineTotal,
    this.note,
  });

  factory TrackedOrderItem.fromJson(Map<String, dynamic> json) {
    final parsedId = (json['item_id'] ?? json['menu_item_id'] ?? json['id']);
    return TrackedOrderItem(
      itemId: parsedId is num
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
  final String? restaurantName;
  final String? restaurantSlug;
  final String? restaurantPhone;
  final List<OrderTimelineEntry> timeline;
  final String? placedAt;
  final bool canReview;
  final Map<String, dynamic>? review;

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
    this.restaurantName,
    this.restaurantSlug,
    this.restaurantPhone,
    this.timeline = const [],
    this.placedAt,
    this.canReview = false,
    this.review,
  });

  factory OrderTrackingResponse.fromJson(Map<String, dynamic> json) {
    final data = json['data'] as Map<String, dynamic>;
    final restaurant = data['restaurant'] as Map<String, dynamic>?;
    final rider = data['rider'] as Map<String, dynamic>?;
    final riderLoc = rider?['location'] as Map<String, dynamic>?;
    final location = data['location'] as Map<String, dynamic>?;
    final rawItems = data['items'] as List<dynamic>? ?? [];
    final rawTimeline = data['timeline'] as List<dynamic>? ?? [];

    final double? parsedRiderLat =
    ((riderLoc?['lat'] ?? rider?['lat'] ?? location?['lat']) as num?)
        ?.toDouble();
    final double? parsedRiderLng =
    ((riderLoc?['lng'] ?? rider?['lng'] ?? location?['lng']) as num?)
        ?.toDouble();

    return OrderTrackingResponse(
      riderLat: parsedRiderLat,
      riderLng: parsedRiderLng,
      code: data['code'] as String? ?? '',
      status: data['status'] as String? ?? 'placed',
      statusLabel: data['status_label'] as String? ?? 'Sent to restaurant',
      isFinal: data['is_final'] as bool? ?? false,
      cancelReason: data['cancel_reason'] as String?,
      type: data['type'] as String? ?? 'pickup',
      customerName: data['customer_name'] as String?,
      address: data['address'] as String?,
      items: rawItems
          .map((e) => TrackedOrderItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      subtotal: (data['subtotal'] as num?)?.toInt() ?? 0,
      deliveryFee: (data['delivery_fee'] as num?)?.toInt() ?? 0,
      total: (data['total'] as num?)?.toInt() ?? 0,
      currency: data['currency'] as String? ?? 'PKR',
      riderName: rider?['name'] as String?,
      riderPhone: rider?['phone'] as String?,
      restaurantName: restaurant?['name'] as String?,
      restaurantSlug: restaurant?['slug'] as String?,
      restaurantPhone: restaurant?['phone'] as String?,
      timeline: rawTimeline
          .map((e) => OrderTimelineEntry.fromJson(e as Map<String, dynamic>))
          .toList(),
      placedAt: data['placed_at'] as String?,
      canReview: data['can_review'] as bool? ?? false,
      review: data['review'] as Map<String, dynamic>?,
    );
  }
}

class OrderApiService {
  static Map<String, List<OrderItemPayload>> groupItemsByRestaurant(
      List<OrderItemPayload> items, {
        String? fallbackSlug,
      }) {
    final defaultSlug = (fallbackSlug?.trim().isNotEmpty == true)
        ? fallbackSlug!.trim()
        : MenuApiService.activeRestaurantSlug.trim();

    final Map<String, List<OrderItemPayload>> grouped = {};
    for (final raw in items) {
      final rawSlug = raw['restaurant_slug']?.toString().trim() ?? '';
      final slug = rawSlug.isNotEmpty ? rawSlug : defaultSlug;
      if (slug.isEmpty) continue;

      final itemId = (raw['item_id'] as num?)?.toInt() ??
          int.tryParse('${raw['item_id'] ?? ''}') ??
          0;
      final qty = (raw['qty'] as num?)?.toInt() ??
          int.tryParse('${raw['qty'] ?? ''}') ??
          0;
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

    debugPrint('POST $uri -> ${jsonEncode(body)}');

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
      decoded = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw Exception('Something went wrong, please try again');
    }

    if (response.statusCode == 200) {
      return CartQuoteResponse.fromJson(decoded);
    } else if (response.statusCode == 422) {
      final msg = decoded['message'] as String? ?? 'Invalid cart';
      throw Exception(msg);
    } else if (response.statusCode == 429) {
      throw Exception('429: Too many requests. Wait a few seconds and retry.');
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

    final cartsPayload =[];
    int count = 0;
    for (final entry in grouped.entries) {
    if (count >= 3) break;
    cartsPayload.add({
    'restaurant': entry.key,
    'items': entry.value,
    });
    count++;
    }

    final uri = Uri.parse('${ApiConfig.baseUrl}/checkouts/quote');
    final body = {
    'type': type.toLowerCase(),
    'carts': cartsPayload,
    };

    debugPrint('POST $uri -> ${jsonEncode(body)}');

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
    decoded = jsonDecode(response.body) as Map<String, dynamic>;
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
    errors: (data['errors'] as List<dynamic>? ?? const [])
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
    final msg = decoded['message'] as String? ?? 'Invalid checkout quote';
    throw Exception(msg);
    } else if (response.statusCode == 429) {
    throw Exception('429: Too many requests. Wait a few seconds and retry.');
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
      return placeMultiRestaurantOrders(
        orderType: orderType,
        uiOrderType: uiOrderType,
        customerName: customerName,
        phone: phone,
        address: address,
        note: note,
        baseIdempotencyKey: idempotencyKey,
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
    if (note != null && note.trim().isNotEmpty) {
      body['note'] = note.trim();
    }

    debugPrint('POST $uri -> ${jsonEncode(body)}');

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
      decoded = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw Exception('Something went wrong, please try again');
    }

    if (response.statusCode == 201 || response.statusCode == 200) {
      final orderResult = PlaceOrderResponse.fromJson(decoded);
      final resolvedName = (restaurantName?.trim().isNotEmpty == true)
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
      throw Exception('429: Too many requests. Wait a few seconds and retry.');
    } else {
      throw Exception('Something went wrong, please try again');
    }
  }

  static Future<PlaceOrderResponse> placeMultiRestaurantOrders({
    required String orderType,
    required String uiOrderType,
    required String customerName,
    required String phone,
    String? address,
    String? note,
    required String baseIdempotencyKey,
    required Map<String, List<OrderItemPayload>> groupedItems,
  }) async {
    final List<PlaceOrderResponse> responses = [];
    int combinedTotal = 0;

    for (final entry in groupedItems.entries) {
      final slug = entry.key;
      final res = await placeOrder(
        orderType: orderType,
        uiOrderType: uiOrderType,
        customerName: customerName,
        phone: phone,
        address: address,
        note: note,
        idempotencyKey: '${baseIdempotencyKey}_$slug',
        items: entry.value,
        restaurantSlug: slug,
        restaurantName: slug,
      );
      responses.add(res);
      combinedTotal += res.total;
    }

    final first = responses.first;
    final allCodes = responses.map((r) => r.code).join(', ');
    return PlaceOrderResponse(
      code: allCodes,
      trackingToken: first.trackingToken,
      status: first.status,
      statusLabel: first.statusLabel,
      total: combinedTotal,
      replayed: responses.every((r) => r.replayed),
    );
  }

  static Future<OrderTrackingResponse> updateOrder({
    required String code,
    required String trackingToken,
    required List<OrderItemPayload> items,
    String? note,
    String? restaurantSlug,
  }) async {
    final primaryCode = code.split(',').first.trim();
    final grouped = groupItemsByRestaurant(items, fallbackSlug: restaurantSlug);
    final sanitizedItems =
    grouped.values.isNotEmpty ? grouped.values.first : items;

    final uri = Uri.parse('${ApiConfig.baseUrl}/orders/$primaryCode').replace(
      queryParameters: {
        if (trackingToken.trim().isNotEmpty) 'token': trackingToken.trim(),
      },
    );

    final Map<String, dynamic> body = {
      if (trackingToken.trim().isNotEmpty) 'token': trackingToken.trim(),
      'items': sanitizedItems,
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
    };

    debugPrint('PATCH $uri -> ${jsonEncode(body)}');

    final response = await http
        .patch(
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
      decoded = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw Exception('Something went wrong, please try again');
    }

    if (response.statusCode == 200 || response.statusCode == 201) {
      if (decoded['data'] is Map<String, dynamic>) {
        return OrderTrackingResponse.fromJson(decoded);
      }
      return fetchOrderTracking(
        code: primaryCode,
        trackingToken: trackingToken,
      );
    } else if (response.statusCode == 409 || response.statusCode == 422) {
      final msg = decoded['message'] as String? ??
          'This order can no longer be edited.';
      throw Exception('$msg (${response.statusCode})');
    } else if (response.statusCode == 429) {
      throw Exception('429: Too many requests. Wait a few seconds and retry.');
    } else {
      throw Exception(
        decoded['message'] as String? ?? 'Failed to update order.',
      );
    }
  }

  static Future<OrderTrackingResponse> fetchOrderTracking({
    required String code,
    required String trackingToken,
  }) async {
    final primaryCode = code.split(',').first.trim();
    final uri = Uri.parse('${ApiConfig.baseUrl}/orders/$primaryCode').replace(
      queryParameters: {'token': trackingToken},
    );

    final response = await http.get(
      uri,
      headers: const {'Accept': 'application/json'},
    ).timeout(ApiConfig.requestTimeout);

    debugPrint(
      'POLL /orders/$primaryCode (${response.statusCode}): ${response.body}',
    );

    if (response.statusCode == 200) {
      try {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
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

    if (response.statusCode == 201 ||
        response.statusCode == 200 ||
        response.statusCode == 409) {
      return;
    } else if (response.statusCode == 422) {
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      throw Exception(
        decoded['message'] as String? ?? 'Order cannot be reviewed yet.',
      );
    } else if (response.statusCode == 429) {
      throw Exception('429: Too many requests. Wait a few seconds and retry.');
    } else {
      throw Exception('Something went wrong, please try again');
    }
  }
}
