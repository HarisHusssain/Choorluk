import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class SavedOrder {
  final String code;
  final String trackingToken;
  final String restaurantName;
  final String placedAt;
  final int total;
  final String orderType;

  SavedOrder({
    required this.code,
    required this.trackingToken,
    required this.restaurantName,
    required this.placedAt,
    this.total = 0,
    this.orderType = 'Delivery',
  });

  Map<String, dynamic> toJson() => {
    'code': code,
    'tracking_token': trackingToken,
    'restaurant_name': restaurantName,
    'placed_at': placedAt,
    'total': total,
    'order_type': orderType,
  };

  factory SavedOrder.fromJson(Map<String, dynamic> json) => SavedOrder(
    code: json['code']?.toString() ?? '',
    trackingToken: json['tracking_token']?.toString() ?? '',
    restaurantName:
    json['restaurant_name']?.toString().trim().isNotEmpty == true
        ? json['restaurant_name'].toString().trim()
        : 'CHOORLUK.',
    placedAt: json['placed_at']?.toString() ?? '',
    total: (json['total'] as num?)?.toInt() ?? 0,
    orderType: json['order_type']?.toString().trim().isNotEmpty == true
        ? json['order_type'].toString().trim()
        : 'Delivery',
  );
}

class LocalOrdersStorage {
  static const String _storageKey = 'choorluk_saved_orders';
  static const String _activeSessionKey = 'choorluk_active_session_order';

  /// Prepends a newly placed order (avoids duplicate codes if replayed).
  static Future<void> saveOrder(SavedOrder order) async {
    if (order.code.trim().isEmpty) return;

    final prefs = await SharedPreferences.getInstance();
    final List<SavedOrder> existing = await getOrders();

    existing.removeWhere((o) => o.code == order.code);
    existing.insert(0, order);

    final encoded = jsonEncode(existing.map((o) => o.toJson()).toList());
    await prefs.setString(_storageKey, encoded);
  }

  /// Saves the currently active session order so app background/restarts keep it.
  static Future<void> setActiveSessionOrder(SavedOrder? order) async {
    final prefs = await SharedPreferences.getInstance();
    if (order == null || order.code.trim().isEmpty) {
      await prefs.remove(_activeSessionKey);
      return;
    }
    await prefs.setString(_activeSessionKey, jsonEncode(order.toJson()));
  }

  /// Returns the currently active session order, or null if none is active.
  static Future<SavedOrder?> getActiveSessionOrder() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_activeSessionKey);
    if (raw == null || raw.trim().isEmpty) return null;

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final order = SavedOrder.fromJson(Map<String, dynamic>.from(decoded));
      return order.code.trim().isNotEmpty ? order : null;
    } catch (_) {
      return null;
    }
  }

  /// Clears only the active session order (e.g. when order reaches a final state).
  static Future<void> clearActiveSessionOrder() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_activeSessionKey);
  }

  /// Returns all saved orders (newest first).
  static Future<List<SavedOrder>> getOrders() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.trim().isEmpty) return [];

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];

      return decoded
          .whereType()
          .map((item) => SavedOrder.fromJson(Map<String, dynamic>.from(item)))
          .where((order) => order.code.isNotEmpty)
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Removes a single order by code.
  static Future<void> removeOrder(String code) async {
    final prefs = await SharedPreferences.getInstance();
    final List<SavedOrder> existing = await getOrders();
    existing.removeWhere((o) => o.code == code);

    final encoded = jsonEncode(existing.map((o) => o.toJson()).toList());
    await prefs.setString(_storageKey, encoded);
  }

  /// Clears all locally saved orders.
  static Future<void> clearOrders() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_storageKey);
    await prefs.remove(_activeSessionKey);
  }
}