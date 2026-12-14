import 'dart:async';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:delicious_stop/features/menu_screen.dart';
import 'package:delicious_stop/services/menu_api_services.dart';

typedef SavedCartMap = Map<MenuItem, int>;
typedef SavedNotesMap = Map<String, String>;

class LocalCartStorage {
  static String get _cartKey =>
      'saved_cart_${MenuApiService.activeRestaurantSlug}';

  static String get _notesKey =>
      'saved_cart_notes_${MenuApiService.activeRestaurantSlug}';

  static Future<void> saveCart(
      SavedCartMap cart, {
        SavedNotesMap? notesByItemId,
      }) async {
    final prefs = await SharedPreferences.getInstance();

    if (cart.isEmpty) {
      await prefs.remove(_cartKey);
      await prefs.remove(_notesKey);
      return;
    }

    final Map<String, int> serializedCart = {};
    cart.forEach((item, qty) {
      if (qty > 0) {
        serializedCart[item.id] = qty;
      }
    });
    await prefs.setString(_cartKey, jsonEncode(serializedCart));

    if (notesByItemId != null) {
      final SavedNotesMap cleanedNotes = {};
      for (final entry in notesByItemId.entries) {
        if (serializedCart.containsKey(entry.key) &&
            entry.value.trim().isNotEmpty) {
          cleanedNotes[entry.key] = entry.value.trim();
        }
      }
      if (cleanedNotes.isEmpty) {
        await prefs.remove(_notesKey);
      } else {
        await prefs.setString(_notesKey, jsonEncode(cleanedNotes));
      }
    }
  }

  static Future<SavedCartMap> restoreCart(
      List<MenuItem> availableMenuItems,
      ) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_cartKey);
    if (raw == null || raw.isEmpty) return {};

    final Map<String, dynamic> decoded = jsonDecode(raw);
    final Map<String, MenuItem> byId = {
      for (final item in availableMenuItems) item.id: item,
    };

    final SavedCartMap restored = {};
    decoded.forEach((id, qty) {
      final menuItem = byId[id];
      final count = (qty as num?)?.toInt() ?? 0;
      if (menuItem != null && count > 0) {
        restored[menuItem] = count;
      }
    });
    return restored;
  }

  static Future<SavedNotesMap> restoreNotes() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_notesKey);
    if (raw == null || raw.isEmpty) return {};

    final Map<String, dynamic> decoded = jsonDecode(raw);
    final SavedNotesMap restored = {};
    decoded.forEach((id, note) {
      if (note is String && note.trim().isNotEmpty) {
        restored[id] = note.trim();
      }
    });
    return restored;
  }

  static Future<void> clearCart() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_cartKey);
    await prefs.remove(_notesKey);
  }
}