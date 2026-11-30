import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../data/models/location_result.dart';
import '../core/network/api_endpoints.dart';

export '../data/models/location_result.dart';

/// Dedicated external client: app bearer tokens and consultation details are
/// never attached to requests sent to the geocoding provider.
class LocationSearchService {
  LocationSearchService({
    http.Client? client,
    Uri? endpoint,
    this.timeout = const Duration(seconds: 15),
    this.minimumInterval = const Duration(seconds: 1),
  }) : _client = client ?? http.Client(),
       _endpoint = endpoint ?? Uri.parse(ApiEndpoints.locationSearchUrl);

  /// Hosts can replace this instance from runtime configuration with their
  /// own geocoding proxy, without changing form or picker code.
  static LocationSearchService defaultService = LocationSearchService();

  /// Preserves the requested reusable static API.
  static Future<List<LocationResult>> searchLocations(String query) =>
      defaultService.search(query);

  final http.Client _client;
  final Uri _endpoint;
  final Duration timeout;
  final Duration minimumInterval;
  final _cache = <String, List<LocationResult>>{};
  final _pending = <String, Future<List<LocationResult>>>{};
  Future<void>? _queue;
  final _clock = Stopwatch()..start();
  Duration? _lastRequest;
  bool _disposed = false;

  Future<List<LocationResult>> search(String query) {
    final cleaned = query.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (cleaned.length < 3) return Future.value(const []);
    final key = cleaned.toLowerCase();
    if (_cache.containsKey(key)) return Future.value(_cache[key]!);
    if (_pending.containsKey(key)) return _pending[key]!;

    // Requests share one queue, are spaced by at least one second by default,
    // and duplicate searches share a future. The UI only searches on submit.
    final queued = _queue;
    final request = queued == null
        ? _fetch(cleaned)
        : queued.then((_) => _fetch(cleaned));
    final result = request.then(
      (items) {
        _pending.remove(key);
        if (_cache.length >= 50) _cache.remove(_cache.keys.first);
        _cache[key] = items;
        return items;
      },
      onError: (Object error, StackTrace stack) {
        _pending.remove(key);
        Error.throwWithStackTrace(error, stack);
      },
    );
    _pending[key] = result;
    // A failed search must not prevent later searches from using the queue.
    _queue = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<List<LocationResult>> _fetch(String query) async {
    if (_disposed) {
      throw const LocationSearchException('Location search is unavailable.');
    }
    final previous = _lastRequest;
    if (previous != null) {
      final remaining = minimumInterval - (_clock.elapsed - previous);
      if (remaining > Duration.zero) await Future<void>.delayed(remaining);
    }
    if (_disposed) {
      throw const LocationSearchException('Location search is unavailable.');
    }
    _lastRequest = _clock.elapsed;
    final url = _endpoint.replace(
      queryParameters: {
        ..._endpoint.queryParameters,
        'q': query,
        'format': 'json',
        'limit': '5',
        'addressdetails': '1',
        'countrycodes': 'in',
      },
    );
    try {
      final response = await _client
          .get(
            url,
            headers: {
              'User-Agent': 'Professional Puja Experts iOS/1.0',
              'Accept': 'application/json',
            },
          )
          .timeout(timeout);
      if (response.statusCode == 429) {
        throw const LocationSearchException(
          'Location search is busy. Please try again shortly.',
        );
      }
      if (response.statusCode != 200) {
        throw const LocationSearchException(
          'Could not search locations. Please try again.',
        );
      }
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data is! List) {
        throw const FormatException('Invalid location response');
      }
      final results = <LocationResult>[];
      for (final row in data.whereType<Map>()) {
        try {
          results.add(LocationResult.fromJson(Map<String, dynamic>.from(row)));
        } on FormatException {
          // A malformed result must never provide coordinates to the form.
        }
        if (results.length == 5) break;
      }
      return List.unmodifiable(results);
    } on LocationSearchException {
      rethrow;
    } on TimeoutException {
      throw const LocationSearchException(
        'Location search timed out. Please try again.',
      );
    } catch (_) {
      throw const LocationSearchException(
        'Could not search locations. Check your connection and try again.',
      );
    }
  }

  void dispose() {
    _disposed = true;
    _client.close();
    _clock.stop();
  }
}

class LocationSearchException implements Exception {
  const LocationSearchException(this.message);
  final String message;
  @override
  String toString() => message;
}
