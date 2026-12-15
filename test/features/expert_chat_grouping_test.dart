import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:puja_experts/core/network/http_service.dart';
import 'package:puja_experts/core/storage/local_storage.dart';
import 'package:puja_experts/features/expert_consultation/data/expert_account_repository.dart';
import 'package:puja_experts/features/expert_consultation/data/expert_directory.dart';
import 'package:puja_experts/features/expert_consultation/domain/consultation.dart';
import 'package:puja_experts/features/expert_consultation/presentation/expert_account_widgets.dart';
import 'package:puja_experts/features/expert_consultation/presentation/expert_chat_history_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('chat day labels use calendar dates across a year boundary', () {
    final now = DateTime(2026, 1, 1, 0, 15);
    expect(expertChatDayLabel(DateTime(2026, 1, 1, 23), now: now), 'Today');
    expect(
      expertChatDayLabel(DateTime(2025, 12, 31, 23), now: now),
      'Yesterday',
    );
    expect(expertChatDayLabel(DateTime(2025, 12, 30), now: now), '30 Dec 2025');
  });

  testWidgets('messages share one day header when a group spans older pages', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 1500));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final today = DateUtils.dateOnly(DateTime.now());
    final yesterday = DateTime(today.year, today.month, today.day - 1);
    final older = DateTime(today.year, today.month, today.day - 2);
    Map<String, Object> message(String id, DateTime day, int hour) => {
      '_id': id,
      'message': id,
      'sender': 'user',
      'timestamp':
          '${DateTime(day.year, day.month, day.day, hour).toIso8601String()}+05:30',
    };
    final service = HttpService(
      storage: LocalStorage(),
      client: MockClient(
        (request) async => http.Response(
          jsonEncode({
            'data': request.url.queryParameters['page'] == '1'
                ? [
                    message('Today later', today, 11),
                    message('Today first', today, 0),
                    message('Yesterday later', yesterday, 11),
                  ]
                : [
                    message('Yesterday first', yesterday, 9),
                    message('Older later', older, 11),
                    message('Older first', older, 9),
                  ],
            'pagination': {
              'currentPage': request.url.queryParameters['page'],
              'totalPages': 2,
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      ),
    );
    addTearDown(service.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: ExpertChatTranscriptScreen(
          repository: ExpertAccountRepository(
            service,
            const ConsultationConfig(),
          ),
          expert: const PujaExpert(id: 'expert-1', name: 'Expert One'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Yesterday'), findsOneWidget);
    expect(find.text('12:00 AM'), findsOneWidget);
    await tester.tap(find.text('Load older messages'));
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Yesterday'), findsOneWidget);
    expect(find.text(expertChatDayLabel(older)), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Today')).dy,
      lessThan(tester.getTopLeft(find.text('Today first')).dy),
    );
    expect(
      tester.getTopLeft(find.text('Yesterday')).dy,
      lessThan(tester.getTopLeft(find.text('Yesterday first')).dy),
    );
    expect(
      tester.getTopLeft(find.text(expertChatDayLabel(older))).dy,
      lessThan(tester.getTopLeft(find.text('Older first')).dy),
    );
    expect(find.text('Load older messages'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
