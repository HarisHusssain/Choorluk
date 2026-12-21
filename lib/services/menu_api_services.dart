import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:delicious_stop/config/api_config.dart';
import 'package:delicious_stop/features/menu_response_model.dart';
import 'package:delicious_stop/services/restaurant_api_service.dart';

class _MenuNotFoundException implements Exception {
  final String message;
  const _MenuNotFoundException(this.message);

  @override
  String toString() => message;
}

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
    bool clearMissing = false,
  }) {
    final cleanSlug = slug.trim();
    final cleanName = name.trim();
    final isSwitchingRestaurant =
        cleanSlug.isNotEmpty && cleanSlug != activeRestaurantSlug;
    final shouldReset = isSwitchingRestaurant || clearMissing;

    if (cleanSlug.isNotEmpty) {
      activeRestaurantSlug = cleanSlug;
    }
    if (cleanName.isNotEmpty) {
      activeRestaurantName = cleanName;
    }

    activeRestaurantIsOpen = isOpen;

    final cleanCity = city.trim();
    if (cleanCity.isNotEmpty || shouldReset) {
      activeRestaurantCity = cleanCity;
    }

    if (ratingAvg != null || shouldReset) {
      activeRestaurantRatingAvg = ratingAvg;
    }

    if (ratingCount > 0 || shouldReset) {
      activeRestaurantRatingCount = ratingCount;
    }

    if (deliveryFee > 0 || shouldReset) {
      activeRestaurantDeliveryFee = deliveryFee;
    }

    final cleanCover = cover?.trim() ?? '';
    if (cleanCover.isNotEmpty) {
      activeRestaurantCover = resolveMediaUrl(cleanCover) ?? cleanCover;
    } else if (shouldReset) {
      activeRestaurantCover = null;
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

  static int _parseInt(dynamic value, {int fallback = 0}) {
    if (value is int) return value;
    if (value is num) return value.round();
    if (value is String) {
      return int.tryParse(value.trim()) ??
          double.tryParse(value.trim())?.round() ??
          fallback;
    }
    return fallback;
  }

  static double? _parseNullableDouble(dynamic value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value.trim());
    return null;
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

  static Future<http.Response> _getWithRetry(
      Uri uri, {
        int max429Retries = 2,
      }) async {
    int attempt = 0;
    while (true) {
      attempt++;
      final response = await http
          .get(uri, headers: ApiConfig.jsonHeaders)
          .timeout(_requestTimeout);

      // Choorluk API allows retrying 429 after a short wait
      if (response.statusCode == 429 && attempt <= max429Retries) {
        final retryAfter = int.tryParse(response.headers['retry-after'] ?? '');
        final waitSeconds = (retryAfter ?? (2 * attempt)).clamp(1, 8);
        await Future.delayed(Duration(seconds: waitSeconds));
        continue;
      }

      return response;
    }
  }

  static Future<String> resolveAvailableRestaurantSlug({String? city}) async {
    try {
      final uri = ApiConfig.resolve(
        '/restaurants',
        city != null && city.trim().isNotEmpty ? {'city': city.trim()} : null,
      );
      final response = await _getWithRetry(uri);

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map) {
          final rawData = decoded['data'];
          final restaurants = [];
    if (rawData is List) {
    for (final item in rawData) {
    if (item is Map) {
    restaurants.add(Map<String, dynamic>.from(item));
    }
    }
    }

    if (restaurants.isNotEmpty) {
    Map<String, dynamic> selected = restaurants.first;
    for (final mapItem in restaurants) {
    if (_isTruthyOpen(mapItem['is_open'])) {
    selected = mapItem;
    break;
    }
    }

    final slug = selected['slug']?.toString().trim() ?? '';
    final name = selected['name']?.toString().trim() ?? '';
    if (slug.isNotEmpty) {
    final rawRating = selected['rating'];
    final ratingMap = rawRating is Map
    ? Map<String, dynamic>.from(rawRating)
        : null;

    setActiveRestaurant(
    slug: slug,
    name: name.isNotEmpty ? name : slug,
    city: selected['city']?.toString() ?? '',
    isOpen: _isTruthyOpen(selected['is_open']),
    ratingAvg: _parseNullableDouble(ratingMap?['avg']),
    ratingCount: _parseInt(ratingMap?['count']),
    deliveryFee: _parseInt(selected['delivery_fee']),
    cover: (selected['cover'] ?? selected['logo'])?.toString(),
    clearMissing: true,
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
    final String explicitSlug = (slug != null && slug.trim().isNotEmpty)
        ? slug.trim()
        : '';

    String targetSlug = explicitSlug.isNotEmpty
        ? explicitSlug
        : activeRestaurantSlug;

    String failureMessage =
        'Unable to load menu. Check your internet connection.';

    try {
      if (targetSlug.isEmpty && allowAutoResolve) {
        targetSlug = await resolveAvailableRestaurantSlug();
      }
      if (targetSlug.isEmpty) {
        throw Exception('No restaurant selected.');
      }

      final uri = ApiConfig.resolve('/restaurants/$targetSlug/menu');
      final response = await _getWithRetry(uri);

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is! Map) {
          throw const FormatException('Unexpected menu response format.');
        }

        final menu = MenuResponseModel.fromJson(
          Map<String, dynamic>.from(decoded),
        );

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
        final fallbackName =
        (activeRestaurantSlug == targetSlug &&
            activeRestaurantName.isNotEmpty)
            ? activeRestaurantName
            : targetSlug;

        final coverOrLogo = (r?.cover?.trim().isNotEmpty == true)
            ? r?.cover?.trim()
            : r?.logo?.trim();

        setActiveRestaurant(
          slug: targetSlug,
          name: loadedName.isNotEmpty ? loadedName : fallbackName,
          city: r?.city ?? '',
          isOpen: r?.isOpen ?? true,
          ratingAvg: r?.rating?.avg,
          ratingCount: r?.rating?.count ?? 0,
          deliveryFee: r?.deliveryFee ?? 0,
          cover: coverOrLogo,
          clearMissing: r != null,
        );

        debugPrint(
          'MENU LOADED: $activeRestaurantName ($targetSlug) | Version: $previousVersion -> $currentVersion',
        );
        return menu;
      }

      if (response.statusCode == 404) {
        await prefs.remove(_cacheKeyForSlug(targetSlug));
        await prefs.remove(_versionKeyForSlug(targetSlug));
        throw const _MenuNotFoundException(
          'This restaurant is no longer available.',
        );
      }

      if (response.statusCode == 429) {
        failureMessage =
        'Too many requests. Please wait a few seconds and try again.';
      } else if (response.statusCode >= 500) {
        failureMessage = 'Something went wrong, please try again.';
      } else {
        failureMessage = 'Unable to load menu (${response.statusCode}).';
      }
    } on _MenuNotFoundException {
      rethrow;
    } on TimeoutException {
      failureMessage = 'Request timed out. Please try again.';
      debugPrint('MENU FETCH TIMEOUT ($targetSlug)');
    } on SocketException {
      failureMessage = 'No internet connection. Please try again.';
      debugPrint('MENU FETCH OFFLINE ($targetSlug)');
    } catch (e) {
      debugPrint('MENU FETCH ERROR ($targetSlug): $e');
    }

    // Only fall back to saved cache when offline or the server had a temporary issue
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

    throw Exception(failureMessage);
  }
}
