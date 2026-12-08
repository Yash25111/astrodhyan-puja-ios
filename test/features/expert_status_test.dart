import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:puja_experts/features/expert_consultation/data/consultation_signaling.dart';
import 'package:puja_experts/features/expert_consultation/domain/consultation.dart';
import 'package:puja_experts/services/time_format_service.dart';

void main() {
  late ConsultationSocket socket;
  const expert = PujaExpert(
    id: 'expert-1',
    name: 'Professional',
    canChat: true,
    canCall: false,
  );

  setUp(() => socket = ConsultationSocket(url: ''));
  tearDown(() => socket.close());

  test(
    'partial socket events preserve the other channel and busy recovery',
    () {
      socket.applyExpertStatus({
        'astrologer_id': 'expert-1',
        'status': 'online',
        'call_type': 'voice',
      });
      expect(socket.resolveExpert(expert).canCall, isTrue);
      socket.applyExpertStatus({
        'expert_id': 'expert-1',
        'status': 'busy',
        'call_type': 'voice',
      });
      final busy = socket.resolveExpert(expert);
      expect(busy.availabilityFor(ConsultationType.chat), 'Busy');
      expect(busy.canChat, isFalse);
      expect(busy.canCall, isFalse);
      expect(busy.chatOnline, isTrue);
      expect(busy.voiceOnline, isTrue);

      socket.applyExpertStatus({
        'expert_id': 'expert-1',
        'status': 'free',
        'call_type': 'voice',
      });
      expect(socket.resolveExpert(expert).canChat, isTrue);
      expect(socket.resolveExpert(expert).canCall, isTrue);
      socket.applyExpertStatus({
        'expert_id': 'expert-1',
        'status': 'offline',
        'call_type': 'chat',
      });
      expect(socket.resolveExpert(expert).canChat, isFalse);
      expect(socket.resolveExpert(expert).canCall, isTrue);
      socket.applyExpertStatus({'expert_id': 'expert-1', 'status': 'offline'});
      expect(socket.resolveExpert(expert).canChat, isFalse);
      expect(socket.resolveExpert(expert).canCall, isFalse);
    },
  );

  test(
    'explicit flags ignore unrelated experts and retain disabled services',
    () {
      socket.applyExpertStatus({
        'expert_id': 'another-expert',
        'status': 'offline',
      });
      expect(socket.resolveExpert(expert), same(expert));
      socket.applyExpertStatus({
        'expert_id': 'expert-1',
        'is_chat_online': 'on',
        'is_voice_online': true,
        'is_busy': 'false',
      });
      final disabled = PujaExpert(
        id: expert.id,
        name: expert.name,
        chatEnabled: false,
      );
      expect(socket.resolveExpert(disabled).canChat, isFalse);
      expect(socket.resolveExpert(disabled).canCall, isTrue);
      socket.applyExpertStatus({'expert_id': 'expert-1', 'status': 'unknown'});
      expect(socket.resolveExpert(disabled).canCall, isTrue);
    },
  );

  test('free clears busy without turning offline channels on', () {
    socket.applyExpertStatus({'expert_id': 'expert-1', 'status': 'offline'});
    socket.applyExpertStatus({'expert_id': 'expert-1', 'status': 'busy'});
    socket.applyExpertStatus({'expert_id': 'expert-1', 'status': 'free'});

    final available = socket.resolveExpert(expert);
    expect(available.isBusy, isFalse);
    expect(available.canChat, isFalse);
    expect(available.canCall, isFalse);
  });

  test(
    'profile refresh preserves only live changes made during the request',
    () async {
      socket.applyExpertStatus({'expert_id': 'expert-1', 'status': 'online'});
      final response = Completer<ExpertProfile>();
      final refresh = socket.refreshExpertProfile(expert, (summary) {
        expect(summary.canChat, isTrue);
        expect(summary.canCall, isTrue);
        return response.future;
      });

      socket.applyExpertStatus({
        'expert_id': 'expert-1',
        'status': 'online',
        'call_type': 'voice',
      });
      response.complete(
        const ExpertProfile(
          expert: PujaExpert(
            id: 'expert-1',
            name: 'Professional',
            canChat: false,
            canCall: false,
          ),
        ),
      );
      await refresh;

      final available = socket.resolveExpert(expert);
      expect(available.canChat, isFalse);
      expect(available.canCall, isTrue);
    },
  );

  test('logout clears the previous user status cache', () {
    socket.setUser('user-1');
    socket.applyExpertStatus({'expert_id': 'expert-1', 'status': 'busy'});
    expect(socket.expertStatuses.value, isNotEmpty);
    socket.setUser(null);
    expect(socket.expertStatuses.value, isEmpty);
  });

  test('session clocks use hours minutes and seconds including long calls', () {
    expect(TimeFormatService.formatDuration(-1), '00:00:00');
    expect(TimeFormatService.formatDuration(59), '00:00:59');
    expect(TimeFormatService.formatDuration(60), '00:01:00');
    expect(TimeFormatService.formatDuration(3661), '01:01:01');
    expect(TimeFormatService.formatDuration(86401), '24:00:01');
  });
}
