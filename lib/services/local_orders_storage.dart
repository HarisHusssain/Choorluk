import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class SavedOrder {
  final String code;
  final String trackingToken;
  final String restaurantName;
  final String placedAt;
  final int total;
  final String orderType;

  // Old entries have no final flag. Verify them once when opening the drawer.
  final bool isFinal;
  // Keep each bill in history once, with its restaurant credentials nested.
  final Map<String, String> partTokens;

  SavedOrder({
    required this.code,
    required this.trackingToken,
    required this.restaurantName,
    required this.placedAt,
    this.total = 0,
    this.orderType = 'Delivery',
    this.isFinal = false,
    this.partTokens = const {},
  });

  Map<String, dynamic> toJson() => {
    'code': code,
    'tracking_token': trackingToken,
    'restaurant_name': restaurantName,
    'placed_at': placedAt,
    'total': total,
    'order_type': orderType,
    if (isFinal) 'is_final': true,
    if (partTokens.isNotEmpty) 'part_tokens': partTokens,
  };

  factory SavedOrder.fromJson(Map<String, dynamic> json) {
    String field(String key, [String fallback = '']) {
      final value = json[key]?.toString().trim() ?? '';
      return value.isEmpty ? fallback : value;
    }

    final parts = json['part_tokens'];
    return SavedOrder(
      code: field('code'),
      trackingToken: field('tracking_token'),
      restaurantName: field('restaurant_name', 'CHOORLUK.'),
      placedAt: field('placed_at'),
      total: int.tryParse(field('total')) ?? 0,
      orderType: field('order_type', 'Delivery'),
      isFinal: json['is_final'] == true,
      partTokens:
      parts is Map<String, dynamic>
          ? {
        for (final entry in parts.entries)
          if (entry.value is String) entry.key: entry.value as String,
      }
          : const {},
    );
  }
}

class LocalOrdersStorage {
  static const String _storageKey = 'choorluk_saved_orders';
  static const String _activeSessionKey = 'choorluk_active_session_order';

  // A drawer refresh and a new checkout can finish at the same time.
  static Future<void>? _pending;
  static Future<void> _write(Future<void> Function(SharedPreferences) change) {
    final job = (_pending ?? Future<void>.value()).then((_) async {
      final prefs = await SharedPreferences.getInstance();
      await change(prefs);
    });
    final tail = job.catchError((Object _) {});
    _pending = tail;
    tail.then((_) {
      if (identical(_pending, tail)) _pending = null;
    });
    return job;
  }

  static String _key(String code) => code.trim().toUpperCase();

  static List<SavedOrder> _orders(SharedPreferences prefs) {
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.trim().isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(SavedOrder.fromJson)
          .where((o) => o.code.isNotEmpty)
          .toList();
    } on FormatException {
      return [];
    }
  }

  static SavedOrder? _session(SharedPreferences prefs) {
    final raw = prefs.getString(_activeSessionKey);
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final order = SavedOrder.fromJson(decoded);
      return order.code.isEmpty ? null : order;
    } on FormatException {
      return null;
    }
  }

  static Future<void> _store(
      SharedPreferences prefs,
      List<SavedOrder> orders,
      ) async {
    final ok = await prefs.setString(
      _storageKey,
      jsonEncode(orders.map((o) => o.toJson()).toList()),
    );
    if (!ok) throw StateError('Could not save order history.');
  }

  static Future<void> saveOrder(SavedOrder order) => _write((prefs) async {
    if (order.code.trim().isEmpty) return;
    final existing = _orders(prefs);
    existing.removeWhere((o) => _key(o.code) == _key(order.code));
    existing.insert(0, order);
    await _store(prefs, existing);
  });

  /// Called ONLY after a matching Hub response. Background refreshes never
  /// re-add removed entries, overwrite newer credentials or reorder history.
  static Future<void> recordTracking(
      SavedOrder order, {
        required bool allowInsert,
      }) => _write((prefs) async {
    if (order.code.trim().isEmpty || order.trackingToken.isEmpty) return;
    final existing = _orders(prefs);
    final index = existing.indexWhere((o) => _key(o.code) == _key(order.code));
    final old = index < 0 ? null : existing[index];
    final same = old?.trackingToken == order.trackingToken;
    if (!allowInsert && !same) return;
    if (same && old!.isFinal && !order.isFinal) return;
    final updated = SavedOrder(
      code: order.code,
      trackingToken: order.trackingToken,
      restaurantName: order.restaurantName,
      total: order.total,
      orderType: same ? old!.orderType : order.orderType,
      placedAt:
      order.placedAt.isNotEmpty
          ? order.placedAt
          : same && old!.placedAt.isNotEmpty
          ? old.placedAt
          : DateTime.now().toUtc().toIso8601String(),
      isFinal: order.isFinal,
      partTokens: order.partTokens,
    );
    if (index < 0) {
      existing.insert(0, updated);
    } else {
      existing[index] = updated;
    }
    if (old == null ||
        jsonEncode(old.toJson()) != jsonEncode(updated.toJson())) {
      await _store(prefs, existing);
    }
    if (order.isFinal) {
      final current = _session(prefs);
      if (current != null &&
          _key(current.code) == _key(order.code) &&
          current.trackingToken == order.trackingToken) {
        await prefs.remove(_activeSessionKey);
      }
    }
  });

  static Future<void> setActiveSessionOrder(SavedOrder? order) =>
      _write((prefs) async {
        if (order == null || order.code.trim().isEmpty) {
          await prefs.remove(_activeSessionKey);
          return;
        }
        await prefs.setString(_activeSessionKey, jsonEncode(order.toJson()));
      });

  static Future<SavedOrder?> getActiveSessionOrder() async =>
      _session(await SharedPreferences.getInstance());

  static Future<void> clearActiveSessionOrder() => setActiveSessionOrder(null);

  static Future<List<SavedOrder>> getOrders() async =>
      _orders(await SharedPreferences.getInstance());

  static Future<void> removeOrder(String code) =>
      _removeMatching((o) => _key(o.code) == _key(code));

  /// Forget only the credentials selected on this device. A new order with
  /// the same code and a different token must survive a stale selection.
  static Future<void> forgetOrders(Iterable<SavedOrder> selected) {
    final ids = {for (final o in selected) (_key(o.code), o.trackingToken)};
    return _removeMatching(
          (o) => ids.contains((_key(o.code), o.trackingToken)),
    );
  }

  static Future<void> _removeMatching(bool Function(SavedOrder) matches) =>
      _write((prefs) async {
        final existing = _orders(prefs);
        final count = existing.length;
        existing.removeWhere(matches);
        final session = _session(prefs);
        if (session != null && matches(session)) {
          if (!await prefs.remove(_activeSessionKey)) {
            throw StateError('Could not clear the active order.');
          }
        }
        if (existing.length != count) await _store(prefs, existing);
      });

  static Future<void> clearOrders() => _write((prefs) async {
    await prefs.remove(_storageKey);
    await prefs.remove(_activeSessionKey);
  });
}
