import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:delicious_stop/config/api_config.dart';
import 'package:delicious_stop/features/menu_response_model.dart';
import 'package:delicious_stop/services/restaurant_api_service.dart';

class MenuApiService {
  static const String baseUrl = ApiConfig.baseUrl;
  static const Duration _requestTimeout = ApiConfig.requestTimeout;
  static const String _cachePrefix = 'cached_menu_json_v1_';
  static const String _versionPrefix = 'cached_menu_version_v1_';

  static String activeRestaurantSlug = '';
  static String activeRestaurantName = '';
  static String activeRestaurantCity = '';
  static bool activeRestaurantIsOpen = true;
  static double? activeRestaurantRatingAvg;
  static int activeRestaurantRatingCount = 0;
  static int activeRestaurantDeliveryFee = 0;
  static String? activeRestaurantCover;

  static void setActiveRestaurant({
    required String slug,
    required String name,
    String city = '',
    bool isOpen = true,
    double? ratingAvg,
    int ratingCount = 0,
    int deliveryFee = 0,
    String? cover,
  }) {
    final cleanSlug = slug.trim();
    final cleanName = name.trim();
    if (cleanSlug.isNotEmpty) {
      activeRestaurantSlug = cleanSlug;
    }
    if (cleanName.isNotEmpty) {
      activeRestaurantName = cleanName;
    }
    if (city.trim().isNotEmpty) {
      activeRestaurantCity = city.trim();
    }
    activeRestaurantIsOpen = isOpen;
    if (ratingAvg != null) {
      activeRestaurantRatingAvg = ratingAvg;
    }
    if (ratingCount > 0) {
      activeRestaurantRatingCount = ratingCount;
    }
    if (deliveryFee > 0) {
      activeRestaurantDeliveryFee = deliveryFee;
    }
    if (cover != null && cover.trim().isNotEmpty) {
      activeRestaurantCover = resolveMediaUrl(cover) ?? cover.trim();
    }
  }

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
    final safeSlug = slug.trim().isNotEmpty ? slug.trim() : 'default';
    return '$_cachePrefix$safeSlug';
  }

  static String _versionKeyForSlug(String slug) {
    final safeSlug = slug.trim().isNotEmpty ? slug.trim() : 'default';
    return '$_versionPrefix$safeSlug';
  }

  static Future<String?> getCachedMenuVersion(String slug) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_versionKeyForSlug(slug));
  }

  static Future<String> resolveAvailableRestaurantSlug({String? city}) async {
    try {
      final queryParams = <String, String>{};
      if (city != null && city.trim().isNotEmpty) {
        queryParams['city'] = city.trim();
      }
      final uri = Uri.parse('$baseUrl/restaurants').replace(
        queryParameters: queryParams.isEmpty ? null : queryParams,
      );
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

            final slug = selected?['slug']?.toString().trim() ?? '';
            final name = selected?['name']?.toString().trim() ?? '';
            if (slug.isNotEmpty) {
              final ratingMap = selected?['rating'] as Map?;
              setActiveRestaurant(
                slug: slug,
                name: name.isNotEmpty ? name : slug,
                city: selected?['city']?.toString() ?? '',
                isOpen: _isTruthyOpen(selected?['is_open']),
                ratingAvg: (ratingMap?['avg'] as num?)?.toDouble(),
                ratingCount: (ratingMap?['count'] as num?)?.toInt() ?? 0,
                deliveryFee: (selected?['delivery_fee'] as num?)?.toInt() ?? 0,
                cover: resolveMediaUrl(
                  (selected?['cover'] ?? selected?['logo'])?.toString(),
                ),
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
      if (targetSlug.isEmpty && allowAutoResolve) {
        targetSlug = await resolveAvailableRestaurantSlug();
      }
      if (targetSlug.isEmpty) {
        throw Exception('No restaurant selected.');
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

        final r = menu.data?.restaurant;
        final loadedName = r?.name?.trim() ?? '';
        setActiveRestaurant(
          slug: targetSlug,
          name: loadedName.isNotEmpty
              ? loadedName
              : (activeRestaurantName.isNotEmpty
              ? activeRestaurantName
              : targetSlug),
          city: r?.city ?? '',
          isOpen: r?.isOpen ?? true,
          ratingAvg: r?.rating?.avg,
          ratingCount: r?.rating?.count ?? 0,
          deliveryFee: r?.deliveryFee ?? 0,
          cover: resolveMediaUrl(
            (r?.cover?.trim().isNotEmpty == true)
                ? r?.cover?.trim()
                : r?.logo?.trim(),
          ),
        );

        debugPrint(
          'MENU LOADED: $activeRestaurantName ($targetSlug) | Version: $previousVersion -> $currentVersion',
        );
        return menu;
      }
    } catch (e) {
      debugPrint('MENU FETCH ERROR ($targetSlug): $e');
    }

    if (targetSlug.isNotEmpty) {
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
    }

    throw Exception('Unable to load menu. Check your internet connection.');
  }
}