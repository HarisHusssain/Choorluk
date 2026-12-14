import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:delicious_stop/config/api_config.dart';
import 'package:delicious_stop/features/menu_response_model.dart';

class MenuApiService {
  static const String baseUrl = ApiConfig.baseUrl;
  static const Duration _requestTimeout = ApiConfig.requestTimeout;
  static const String _cachePrefix = 'cached_menu_json_v1_';
  static const String _versionPrefix = 'cached_menu_version_v1_';

  static String activeRestaurantSlug = 'hilton-restaurant';
  static String activeRestaurantName = 'Hilton Restaurant';

  static bool _isTruthyOpen(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      final lower = value.trim().toLowerCase();
      return lower == 'true' || lower == '1';
    }
    return false;
  }

  static String _cacheKeyForSlug(String slug) {
    final safeSlug =
    slug.trim().isNotEmpty ? slug.trim() : activeRestaurantSlug;
    return '$_cachePrefix$safeSlug';
  }

  static String _versionKeyForSlug(String slug) {
    final safeSlug =
    slug.trim().isNotEmpty ? slug.trim() : activeRestaurantSlug;
    return '$_versionPrefix$safeSlug';
  }

  static Future<String?> getCachedMenuVersion(String slug) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_versionKeyForSlug(slug));
  }

  /// Fetches all restaurants from GET /restaurants and picks the first open one.
  /// Falls back to the first restaurant in the list if none are open, or to
  /// [activeRestaurantSlug] if the request fails.
  static Future<String> resolveAvailableRestaurantSlug() async {
    try {
      final uri = Uri.parse('$baseUrl/restaurants');
      final response = await http
          .get(uri, headers: {'Accept': 'application/json'})
          .timeout(_requestTimeout);

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map) {
          final List<dynamic> restaurants =
              decoded['data'] as List<dynamic>? ?? const [];

          if (restaurants.isNotEmpty) {
            final Map<String, dynamic>? firstMap = restaurants.first is Map
                ? Map<String, dynamic>.from(restaurants.first as Map)
                : null;

            Map<String, dynamic>? selected = firstMap;

            for (final item in restaurants) {
              if (item is Map) {
                final mapItem = Map<String, dynamic>.from(item);
                if (_isTruthyOpen(mapItem['is_open'])) {
                  selected = mapItem;
                  break;
                }
              }
            }

            final slug = selected?['slug']?.toString().trim();
            final name = selected?['name']?.toString().trim();
            if (slug != null && slug.isNotEmpty) {
              activeRestaurantSlug = slug;
              if (name != null && name.isNotEmpty) {
                activeRestaurantName = name;
              }
              debugPrint(
                'ACTIVE RESTAURANT: $activeRestaurantName ($slug) | is_open:${selected?['is_open']}',
              );
              return slug;
            }
          }
        }
      }
    } catch (e) {
      debugPrint('RESTAURANT RESOLVE ERROR: $e');
    }

    return activeRestaurantSlug;
  }

  /// Fetches the menu strictly for [slug] when provided; otherwise uses
  /// [activeRestaurantSlug] (or resolves an open restaurant only when
  /// [allowAutoResolve] is true and no slug was specified).
  static Future<MenuResponseModel> fetchMenu({
    String? slug,
    bool allowAutoResolve = true,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final String explicitSlug =
    (slug != null && slug.trim().isNotEmpty) ? slug.trim() : '';

    String targetSlug =
    explicitSlug.isNotEmpty ? explicitSlug : activeRestaurantSlug;

    try {
      if (explicitSlug.isEmpty && allowAutoResolve) {
        targetSlug = await resolveAvailableRestaurantSlug();
      }

      final uri = Uri.parse('$baseUrl/restaurants/$targetSlug/menu');
      final response = await http
          .get(uri, headers: {'Accept': 'application/json'})
          .timeout(_requestTimeout);

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final menu = MenuResponseModel.fromJson(decoded);

        final returnedSlug = menu.data?.restaurant?.slug?.trim();
        if (returnedSlug != null &&
            returnedSlug.isNotEmpty &&
            returnedSlug != targetSlug) {
          throw Exception(
            'Menu mismatch: expected "$targetSlug", got "$returnedSlug".',
          );
        }

        final previousVersion = prefs.getString(_versionKeyForSlug(targetSlug));
        final currentVersion = menu.data?.menuVersion;

        await prefs.setString(_cacheKeyForSlug(targetSlug), response.body);
        if (currentVersion != null && currentVersion.isNotEmpty) {
          await prefs.setString(_versionKeyForSlug(targetSlug), currentVersion);
        }

        final loadedName = menu.data?.restaurant?.name?.trim();
        if (loadedName != null && loadedName.isNotEmpty) {
          activeRestaurantName = loadedName;
        }
        activeRestaurantSlug = targetSlug;

        debugPrint(
          'MENU LOADED: ${menu.data?.restaurant?.name} ($targetSlug) | Open: ${menu.data?.restaurant?.isOpen} | Version: $previousVersion -> $currentVersion | Categories: ${menu.data?.categories?.length}',
        );
        return menu;
      }
    } catch (e) {
      debugPrint('MENU FETCH ERROR ($targetSlug): $e');
    }

    final cachedBody = prefs.getString(_cacheKeyForSlug(targetSlug));
    if (cachedBody != null && cachedBody.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(cachedBody);
        if (decoded is Map) {
          return MenuResponseModel.fromJson(
            Map<String, dynamic>.from(decoded),
          );
        }
      } catch (e) {
        debugPrint('CACHE DECODE ERROR ($targetSlug): $e');
      }
    }

    throw Exception('Unable to load menu. Check your internet connection.');
  }
}