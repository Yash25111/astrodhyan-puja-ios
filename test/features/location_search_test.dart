import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:puja_experts/services/location_search_service.dart';
import 'package:puja_experts/features/expert_consultation/presentation/location_search_screen.dart';

void main() {
  test(
    'search uses the Indian Nominatim contract and keeps app authentication out of requests',
    () async {
      final service = _service((request) async {
        expect(request.url.host, 'nominatim.openstreetmap.org');
        expect(request.url.queryParameters, {
          'q': 'Jaipur Rajasthan',
          'format': 'json',
          'limit': '5',
          'addressdetails': '1',
          'countrycodes': 'in',
        });
        expect(
          request.headers['User-Agent'],
          contains('Professional Puja Experts'),
        );
        expect(request.headers.containsKey('Authorization'), isFalse);
        return _response([
          {
            'display_name': 'जयपुर, Rajasthan, India',
            'lat': '26.9154576',
            'lon': '75.8189817',
          },
          {'display_name': 'Bad coordinates', 'lat': 'NaN', 'lon': '181'},
        ]);
      });
      final results = await service.search('  Jaipur   Rajasthan  ');
      expect(results.single.displayName, 'जयपुर, Rajasthan, India');
      expect(results.single.latitude, 26.9154576);
      expect(results.single.longitude, 75.8189817);
    },
  );

  test(
    'duplicate searches share a request and completed results are cached',
    () async {
      var requests = 0;
      final response = Completer<http.Response>();
      final service = _service((_) {
        requests++;
        return response.future;
      });
      final first = service.search('Jaipur');
      final duplicate = service.search(' JAIPUR ');
      response.complete(
        _response([
          {'display_name': 'Jaipur, India', 'lat': '26.9', 'lon': '75.8'},
        ]),
      );
      final results = await Future.wait([first, duplicate]);
      expect(requests, 1);
      expect(results.first.single.latitude, results.last.single.latitude);
      await service.search('jaipur');
      expect(requests, 1);
    },
  );

  test(
    'failed searches can be retried and short queries make no request',
    () async {
      var requests = 0;
      final service = _service((_) async {
        requests++;
        return requests == 1 ? http.Response('', 429) : _response([]);
      });
      expect(await service.search('ab'), isEmpty);
      expect(requests, 0);
      await expectLater(
        service.search('Delhi'),
        throwsA(isA<LocationSearchException>()),
      );
      expect(await service.search('Delhi'), isEmpty);
      expect(requests, 2);
    },
  );

  testWidgets(
    'typing waits for explicit search and selecting returns the location with its coordinates',
    (tester) async {
      const result = LocationResult(
        displayName: 'Jaipur, Rajasthan, India',
        latitude: 26.9,
        longitude: 75.8,
      );
      final queries = <String>[];
      final response = Completer<List<LocationResult>>();
      LocationResult? selected;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  selected = await Navigator.of(context).push<LocationResult>(
                    MaterialPageRoute(
                      builder: (_) => LocationSearchScreen(
                        searchLocations: (query) {
                          queries.add(query);
                          return response.future;
                        },
                      ),
                    ),
                  );
                },
                child: const Text('Select location'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Select location'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'Jaipur');
      await tester.pump(const Duration(seconds: 2));
      expect(queries, isEmpty);
      await tester.tap(find.text('Search'));
      await tester.pump();
      expect(queries, ['Jaipur']);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      response.complete([result]);
      await tester.pumpAndSettle();
      expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
      await tester.tap(find.text(result.displayName));
      await tester.pumpAndSettle();
      expect(selected, same(result));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('location search supports retry and empty results', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: LocationSearchScreen(
          searchLocations: (_) async {
            attempts++;
            if (attempts == 1) {
              throw const LocationSearchException('Please try again.');
            }
            return [];
          },
        ),
      ),
    );
    await tester.enterText(find.byType(TextFormField), 'Delhi');
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(find.text('Please try again.'), findsOneWidget);
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(
      find.text('No locations found. Try a nearby town or city.'),
      findsOneWidget,
    );
    expect(attempts, 2);
    expect(tester.takeException(), isNull);
  });
}

LocationSearchService _service(
  Future<http.Response> Function(http.Request) handler,
) {
  final service = LocationSearchService(
    client: MockClient(handler),
    minimumInterval: Duration.zero,
  );
  addTearDown(service.dispose);
  return service;
}

http.Response _response(Object value) => http.Response(
  jsonEncode(value),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);
