import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:puja_experts/services/location_search_service.dart';
import 'package:puja_experts/features/expert_consultation/domain/consultation.dart';
import 'package:puja_experts/features/expert_consultation/presentation/consultation_details_screen.dart';

void main() {
  setUp(() {
    final previous = LocationSearchService.defaultService;
    final service = LocationSearchService(
      client: MockClient(
        (_) async => http.Response(
          '[{"display_name":"Jaipur, Rajasthan, India","lat":"26.9154576","lon":"75.8189817"}]',
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      ),
    );
    LocationSearchService.defaultService = service;
    addTearDown(() {
      LocationSearchService.defaultService = previous;
      service.dispose();
    });
  });
  testWidgets(
    'details form requires a selected birth location and returns its coordinates',
    (tester) async {
      const initial = ConsultationDetails(
        name: 'Guest',
        latitude: 0,
        longitude: 0,
        dateOfBirth: '01/01/2000',
        timeOfBirth: '12:00 AM',
      );
      ConsultationDetails? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await Navigator.of(context)
                      .push<ConsultationDetails>(
                        MaterialPageRoute(
                          builder: (_) => const ConsultationDetailsScreen(
                            expert: PujaExpert(
                              id: 'expert-1',
                              name: 'Professional',
                            ),
                            type: ConsultationType.voice,
                            initialDetails: initial,
                          ),
                        ),
                      );
                },
                child: const Text('Open form'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open form'));
      await tester.pumpAndSettle();

      final name = find.widgetWithText(TextFormField, 'Name');
      final location = find.widgetWithText(TextFormField, 'Birth location');
      expect(find.text('Birth latitude'), findsNothing);
      expect(find.text('Birth longitude'), findsNothing);
      await tester.enterText(name, '   ');
      await tester.pump();
      expect(find.text('Enter your name'), findsNothing);
      expect(tester.state<FormFieldState<String>>(location).errorText, isNull);

      await tester.tap(find.text('Start call'));
      await tester.pumpAndSettle();
      expect(result, isNull);
      expect(find.text('Enter your name'), findsOneWidget);
      expect(find.text('Search and select your birth location'), findsWidgets);

      await tester.ensureVisible(name);
      await tester.enterText(name, ' Guest Devotee ');
      await tester.ensureVisible(location);
      await tester.tap(location);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'City, town or village in India'),
        'Jaipur',
      );
      await tester.tap(find.text('Search'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Jaipur, Rajasthan, India'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start call'));
      await tester.pumpAndSettle();
      expect(result?.name, 'Guest Devotee');
      expect(result?.latitude, 26.9154576);
      expect(result?.longitude, 75.8189817);
      expect(result?.location, 'Jaipur, Rajasthan, India');
      expect(
        result?.chatIntroduction,
        contains('Location: Jaipur, Rajasthan, India'),
      );
      expect(result?.dateOfBirth, '01/01/2000');
      expect(result?.timeOfBirth, '12:00 AM');
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
