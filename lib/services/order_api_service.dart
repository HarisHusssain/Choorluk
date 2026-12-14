import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:delicious_stop/config/api_config.dart';
import 'package:delicious_stop/services/local_orders_storage.dart';
import 'package:delicious_stop/services/menu_api_services.dart';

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
  final String name;
  final int qty;
  final int unitPrice;
  final int lineTotal;
  final String? note;

  const TrackedOrderItem({
    required this.name,
    required this.qty,
    required this.unitPrice,
    required this.lineTotal,
    this.note,
  });

  factory TrackedOrderItem.fromJson(Map<String, dynamic> json) {
    return TrackedOrderItem(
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
  static Future<CartQuoteResponse> quoteCart({
    required String type, // 'delivery' or 'pickup'
    required List<OrderItemPayload> items,
    String? restaurantSlug,
    String? locationId,
  }) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/cart/quote');
    final body = {
      'restaurant': restaurantSlug ?? MenuApiService.activeRestaurantSlug,
      'type': type.toLowerCase(),
      'items': items,
    };

    final response = await http
        .post(
      uri,
      headers: {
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
    final uri = Uri.parse('${ApiConfig.baseUrl}/checkouts/quote');
    final body = {
      'restaurant': restaurantSlug ?? MenuApiService.activeRestaurantSlug,
      'type': type.toLowerCase(),
      'items': items,
    };

    final response = await http
        .post(
      uri,
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: jsonEncode(body),
    )
        .timeout(ApiConfig.requestTimeout);

    if (response.statusCode == 404) {
      return quoteCart(
        type: type,
        items: items,
        restaurantSlug: restaurantSlug,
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
    required String orderType, // Must be 'delivery' or 'pickup'
    required String uiOrderType,
    required String customerName,
    required String phone,
    String? address,
    String? note,
    required String idempotencyKey,
    required List<OrderItemPayload> items,
    String? restaurantSlug,
  }) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/orders');

    final Map<String, dynamic> body = {
      'restaurant': restaurantSlug ?? MenuApiService.activeRestaurantSlug,
      'type': orderType.toLowerCase(),
      'customer_name': customerName.trim(),
      'phone': phone.trim(),
      'idempotency_key': idempotencyKey,
      'items': items,
    };

    if (address != null && address.trim().isNotEmpty) {
      body['address'] = address.trim();
    }

    if (note != null && note.trim().isNotEmpty) {
      body['note'] = note.trim();
    }

    debugPrint('=== CHOORLUK API REQUEST ===');
    debugPrint('POST $uri');
    debugPrint('BODY: ${jsonEncode(body)}');

    final response = await http
        .post(
      uri,
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: jsonEncode(body),
    )
        .timeout(ApiConfig.requestTimeout);

    debugPrint('=== CHOORLUK API RESPONSE (${response.statusCode}) ===');
    debugPrint('BODY: ${response.body}');

    Map<String, dynamic> decoded = {};
    try {
      decoded = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw Exception('Something went wrong, please try again');
    }

    if (response.statusCode == 201 || response.statusCode == 200) {
      final orderResult = PlaceOrderResponse.fromJson(decoded);

      final savedOrder = SavedOrder(
        code: orderResult.code,
        trackingToken: orderResult.trackingToken,
        restaurantName: MenuApiService.activeRestaurantName,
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

  static Future<OrderTrackingResponse> fetchOrderTracking({
    required String code,
    required String trackingToken,
  }) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/orders/$code').replace(
      queryParameters: {'token': trackingToken},
    );

    final response = await http.get(
      uri,
      headers: {'Accept': 'application/json'},
    ).timeout(ApiConfig.requestTimeout);

    debugPrint('POLL /orders/$code (${response.statusCode}): ${response.body}');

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
    final uri = Uri.parse('${ApiConfig.baseUrl}/orders/$code/review');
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
      headers: {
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