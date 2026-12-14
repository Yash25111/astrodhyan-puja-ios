import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:puja_experts/features/expert_consultation/data/consultation_profile_store.dart';
import 'package:puja_experts/features/expert_consultation/domain/consultation.dart';
import 'package:puja_experts/features/expert_consultation/presentation/consultation_details_screen.dart';
import 'package:puja_experts/services/location_search_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _accountId = 'account-1';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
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
    'first call requires a selected birthplace and saves the validated profile',
    (tester) async {
      ConsultationDetails? result;
      await tester.pumpWidget(_app((details) => result = details));
      await _openForm(tester);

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

      await _fillProfile(tester, ' Guest Devotee ');
      final date = _fieldValue(tester, 'Date of birth');
      final time = _fieldValue(tester, 'Time of birth');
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
      expect(result?.dateOfBirth, date);
      expect(result?.timeOfBirth, time);
      final profiles = await ConsultationProfileStore(_accountId).load();
      expect(profiles.single.requestFields, result?.requestFields);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'adds another profile, starts with an older one, and persists deletions',
    (tester) async {
      const olderProfile = ConsultationDetails(
        name: 'Older Profile',
        dateOfBirth: '01/01/2000',
        timeOfBirth: '09:30',
        location: 'Delhi, India',
        latitude: 28.6139,
        longitude: 77.209,
      );
      const privateProfile = ConsultationDetails(
        name: 'Different Account',
        dateOfBirth: '01/01/2001',
        timeOfBirth: '07:30',
        location: 'Delhi, India',
        latitude: 28.6139,
        longitude: 77.209,
      );
      final store = ConsultationProfileStore(_accountId);
      await store.save([olderProfile]);
      final otherAccount = ConsultationProfileStore('account-2');
      await otherAccount.save([privateProfile]);

      ConsultationDetails? result;
      await tester.pumpWidget(_app((details) => result = details));
      await _openForm(tester);
      expect(find.text('Saved profiles'), findsOneWidget);
      expect(find.text('Older Profile'), findsOneWidget);
      expect(find.text('Different Account'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Add profile'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Add profile'));
      await tester.pumpAndSettle();
      expect(_fieldValue(tester, 'Name'), isEmpty);
      await _fillProfile(tester, 'New Profile');
      await tester.tap(find.text('Save profile'));
      await tester.pumpAndSettle();
      expect(result, isNull);
      expect(find.text('New Profile'), findsOneWidget);
      expect(find.text('Older Profile'), findsOneWidget);

      await tester.tap(find.text('Older Profile'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start call'));
      await tester.pumpAndSettle();
      expect(result?.requestFields, olderProfile.requestFields);

      await _openForm(tester);
      expect(find.text('New Profile'), findsOneWidget);
      await tester.tap(find.byTooltip('Delete profile for New Profile'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('New Profile'), findsOneWidget);

      await _deleteProfile(tester, 'New Profile');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await _openForm(tester);
      expect(find.text('New Profile'), findsNothing);
      expect(find.text('Older Profile'), findsOneWidget);
      await _deleteProfile(tester, 'Older Profile');
      expect(_fieldValue(tester, 'Name'), 'Signed-in Name');
      expect(_fieldValue(tester, 'Birth location'), isEmpty);
      expect(await store.load(), isEmpty);
      expect((await otherAccount.load()).single.name, 'Different Account');
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}

Widget _app(ValueChanged<ConsultationDetails?> onReturn) => MaterialApp(
  home: Builder(
    builder: (context) => Scaffold(
      body: TextButton(
        onPressed: () async {
          final details = await Navigator.of(context).push<ConsultationDetails>(
            MaterialPageRoute(
              builder: (_) => const ConsultationDetailsScreen(
                accountId: _accountId,
                expert: PujaExpert(id: 'expert-1', name: 'Professional'),
                type: ConsultationType.voice,
                initialName: 'Signed-in Name',
              ),
            ),
          );
          onReturn(details);
        },
        child: const Text('Open form'),
      ),
    ),
  ),
);

Future<void> _openForm(WidgetTester tester) async {
  await tester.tap(find.text('Open form'));
  await tester.pumpAndSettle();
}

String _fieldValue(WidgetTester tester, String label) => tester
    .widget<TextFormField>(find.widgetWithText(TextFormField, label))
    .controller!
    .text;

Future<void> _fillProfile(WidgetTester tester, String name) async {
  final nameField = find.widgetWithText(TextFormField, 'Name');
  await tester.ensureVisible(nameField);
  await tester.enterText(nameField, name);
  for (final label in ['Date of birth', 'Time of birth']) {
    final field = find.widgetWithText(TextFormField, label);
    await tester.ensureVisible(field);
    await tester.tap(field);
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
  }

  final location = find.widgetWithText(TextFormField, 'Birth location');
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
}

Future<void> _deleteProfile(WidgetTester tester, String name) async {
  await tester.tap(find.byTooltip('Delete profile for $name'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Delete'));
  await tester.pumpAndSettle();
}
