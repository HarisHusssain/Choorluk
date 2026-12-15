import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:delicious_stop/config/api_config.dart';

/// Replace with your LAN IP or reachable origin during local testing if
/// images are not hosted under https://hub.choorluk.com.
const String _reachableMediaOrigin = 'https://hub.choorluk.com';

String? resolveMediaUrl(String? rawUrl) {
  final trimmed = rawUrl?.trim() ?? '';
  if (trimmed.isEmpty) return null;

  final uri = Uri.tryParse(trimmed);
  if (uri != null && (uri.host == 'localhost' || uri.host == '127.0.0.1')) {
    return trimmed.replaceFirst(
      RegExp(r'^https?://(localhost|127\.0\.0\.1)(:\d+)?'),
      _reachableMediaOrigin,
    );
  }

  return trimmed;
}

class RestaurantRating {
  final double? avg;
  final int count;

  const RestaurantRating({
    this.avg,
    required this.count,
  });

  factory RestaurantRating.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const RestaurantRating(count: 0);
    return RestaurantRating(
      avg: (json['avg'] as num?)?.toDouble(),
      count: (json['count'] as num?)?.toInt() ?? 0,
    );
  }
}

class RestaurantSummary {
  final int id;
  final String slug;
  final String name;
  final String city;
  final String? logo;
  final String? cover;
  final String currency;
  final bool isOpen;
  final bool deliveryEnabled;
  final bool pickupEnabled;
  final int deliveryFee;
  final int minOrder;
  final int? priceLevel;
  final double? distanceKm;
  final RestaurantRating rating;
  final String? description;
  final String? phone;
  final String? address;
  final double? lat;
  final double? lng;

  const RestaurantSummary({
    required this.id,
    required this.slug,
    required this.name,
    required this.city,
    this.logo,
    this.cover,
    required this.currency,
    required this.isOpen,
    required this.deliveryEnabled,
    required this.pickupEnabled,
    required this.deliveryFee,
    required this.minOrder,
    this.priceLevel,
    this.distanceKm,
    required this.rating,
    this.description,
    this.phone,
    this.address,
    this.lat,
    this.lng,
  });

  static bool _parseBool(dynamic value) {
    return value == true || value == 1 || value == '1' || value == 'true';
  }

  factory RestaurantSummary.fromJson(Map<String, dynamic> json) {
    return RestaurantSummary(
      id: (json['id'] as num?)?.toInt() ?? 0,
      slug: json['slug'] as String? ?? '',
      name: json['name'] as String? ?? 'Restaurant',
      city: json['city'] as String? ?? '',
      logo: resolveMediaUrl(json['logo'] as String?),
      cover: resolveMediaUrl(json['cover'] as String?),
      currency: json['currency'] as String? ?? 'PKR',
      isOpen: _parseBool(json['is_open']),
      deliveryEnabled: _parseBool(json['delivery_enabled']),
      pickupEnabled: _parseBool(json['pickup_enabled']),
      deliveryFee: (json['delivery_fee'] as num?)?.toInt() ?? 0,
      minOrder: (json['min_order'] as num?)?.toInt() ?? 0,
      priceLevel: (json['price_level'] as num?)?.toInt(),
      distanceKm: (json['distance_km'] as num?)?.toDouble(),
      rating: RestaurantRating.fromJson(
        json['rating'] as Map<String, dynamic>?,
      ),
      description: json['description'] as String?,
      phone: json['phone'] as String?,
      address: json['address'] as String?,
      lat: (json['lat'] as num?)?.toDouble(),
      lng: (json['lng'] as num?)?.toDouble(),
    );
  }
}

class CuisineChip {
  final String slug;
  final String name;

  const CuisineChip({
    required this.slug,
    required this.name,
  });

  factory CuisineChip.fromJson(Map<String, dynamic> json) {
    return CuisineChip(
      slug: json['slug'] as String? ?? '',
      name: json['name'] as String? ?? '',
    );
  }
}

class CitySummary {
  final String name;
  final int restaurants;

  const CitySummary({
    required this.name,
    required this.restaurants,
  });

  factory CitySummary.fromJson(Map<String, dynamic> json) {
    return CitySummary(
      name: json['name'] as String? ?? '',
      restaurants: (json['restaurants'] as num?)?.toInt() ?? 0,
    );
  }
}

class DishItemCard {
  final int id;
  final String name;
  final String? description;
  final int price;
  final String currency;
  final String? image;
  final bool isDeal;
  final bool popular;
  final bool isAvailable;
  final String? categoryName;
  final String? cuisineSlug;
  final String? cuisineName;
  final Map<String, dynamic>? restaurant;

  const DishItemCard({
    required this.id,
    required this.name,
    this.description,
    required this.price,
    required this.currency,
    this.image,
    required this.isDeal,
    required this.popular,
    required this.isAvailable,
    this.categoryName,
    this.cuisineSlug,
    this.cuisineName,
    this.restaurant,
  });

  factory DishItemCard.fromJson(Map<String, dynamic> json) {
    final category = json['category'] as Map<String, dynamic>?;
    final cuisine = json['cuisine'] as Map<String, dynamic>?;
    return DishItemCard(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name'] as String? ?? 'Dish',
      description: json['description'] as String?,
      price: (json['price'] as num?)?.toInt() ?? 0,
      currency: json['currency'] as String? ?? 'PKR',
      image: resolveMediaUrl(json['image'] as String?),
      isDeal: json['is_deal'] as bool? ?? false,
      popular: json['popular'] as bool? ?? false,
      isAvailable: json['is_available'] as bool? ?? true,
      categoryName: category?['name'] as String?,
      cuisineSlug: cuisine?['slug'] as String?,
      cuisineName: cuisine?['name'] as String?,
      restaurant: json['restaurant'] as Map<String, dynamic>?,
    );
  }
}

class HomeSeeAll {
  final String endpoint;
  final Map<String, dynamic> params;

  const HomeSeeAll({
    required this.endpoint,
    required this.params,
  });

  factory HomeSeeAll.fromJson(Map<String, dynamic> json) {
    return HomeSeeAll(
      endpoint: json['endpoint'] as String? ?? '',
      params: Map<String, dynamic>.from(json['params'] as Map? ?? const {}),
    );
  }
}

class HomeSection {
  final String key;
  final String title;
  final String type; // 'restaurants' or 'items'
  final List<dynamic> items;
  final HomeSeeAll? seeAll;

  const HomeSection({
    required this.key,
    required this.title,
    required this.type,
    required this.items,
    this.seeAll,
  });

  factory HomeSection.fromJson(Map<String, dynamic> json) {
    final type = json['type'] as String? ?? 'restaurants';
    final rawItems = json['items'] as List<dynamic>? ?? const [];

    final parsedItems = type == 'items'
        ? rawItems
        .map((e) => DishItemCard.fromJson(e as Map<String, dynamic>))
        .toList()
        : rawItems
        .map((e) => RestaurantSummary.fromJson(e as Map<String, dynamic>))
        .toList();

    return HomeSection(
      key: json['key'] as String? ?? '',
      title: json['title'] as String? ?? '',
      type: type,
      items: parsedItems,
      seeAll: json['see_all'] is Map
          ? HomeSeeAll.fromJson(json['see_all'] as Map<String, dynamic>)
          : null,
    );
  }
}

class HomeFeedResponse {
  final String? city;
  final List<CuisineChip> cuisines;
  final List<HomeSection> sections;

  const HomeFeedResponse({
    this.city,
    required this.cuisines,
    required this.sections,
  });

  factory HomeFeedResponse.fromJson(Map<String, dynamic> json) {
    final data = json['data'] as Map<String, dynamic>? ?? {};
    final rawCuisines = data['cuisines'] as List<dynamic>? ?? const [];
    final rawSections = data['sections'] as List<dynamic>? ?? const [];

    return HomeFeedResponse(
      city: data['city'] as String?,
      cuisines: rawCuisines
          .map((e) => CuisineChip.fromJson(e as Map<String, dynamic>))
          .toList(),
      sections: rawSections
          .map((e) => HomeSection.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class RestaurantReviewItem {
  final int id;
  final int rating;
  final int? foodRating;
  final String? comment;
  final String name;
  final String source;
  final String at;

  const RestaurantReviewItem({
    required this.id,
    required this.rating,
    this.foodRating,
    this.comment,
    required this.name,
    required this.source,
    required this.at,
  });

  factory RestaurantReviewItem.fromJson(Map<String, dynamic> json) {
    return RestaurantReviewItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      rating: (json['rating'] as num?)?.toInt() ?? 5,
      foodRating: (json['food_rating'] as num?)?.toInt(),
      comment: json['comment'] as String?,
      name: json['name'] as String? ?? 'Customer',
      source: json['source'] as String? ?? 'app',
      at: json['at'] as String? ?? '',
    );
  }
}

class RestaurantReviewsResponse {
  final double? rating;
  final int count;
  final double? foodRating;
  final Map<int, int> stars;
  final List<RestaurantReviewItem> reviews;
  final int page;
  final int lastPage;

  const RestaurantReviewsResponse({
    this.rating,
    required this.count,
    this.foodRating,
    required this.stars,
    required this.reviews,
    required this.page,
    required this.lastPage,
  });

  factory RestaurantReviewsResponse.fromJson(Map<String, dynamic> json) {
    final summary = json['summary'] as Map<String, dynamic>? ?? {};
    final rawStars = summary['stars'] as Map<String, dynamic>? ?? {};
    final meta = json['meta'] as Map<String, dynamic>? ?? {};
    final rawList = json['data'] as List<dynamic>? ?? [];

    return RestaurantReviewsResponse(
      rating: (summary['rating'] as num?)?.toDouble(),
      count: (summary['count'] as num?)?.toInt() ?? 0,
      foodRating: (summary['food_rating'] as num?)?.toDouble(),
      stars: {
        5: (rawStars['5'] as num?)?.toInt() ?? 0,
        4: (rawStars['4'] as num?)?.toInt() ?? 0,
        3: (rawStars['3'] as num?)?.toInt() ?? 0,
        2: (rawStars['2'] as num?)?.toInt() ?? 0,
        1: (rawStars['1'] as num?)?.toInt() ?? 0,
      },
      reviews: rawList
          .map((e) => RestaurantReviewItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      page: (meta['page'] as num?)?.toInt() ?? 1,
      lastPage: (meta['last_page'] as num?)?.toInt() ?? 1,
    );
  }
}

class RestaurantApiService {
  static Future<HomeFeedResponse> fetchHome({
    String? city,
    double? lat,
    double? lng,
  }) async {
    final Map<String, String> queryParams = {};
    if (city != null && city.trim().isNotEmpty) {
      queryParams['city'] = city.trim();
    }
    if (lat != null && lng != null) {
      queryParams['lat'] = lat.toString();
      queryParams['lng'] = lng.toString();
    }

    final uri = Uri.parse('${ApiConfig.baseUrl}/home').replace(
      queryParameters: queryParams.isEmpty ? null : queryParams,
    );

    final response = await http
        .get(uri, headers: {'Accept': 'application/json'})
        .timeout(ApiConfig.requestTimeout);

    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      return HomeFeedResponse.fromJson(decoded);
    } else if (response.statusCode == 429) {
      throw Exception('429: Too many requests. Wait a few seconds and retry.');
    } else {
      throw Exception('Failed to load home feed (${response.statusCode})');
    }
  }

  static Future<List<CitySummary>> fetchCities() async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/cities');
    final response = await http
        .get(uri, headers: {'Accept': 'application/json'})
        .timeout(ApiConfig.requestTimeout);

    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final list = decoded['data'] as List<dynamic>? ?? const [];
      return list
          .map((e) => CitySummary.fromJson(e as Map<String, dynamic>))
          .toList();
    } else if (response.statusCode == 429) {
      throw Exception('429: Too many requests. Wait a few seconds and retry.');
    } else {
      throw Exception('Failed to load cities (${response.statusCode})');
    }
  }

  static Future<List<CuisineChip>> fetchCuisines({String? city}) async {
    final queryParams = <String, String>{};
    if (city != null && city.trim().isNotEmpty) {
      queryParams['city'] = city.trim();
    }

    final uri = Uri.parse('${ApiConfig.baseUrl}/cuisines').replace(
      queryParameters: queryParams.isEmpty ? null : queryParams,
    );

    final response = await http
        .get(uri, headers: {'Accept': 'application/json'})
        .timeout(ApiConfig.requestTimeout);

    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final list = decoded['data'] as List<dynamic>? ?? const [];
      return list
          .map((e) => CuisineChip.fromJson(e as Map<String, dynamic>))
          .toList();
    } else if (response.statusCode == 429) {
      throw Exception('429: Too many requests. Wait a few seconds and retry.');
    } else {
      throw Exception('Failed to load cuisines (${response.statusCode})');
    }
  }

  static Future<List<RestaurantSummary>> fetchRestaurants({
    String? query,
    String? city,
    String? sort,
    String? cuisine,
    int? priceLevel,
    bool openNow = false,
    double? lat,
    double? lng,
    int page = 1,
    int perPage = 20,
  }) async {
    final Map<String, String> queryParams = {
      'page': '$page',
      'per_page': '${perPage.clamp(1, 50)}',
    };
    if (query != null && query.trim().isNotEmpty) {
      queryParams['q'] = query.trim();
    }
    if (city != null && city.trim().isNotEmpty) {
      queryParams['city'] = city.trim();
    }
    if (sort != null && sort.trim().isNotEmpty) {
      queryParams['sort'] = sort.trim();
    }
    if (cuisine != null && cuisine.trim().isNotEmpty) {
      queryParams['cuisine'] = cuisine.trim();
    }
    if (priceLevel != null) {
      queryParams['price_level'] = '$priceLevel';
    }
    if (openNow) {
      queryParams['open_now'] = '1';
    }
    if (lat != null && lng != null) {
      queryParams['lat'] = lat.toString();
      queryParams['lng'] = lng.toString();
    }

    final uri = Uri.parse('${ApiConfig.baseUrl}/restaurants').replace(
      queryParameters: queryParams,
    );

    final response = await http
        .get(uri, headers: {'Accept': 'application/json'})
        .timeout(ApiConfig.requestTimeout);

    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final List<dynamic> list = decoded['data'] as List<dynamic>? ?? [];
      return list
          .map((item) =>
          RestaurantSummary.fromJson(item as Map<String, dynamic>))
          .toList();
    } else if (response.statusCode == 429) {
      throw Exception('429: Too many requests. Wait a few seconds and retry.');
    } else {
      throw Exception('Failed to load restaurants (${response.statusCode})');
    }
  }

  static Future<List<DishItemCard>> fetchItems({
    String? sort,
    String? city,
    String? cuisine,
    String? restaurantSlug,
    String? query,
    int? minPrice,
    int? maxPrice,
    bool popularOnly = false,
    bool openNow = false,
    int page = 1,
    int perPage = 20,
  }) async {
    final Map<String, String> queryParams = {
      'page': '$page',
      'per_page': '${perPage.clamp(1, 50)}',
    };
    if (sort != null && sort.trim().isNotEmpty) {
      queryParams['sort'] = sort.trim();
    }
    if (city != null && city.trim().isNotEmpty) {
      queryParams['city'] = city.trim();
    }
    if (cuisine != null && cuisine.trim().isNotEmpty) {
      queryParams['cuisine'] = cuisine.trim();
    }
    if (restaurantSlug != null && restaurantSlug.trim().isNotEmpty) {
      queryParams['restaurant'] = restaurantSlug.trim();
    }
    if (query != null && query.trim().isNotEmpty) {
      queryParams['q'] = query.trim();
    }
    if (minPrice != null) {
      queryParams['min_price'] = '$minPrice';
    }
    if (maxPrice != null) {
      queryParams['max_price'] = '$maxPrice';
    }
    if (popularOnly) {
      queryParams['popular_only'] = '1';
    }
    if (openNow) {
      queryParams['open_now'] = '1';
    }

    final uri = Uri.parse('${ApiConfig.baseUrl}/items').replace(
      queryParameters: queryParams,
    );

    final response = await http
        .get(uri, headers: {'Accept': 'application/json'})
        .timeout(ApiConfig.requestTimeout);

    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final List<dynamic> list = decoded['data'] as List<dynamic>? ?? [];
      return list
          .map((e) => DishItemCard.fromJson(e as Map<String, dynamic>))
          .toList();
    } else if (response.statusCode == 429) {
      throw Exception('429: Too many requests. Wait a few seconds and retry.');
    } else {
      throw Exception('Failed to load items (${response.statusCode})');
    }
  }

  static dynamic fetchItemDetail(int id) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/items/$id');
    final response = await http
        .get(uri, headers: {'Accept': 'application/json'})
        .timeout(ApiConfig.requestTimeout);

    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final data = decoded['data'] as Map<String, dynamic>? ?? {};
      final related = data['related'] as Map<String, dynamic>? ?? {};

      List<DishItemCard> parseList(String key) {
        final raw = related[key] as List<dynamic>? ?? const [];
        return raw
            .map((e) => DishItemCard.fromJson(e as Map<String, dynamic>))
            .toList();
      }

      return {
        'item': DishItemCard.fromJson(
          data['item'] as Map<String, dynamic>? ?? const {},
        ),
        'same_category': parseList('same_category'),
        'bought_together': parseList('bought_together'),
        'elsewhere': parseList('elsewhere'),
      };
    } else if (response.statusCode == 404) {
      throw Exception('Item not found.');
    } else if (response.statusCode == 429) {
      throw Exception('429: Too many requests. Wait a few seconds and retry.');
    } else {
      throw Exception('Failed to load item details (${response.statusCode})');
    }
  }

  static Future<RestaurantSummary> fetchRestaurantDetails(String slug) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/restaurants/$slug');
    final response = await http
        .get(uri, headers: {'Accept': 'application/json'})
        .timeout(ApiConfig.requestTimeout);

    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      return RestaurantSummary.fromJson(
        decoded['data'] as Map<String, dynamic>,
      );
    } else if (response.statusCode == 404) {
      throw Exception('Restaurant not found.');
    } else if (response.statusCode == 429) {
      throw Exception('429: Too many requests. Wait a few seconds and retry.');
    } else {
      throw Exception('Failed to load restaurant (${response.statusCode})');
    }
  }

  static Future<RestaurantReviewsResponse> fetchRestaurantReviews({
    required String slug,
    int page = 1,
  }) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/restaurants/$slug/reviews')
        .replace(queryParameters: {'page': '$page'});

    final response = await http
        .get(uri, headers: {'Accept': 'application/json'})
        .timeout(ApiConfig.requestTimeout);

    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      return RestaurantReviewsResponse.fromJson(decoded);
    } else if (response.statusCode == 429) {
      throw Exception('429: Too many requests. Wait a few seconds and retry.');
    } else {
      throw Exception('Failed to load reviews (${response.statusCode})');
    }
  }
}