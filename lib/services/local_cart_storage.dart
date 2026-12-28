import 'dart:async';
import 'dart:convert';
import 'package:delicious_stop/features/menu_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef SavedCartMap = Map<MenuItem, int>;
typedef SavedNotesMap = Map<String, String>;

class LocalCartStorage {
  static const String _multiCartKey = 'saved_cart_v2_multi';
  static const String _multiNotesKey = 'saved_cart_notes_v2_multi';

  static Future<void> saveCart(
      SavedCartMap cart, {
        SavedNotesMap? notesByItemId,
      }) async {
    final prefs = await SharedPreferences.getInstance();

    final activeEntries = cart.entries.where((e) => e.value > 0).toList();
    if (activeEntries.isEmpty) {
      await prefs.remove(_multiCartKey);
      await prefs.remove(_multiNotesKey);
      return;
    }

    final encodedCart = activeEntries
        .map(
          (entry) => <String, dynamic>{
        'qty': entry.value,
        'item': entry.key.toJson(),
      },
    )
        .toList();
    await prefs.setString(_multiCartKey, jsonEncode(encodedCart));

    if (notesByItemId != null) {
      final activeKeys = activeEntries
          .map((e) => '${e.key.restaurantSlug}__${e.key.id}')
          .toSet();
      final SavedNotesMap cleanedNotes = {};
      for (final entry in notesByItemId.entries) {
        if (activeKeys.contains(entry.key) && entry.value.trim().isNotEmpty) {
          cleanedNotes[entry.key] = entry.value.trim();
        }
      }
      if (cleanedNotes.isEmpty) {
        await prefs.remove(_multiNotesKey);
      } else {
        await prefs.setString(_multiNotesKey, jsonEncode(cleanedNotes));
      }
    }
  }

  static Future<SavedCartMap> restoreCart([
    List<MenuItem> availableMenuItems = const [],
  ]) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_multiCartKey);
    if (raw == null || raw.isEmpty) return {};

    final decoded = jsonDecode(raw);
    if (decoded is! List) return {};

    final Map<String, MenuItem> byKey = {
      for (final item in availableMenuItems)
        '${item.restaurantSlug}__${item.id}': item,
    };

    final SavedCartMap restored = {};
    for (final entry in decoded) {
      if (entry is! Map) continue;
      final qty = (entry['qty'] as num?)?.toInt() ?? 0;
      if (qty <= 0) continue;
      final itemJson = entry['item'];
      if (itemJson is! Map) continue;

      final parsed = MenuItem.fromJson(Map<String, dynamic>.from(itemJson));
      final lookupKey = '${parsed.restaurantSlug}__${parsed.id}';
      final matched = byKey[lookupKey] ?? parsed;
      restored[matched] = qty;
    }
    return restored;
  }

  static Future<SavedNotesMap> restoreNotes() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_multiNotesKey);
    if (raw == null || raw.isEmpty) return {};

    final decoded = jsonDecode(raw);
    if (decoded is! Map) return {};

    final SavedNotesMap restored = {};
    decoded.forEach((key, note) {
      if (note is String && note.trim().isNotEmpty) {
        restored[key.toString()] = note.trim();
      }
    });
    return restored;
  }

  static Future<void> clearCart() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_multiCartKey);
    await prefs.remove(_multiNotesKey);
  }
}
