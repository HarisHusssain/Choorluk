import 'dart:async';
import 'dart:convert';

import 'package:delicious_stop/config/api_config.dart';
import 'package:delicious_stop/services/local_orders_storage.dart';
import 'package:delicious_stop/services/order_api_service.dart';
import 'package:http/http.dart' as http;

class TrackingError implements Exception {
  final String message;
  final bool retryable;
  final bool notFound;
  const TrackingError(
      this.message, {
        this.retryable = false,
        this.notFound = false,
      });
  @override
  String toString() => message;
}

const _invalid = TrackingError(
  'Enter a tracking token, a private ID or a full tracking link.',
);
const _badResponse = TrackingError(
  'The Hub returned incomplete tracking details. Try again.',
  retryable: true,
);
const _unresolved = TrackingError(
  'This token could not be matched. Check it or add the order code from your receipt.',
  notFound: true,
);
const _offline = TrackingError(
  'Could not reach the Hub. Check your connection and try again.',
  retryable: true,
);

/// A private, portable ID. Never show the full token in lists or logs.
class TrackingId {
  final String code;
  final String token;
  TrackingId._(this.code, this.token);
  static final _code = RegExp(r'^C[HK]-[A-Z0-9_-]+$');
  static bool isCode(String text) => _code.hasMatch(text.trim().toUpperCase());
  static bool _validToken(String token) =>
      token.isNotEmpty &&
          token.length <= 512 &&
          !RegExp(r'[\s\x00-\x1F\x7F]').hasMatch(token);

  factory TrackingId(String code, String token) {
    if (!isCode(code) || !_validToken(token.trim())) throw _invalid;
    return TrackingId._(code.trim().toUpperCase(), token.trim());
  }
  bool get isBill => code.startsWith('CK-');
  String get portable => '$code:$token';
  String get masked =>
      token.length <= 8 ? '••••' : '••••${token.substring(token.length - 4)}';

  static Iterable<TrackingId> saved(Iterable<SavedOrder> orders) sync* {
    for (final o in orders) {
      if (isCode(o.code) && _validToken(o.trackingToken))
        yield TrackingId(o.code, o.trackingToken);
      for (final part in o.partTokens.entries) {
        if (isCode(part.key) && _validToken(part.value))
          yield TrackingId(part.key, part.value);
      }
    }
  }
}

class TrackedPart {
  final TrackingId id;
  final OrderTrackingResponse order;
  TrackedPart(this.id, this.order);
  bool get isFinal =>
      order.isFinal ||
          const {'completed', 'cancelled', 'rejected'}.contains(order.status);
}

class HubSnapshot {
  final TrackingId id;
  final List<TrackedPart> parts;
  final int total;
  final bool isFinal;
  final String? placedAt;
  HubSnapshot._(this.id, this.parts, this.total, this.isFinal, this.placedAt);

  TrackedPart select(String? code) => parts.firstWhere(
        (e) => e.id.code == code,
    orElse:
        () => parts.firstWhere((e) => !e.isFinal, orElse: () => parts.first),
  );

  SavedOrder toSavedOrder() => SavedOrder(
    code: id.code,
    trackingToken: id.token,
    placedAt: placedAt ?? '',
    restaurantName:
    id.isBill
        ? 'Multi-restaurant bill'
        : parts.first.order.restaurantName ?? 'Restaurant',
    total: total,
    orderType: parts.first.order.type,
    isFinal: isFinal,
    partTokens:
    id.isBill
        ? {for (final part in parts) part.id.code: part.id.token}
        : const {},
  );

  factory HubSnapshot.fromData(TrackingId id, Map<String, dynamic> data) {
    if (data['code'] != id.code ||
        data['total'] is! num ||
        data['status'] is! String ||
        (data['status'] as String).isEmpty)
      throw _badResponse;
    final parts = <TrackedPart>[];
    if (id.isBill) {
      final rows = data['orders'];
      if (rows is! List || rows.isEmpty || rows.length > 3) throw _badResponse;
      final seen = <String>{};
      for (final row in rows) {
        if (row is! Map<String, dynamic> ||
            row['code'] is! String ||
            row['tracking_token'] is! String ||
            row['status'] is! String ||
            (row['status'] as String).isEmpty ||
            (row['total'] ?? row['pay_to_rider']) is! num) {
          throw _badResponse;
        }
        final child = TrackingId(
          row['code'] as String,
          row['tracking_token'] as String,
        );
        if (child.isBill || !seen.add(child.code)) throw _badResponse;
        final order = OrderTrackingResponse.fromJson({
          'data': {
            ...row,
            'code': child.code,
            'type': row['type'] ?? data['type'],
            'currency': row['currency'] ?? data['currency'],
            'total': row['total'] ?? row['pay_to_rider'],
            'checkout_code': id.code,
          },
        });
        parts.add(TrackedPart(child, order));
      }
    } else {
      parts.add(
        TrackedPart(id, OrderTrackingResponse.fromJson({'data': data})),
      );
    }
    final finished =
        parts.every((e) => e.isFinal) ||
            (id.isBill &&
                const {
                  'completed',
                  'partly_completed',
                  'cancelled',
                }.contains(data['status']));
    return HubSnapshot._(
      id,
      parts,
      (data['total'] as num).toInt(),
      finished,
      data['placed_at'] as String?,
    );
  }
}

/// Both pasted links and codes use ApiConfig. No URL supplied by a user is
/// requested directly. Requests containing credentials do not follow redirects.
class HubTracking {
  final http.Client client;
  HubTracking(this.client);

  Future<TrackingId> resolve({
    String code = '',
    String token = '',
    Iterable<SavedOrder> saved = const [],
  }) async {
    code = code.trim();
    token = token.trim();
    if (code.isEmpty && token.isEmpty) throw _invalid;
    final raw = token.isNotEmpty ? token : code;
    if (raw.length > 2048) throw _invalid;

    TrackingId? fromCombined(String value) {
      if (value.contains('://') ||
          RegExp(
            r'^/(?:api/v1/)?(?:track|orders|checkouts)/',
            caseSensitive: false,
          ).hasMatch(value)) {
        try {
          final uri = Uri.parse(value);
          if (uri.hasScheme && !const {'http', 'https'}.contains(uri.scheme))
            throw _invalid;
          final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
          if (segments.length < 2 ||
              !const {
                'track',
                'orders',
                'checkouts',
              }.contains(segments[segments.length - 2].toLowerCase())) {
            throw _invalid;
          }
          final tokens = [
            ...?uri.queryParametersAll['token'],
            ...?uri.queryParametersAll['tracking_token'],
          ];
          if (tokens.length != 1) throw _invalid;
          return TrackingId(segments.last, tokens.single);
        } on FormatException {
          throw _invalid;
        }
      }
      final sep = value.indexOf(RegExp(r'[:|]'));
      if (sep > 0 && TrackingId.isCode(value.substring(0, sep))) {
        return TrackingId(value.substring(0, sep), value.substring(sep + 1));
      }
      return null;
    }

    final known = TrackingId.saved(saved);
    // Prefer exact saved tokens. Opaque token characters can also occur in links.
    if (code.isEmpty || token.isEmpty) {
      for (final entry in known) {
        if (entry.token == raw) return entry;
      }
    }
    final combined = fromCombined(raw);
    if (combined != null) {
      if (token.isNotEmpty &&
          code.isNotEmpty &&
          code.toUpperCase() != combined.code) {
        throw const TrackingError(
          'The code does not match the private ID. Clear the code and try again.',
        );
      }
      return combined;
    }
    if (code.isNotEmpty && token.isNotEmpty) return TrackingId(code, token);
    if (TrackingId.isCode(raw)) {
      for (final entry in known) {
        if (entry.code == raw.toUpperCase()) return entry;
      }
      throw const TrackingError(
        'Enter the private tracking token for this code.',
      );
    }
    if (!TrackingId._validToken(raw)) throw _invalid;
    // This is an extension to Hub v1. Old Hubs can still use CODE:TOKEN.
    final data = await _request('tracking/resolve', raw, resolveOnly: true);
    final resolved = data['code'];
    if (resolved is! String || !TrackingId.isCode(resolved)) throw _unresolved;
    return TrackingId(resolved, raw);
  }

  Future<HubSnapshot> fetch(TrackingId id) async {
    final path = id.isBill ? 'checkouts' : 'orders';
    final data = await _request('$path/${id.code}', id.token);
    try {
      return HubSnapshot.fromData(id, data);
    } catch (_) {
      throw _badResponse;
    }
  }

  DateTime? _blockedUntil;
  Duration get retryAfter {
    final wait = _blockedUntil?.difference(DateTime.now()) ?? Duration.zero;
    return wait.isNegative ? Duration.zero : wait;
  }

  Future<Map<String, dynamic>> _request(
      String path,
      String token, {
        bool resolveOnly = false,
      }) async {
    const rateLimited = TrackingError(
      'The Hub is busy. Retrying shortly.',
      retryable: true,
    );
    if (retryAfter > Duration.zero) throw rateLimited;
    final base = ApiConfig.baseUrl.replaceFirst(RegExp(r'/+$'), '');
    final uri = Uri.parse('$base/$path');
    final req =
    http.Request(
      resolveOnly ? 'POST' : 'GET',
      resolveOnly ? uri : uri.replace(queryParameters: {'token': token}),
    )
      ..followRedirects = false
      ..headers['Accept'] = 'application/json';
    if (resolveOnly) {
      req.headers['Content-Type'] = 'application/json';
      req.body = jsonEncode({'token': token});
    }
    try {
      final response = await client
          .send(req)
          .then(http.Response.fromStream)
          .timeout(ApiConfig.requestTimeout);
      final status = response.statusCode;
      if (status == 429) {
        final seconds =
            int.tryParse(response.headers['retry-after'] ?? '') ?? 12;
        _blockedUntil = DateTime.now().add(
          Duration(seconds: seconds.clamp(5, 3600)),
        );
        throw rateLimited;
      }
      if (status == 404 ||
          status == 405 ||
          status == 401 ||
          status == 403 ||
          status == 422) {
        if (resolveOnly) throw _unresolved;
        throw const TrackingError(
          'Order not found. Check the code and tracking token.',
          notFound: true,
        );
      }
      if (status != 200) {
        if (resolveOnly && status < 500) throw _unresolved;
        throw const TrackingError(
          'Tracking is temporarily unavailable. Try again shortly.',
          retryable: true,
        );
      }
      final json = jsonDecode(utf8.decode(response.bodyBytes));
      if (json is! Map<String, dynamic> ||
          json['data'] is! Map<String, dynamic>) {
        throw resolveOnly ? _unresolved : _badResponse;
      }
      return json['data'] as Map<String, dynamic>;
    } on TrackingError {
      rethrow;
    } on FormatException {
      throw resolveOnly ? _unresolved : _badResponse;
    } catch (_) {
      // Transport errors may contain the full URL and private token.
      throw _offline;
    }
  }
}
