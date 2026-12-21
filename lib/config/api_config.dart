class ApiConfig {
  ApiConfig._();

  // Main server address (change only here if you ever switch to a test server)
  static const String baseUrl = 'https://hub.choorluk.com/api/v1';
  static const String healthUrl = 'https://hub.choorluk.com/up';

  // Timeouts & live order tracking refresh speed (API recommends 10–15 seconds)
  static const Duration requestTimeout = Duration(seconds: 15);
  static const Duration trackingPollInterval = Duration(seconds: 12);

  // Used by your OpenStreetMap screens so map tiles don't get blocked
  static const String osmUserAgent = 'com.choorluk.delicious_stop';

  // Required headers for Choorluk API calls
  static const Map<String, String> jsonHeaders = {
    'Accept': 'application/json',
  };

  static const Map<String, String> jsonPostHeaders = {
    'Accept': 'application/json',
    'Content-Type': 'application/json',
  };

  // Kept for now so your other files don't show errors.
  // Once we update the other files to support all restaurants, we can remove these.
  static const String restaurantSlug = 'hilton-restaurant';
  static const String restaurantName = 'Hilton Restaurant';

  /// Safely builds a full URL from paths like '/restaurants' or '/api/v1/restaurants'
  /// so '/api/v1' is never added twice.
  static Uri resolve(String path, [Map<String, dynamic>? queryParams]) {
    final baseUri = Uri.parse(baseUrl);
    final apiPrefix = baseUri.path;
    final cleanPath = (path == apiPrefix || path.startsWith('$apiPrefix/'))
        ? path
        : '$apiPrefix${path.startsWith('/') ? path : '/$path'}';

    final cleanParams = <String, String>{};
    queryParams?.forEach((key, value) {
      if (value != null && value.toString().trim().isNotEmpty) {
        cleanParams[key] = value.toString();
      }
    });

    return baseUri.replace(
      path: cleanPath,
      queryParameters: cleanParams.isEmpty ? null : cleanParams,
    );
  }
}
