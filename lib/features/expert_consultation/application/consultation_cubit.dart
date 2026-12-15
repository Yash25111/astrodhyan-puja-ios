import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../consultation_debug.dart';
import '../data/chat_message_type.dart';
import '../data/consultation_signaling.dart';
import '../data/voice_audio.dart';
import '../domain/consultation.dart';

class ConsultationState {
  const ConsultationState({
    this.phase = ConsultationPhase.connecting,
    this.messages = const [],
    this.connected = false,
    this.wasAccepted = false,
    this.expertTyping = false,
    this.expertInAudio = false,
    this.muted = false,
    this.speaker = false,
    this.seconds = 0,
    this.hasTimeLimit = false,
    this.statusMessage = '',
  });

  final ConsultationPhase phase;
  final List<ConsultationMessage> messages;
  final bool connected;
  final bool wasAccepted;
  final bool expertTyping;
  final bool expertInAudio;
  final bool muted;
  final bool speaker;
  final int seconds;
  final bool hasTimeLimit;
  final String statusMessage;

  bool get canSend => phase == ConsultationPhase.active && connected;

  ConsultationState copyWith({
    ConsultationPhase? phase,
    List<ConsultationMessage>? messages,
    bool? connected,
    bool? wasAccepted,
    bool? expertTyping,
    bool? expertInAudio,
    bool? muted,
    bool? speaker,
    int? seconds,
    bool? hasTimeLimit,
    String? statusMessage,
  }) => ConsultationState(
    phase: phase ?? this.phase,
    messages: messages ?? this.messages,
    connected: connected ?? this.connected,
    wasAccepted: wasAccepted ?? this.wasAccepted,
    expertTyping: expertTyping ?? this.expertTyping,
    expertInAudio: expertInAudio ?? this.expertInAudio,
    muted: muted ?? this.muted,
    speaker: speaker ?? this.speaker,
    seconds: seconds ?? this.seconds,
    hasTimeLimit: hasTimeLimit ?? this.hasTimeLimit,
    statusMessage: statusMessage ?? this.statusMessage,
  );
}

/// Owns one outgoing session, including time limits, reconnect state and
/// cleanup. Both chat and voice screens use this same controller.
class ConsultationCubit extends Cubit<ConsultationState> {
  ConsultationCubit({
    required this.type,
    required this.expert,
    required this.signaling,
    required this.audio,
    required this.readAccessToken,
    this.details,
  }) : super(const ConsultationState());

  final ConsultationType type;
  final PujaExpert expert;
  final ConsultationSignaling signaling;
  final VoiceAudio audio;
  final Future<String?> Function() readAccessToken;
  final ConsultationDetails? details;

  StreamSubscription<ConsultationSignal>? _subscription;
  Timer? _answerTimer;
  Timer? _reconnectTimer;
  Timer? _sessionTimer;
  Timer? _selfTypingTimer;
  Timer? _expertTypingTimer;
  Timer? _initialDetailsTimer;
  DateTime? _answeredAt;
  DateTime? _deadline;
  String? _sessionId;
  VoiceCredentials _voiceCredentials = const VoiceCredentials();
  bool _hasRequested = false;
  bool _isClosing = false;
  bool _typing = false;
  bool _changingAudio = false;
  bool _initialDetailsSent = false;
  int _messageSequence = 0;

  bool get _isRunning => !_isClosing && !isClosed && !state.phase.isFinished;

  Future<void> start() async {
    if (_subscription != null) return;
    _subscription = signaling.events.listen(_handleSignal);
    consultationDebug('Session', 'Starting ${type.name} consultation');
    try {
      if (type == ConsultationType.voice && !await audio.requestPermission()) {
        _finish(
          'Allow microphone access in Settings to make a voice call.',
          failed: true,
        );
        return;
      }
      if (!_isRunning) return;
      final connected = await signaling.connect();
      if (!_isRunning) return;
      if (!connected) {
        _finish('Could not connect. Please try again.', failed: true);
        return;
      }
      emit(state.copyWith(phase: ConsultationPhase.waiting, connected: true));
      _hasRequested = true;
      signaling.start(type, rate: expert.rateFor(type));
      _answerTimer = Timer(const Duration(seconds: 45), () {
        _finish('The Puja Expert did not answer.', notifyServer: true);
      });
    } catch (_) {
      _finish(
        'Could not start the consultation. Please try again.',
        failed: true,
      );
    }
  }

  void _handleSignal(ConsultationSignal signal) {
    if (!_isRunning) return;
    if (signal.type == SignalType.connected) {
      _reconnectTimer?.cancel();
      _reconnectTimer = null;
      emit(state.copyWith(connected: true));
      _tick();
      _scheduleInitialDetails();
      return;
    }
    if (signal.type == SignalType.disconnected) {
      _typing = false;
      _selfTypingTimer?.cancel();
      emit(state.copyWith(connected: false, expertTyping: false));
      if (_hasRequested) {
        _reconnectTimer ??= Timer(const Duration(seconds: 20), () {
          _finish('Connection lost. This consultation closed on your device.');
        });
      }
      return;
    }
    if (!_hasRequested || !_matchesSession(signal)) return;

    switch (signal.type) {
      case SignalType.initiated:
        if (state.phase != ConsultationPhase.waiting) return;
        _sessionId ??= signal.sessionId;
        _voiceCredentials = _voiceCredentials.merge(signal.voiceCredentials);
      case SignalType.answered:
        if (state.phase != ConsultationPhase.waiting) return;
        unawaited(_answer(signal));
      case SignalType.rejected:
        _finish(signal.failureReason ?? 'The Puja Expert is unavailable.');
      case SignalType.failed:
        _finish(
          signal.failureReason ??
              'The consultation could not continue. Please try again.',
          failed: true,
        );
      case SignalType.ended:
        _finish('Consultation ended.');
      case SignalType.message:
        if (type == ConsultationType.chat &&
            state.phase == ConsultationPhase.active) {
          _receiveMessage(signal);
        }
      case SignalType.typing:
        if (type == ConsultationType.chat &&
            state.phase == ConsultationPhase.active &&
            !signal.fromUser) {
          _expertTypingTimer?.cancel();
          emit(state.copyWith(expertTyping: signal.isTyping));
          if (signal.isTyping) {
            _expertTypingTimer = Timer(const Duration(seconds: 4), () {
              if (_isRunning) emit(state.copyWith(expertTyping: false));
            });
          }
        }
      case SignalType.connected:
      case SignalType.disconnected:
        break;
    }
  }

  @override
  void onChange(Change<ConsultationState> change) {
    super.onChange(change);
    final current = change.currentState.phase;
    final next = change.nextState.phase;
    if (current != next) {
      consultationDebug(
        'Session',
        '${type.name} ${current.name} -> ${next.name}',
      );
    }
  }

  bool _matchesSession(ConsultationSignal signal) =>
      (signal.expertId == null || signal.expertId == expert.id) &&
      (_sessionId == null ||
          signal.sessionId == null ||
          signal.sessionId == _sessionId);

  Future<void> _answer(ConsultationSignal signal) async {
    _sessionId ??= signal.sessionId;
    if (_sessionId == null) {
      _finish(
        'The server did not provide a consultation ID.',
        failed: true,
        notifyServer: true,
      );
      return;
    }
    _answerTimer?.cancel();
    _answeredAt = DateTime.now();
    final maximumMinutes = signal.maximumMinutes ?? 0;
    consultationDebug(
      'Session',
      'Expert answered maximumMinutes=$maximumMinutes',
    );
    if (maximumMinutes > 0) {
      _deadline = _answeredAt!.add(Duration(minutes: maximumMinutes));
    }
    emit(
      state.copyWith(
        wasAccepted: true,
        phase: type == ConsultationType.chat
            ? ConsultationPhase.active
            : ConsultationPhase.joiningAudio,
      ),
    );
    _tick();
    _sessionTimer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    if (type == ConsultationType.chat) {
      _scheduleInitialDetails();
      return;
    }

    _voiceCredentials = _voiceCredentials.merge(signal.voiceCredentials);
    consultationDebug(
      'Voice',
      'Credentials received channel=${_voiceCredentials.hasChannel} '
          'token=${_voiceCredentials.token != null}',
    );
    if (!_voiceCredentials.hasChannel) {
      _finish(
        'The server did not provide the voice channel.',
        failed: true,
        notifyServer: true,
      );
      return;
    }
    try {
      await audio.join(
        _voiceCredentials,
        onExpertPresence: (present) {
          if (_isRunning) emit(state.copyWith(expertInAudio: present));
        },
        onConnectionFailed: () => _finish(
          'The voice connection was lost.',
          failed: true,
          notifyServer: true,
        ),
      );
      if (_isRunning) emit(state.copyWith(phase: ConsultationPhase.active));
    } catch (error) {
      consultationDebug('Voice', 'Join failed type=${error.runtimeType}');
      _finish(
        'Could not connect voice audio.',
        failed: true,
        notifyServer: true,
      );
    }
  }

  // The reference chat sends the submitted profile as its first text message
  // after connection. A reconnect can resume a pending introduction once.
  void _scheduleInitialDetails() {
    if (!_isRunning ||
        type != ConsultationType.chat ||
        details == null ||
        _initialDetailsSent ||
        !state.canSend) {
      return;
    }
    _initialDetailsTimer?.cancel();
    _initialDetailsTimer = Timer(const Duration(seconds: 1), () {
      unawaited(_sendInitialDetails());
    });
  }

  Future<void> _sendInitialDetails() async {
    if (!_isRunning || _initialDetailsSent || !state.canSend) return;
    _initialDetailsSent = true;
    try {
      final queued = await sendMessage(details!.chatIntroduction);
      if (!queued) _initialDetailsSent = false;
    } catch (error) {
      _initialDetailsSent = false;
      consultationDebug(
        'Session',
        'Could not send profile information type=${error.runtimeType}',
      );
    }
  }

  /// Recomputes elapsed time after iOS pauses the app or a timer runs late.
  void refreshClock() => _tick();

  void _tick() {
    final answered = _answeredAt;
    if (!_isRunning || answered == null) return;
    final now = DateTime.now();
    final deadline = _deadline;
    if (deadline != null && !now.isBefore(deadline)) {
      emit(state.copyWith(seconds: 0));
      _finish('Consultation time ended.', notifyServer: true);
      return;
    }
    final seconds = deadline == null
        ? now.difference(answered).inSeconds
        : (deadline.difference(now).inMilliseconds / 1000).ceil();
    if (state.seconds != seconds || state.hasTimeLimit != (deadline != null)) {
      emit(state.copyWith(seconds: seconds, hasTimeLimit: deadline != null));
    }
  }

  /// Returns false when the draft was never queued, so the UI can keep it.
  Future<bool> sendMessage(String draft, {bool isImage = false}) async {
    final content = draft.trim();
    final sessionId = _sessionId;
    if (content.isEmpty || sessionId == null || !state.canSend) return false;
    final accessToken = await readAccessToken();
    if (!_isRunning ||
        !state.canSend ||
        accessToken == null ||
        accessToken.isEmpty) {
      return false;
    }
    typingChanged('');
    final message = ConsultationMessage(
      id: '${DateTime.now().microsecondsSinceEpoch}-${_messageSequence++}',
      content: content,
      isMine: true,
      type: isImage
          ? ConsultationMessageType.image
          : ConsultationMessageType.text,
      delivery: MessageDelivery.sending,
      sentAt: DateTime.now(),
    );
    emit(state.copyWith(messages: [...state.messages, message]));
    unawaited(_send(sessionId, message, accessToken));
    return true;
  }

  Future<void> _send(
    String sessionId,
    ConsultationMessage message,
    String accessToken,
  ) async {
    final MessageDelivery delivery;
    try {
      delivery = await signaling.send(
        sessionId: sessionId,
        message: message,
        accessToken: accessToken,
      );
    } catch (_) {
      if (!isClosed && !_isClosing) {
        _updateDelivery(message.id, MessageDelivery.unconfirmed);
      }
      return;
    }
    if (!isClosed && !_isClosing) _updateDelivery(message.id, delivery);
  }

  void _updateDelivery(String id, MessageDelivery delivery) {
    emit(
      state.copyWith(
        messages: [
          for (final message in state.messages)
            if (message.id == id &&
                message.delivery != MessageDelivery.confirmed)
              message.withDelivery(delivery)
            else
              message,
        ],
      ),
    );
  }

  void _receiveMessage(ConsultationSignal signal) {
    final data = signal.data;
    final content = nonEmptyText(data['message'] ?? data['text']);
    if (content == null) return;
    final clientId = nonEmptyText(data['client_message_id']);
    if (signal.fromUser &&
        clientId != null &&
        state.messages.any((message) => message.id == clientId)) {
      _updateDelivery(clientId, MessageDelivery.confirmed);
      return;
    }
    final id =
        nonEmptyText(data['message_id'] ?? data['_id'] ?? data['id']) ??
        clientId ??
        'received-${_messageSequence++}';
    if (state.messages.any((message) => message.id == id)) return;
    final messageType = readChatMessageType(data);
    final timestamp = signal.messageTimestamp;
    emit(
      state.copyWith(
        expertTyping: false,
        messages: [
          ...state.messages,
          ConsultationMessage(
            id: id,
            content: content,
            isMine: signal.fromUser,
            type: messageType,
            sentAt: timestamp?.sentAt,
            serverClockTime: timestamp?.serverClockTime,
          ),
        ],
      ),
    );
  }

  void typingChanged(String value) {
    _selfTypingTimer?.cancel();
    final sessionId = _sessionId;
    if (!state.canSend || sessionId == null) return;
    final isTyping = value.trim().isNotEmpty;
    if (_typing != isTyping) {
      _typing = isTyping;
      signaling.typing(sessionId, isTyping: isTyping);
    }
    if (isTyping) {
      _selfTypingTimer = Timer(const Duration(milliseconds: 1200), () {
        typingChanged('');
      });
    }
  }

  Future<void> setMuted(bool muted) => _setAudioControl(muted, speaker: false);
  Future<void> setSpeaker(bool speaker) =>
      _setAudioControl(speaker, speaker: true);

  Future<void> _setAudioControl(bool value, {required bool speaker}) async {
    if (state.phase != ConsultationPhase.active || _changingAudio) return;
    _changingAudio = true;
    try {
      if (speaker) {
        await audio.setSpeaker(value);
      } else {
        await audio.setMuted(value);
      }
      if (_isRunning) {
        emit(
          speaker
              ? state.copyWith(speaker: value)
              : state.copyWith(muted: value),
        );
      }
    } catch (_) {
      if (_isRunning) {
        emit(state.copyWith(statusMessage: 'Audio control unavailable.'));
      }
    } finally {
      _changingAudio = false;
    }
  }

  void end() {
    _finish(
      _hasRequested && !signaling.isConnected
          ? 'This consultation closed on your device.'
          : 'Consultation ended.',
      notifyServer: true,
    );
  }

  void _finish(
    String message, {
    bool failed = false,
    bool notifyServer = false,
  }) {
    if (!_isRunning) return;
    consultationDebug('Session', 'Finishing type=${type.name} reason=$message');
    if (notifyServer && _hasRequested) signaling.end(_sessionId);
    _hasRequested = false;
    _cancelTimers();
    emit(
      state.copyWith(
        phase: failed ? ConsultationPhase.failed : ConsultationPhase.ended,
        expertTyping: false,
        statusMessage: message,
      ),
    );
    unawaited(_closeAudio());
  }

  void _cancelTimers() {
    _answerTimer?.cancel();
    _reconnectTimer?.cancel();
    _sessionTimer?.cancel();
    _selfTypingTimer?.cancel();
    _expertTypingTimer?.cancel();
    _initialDetailsTimer?.cancel();
  }

  Future<void> _closeAudio() async {
    try {
      await audio.close();
    } catch (_) {
      // Signaling cleanup still runs if the audio SDK reports a release error.
    }
  }

  @override
  Future<void> close() async {
    _isClosing = true;
    if (_hasRequested) signaling.end(_sessionId);
    _cancelTimers();
    await _subscription?.cancel();
    await signaling.close();
    await _closeAudio();
    await super.close();
  }
}
