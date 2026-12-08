import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../../../core/network/api_endpoints.dart';
import '../consultation_debug.dart';
import '../domain/consultation.dart';

enum SignalType {
  connected,
  disconnected,
  initiated,
  answered,
  rejected,
  ended,
  failed,
  message,
  typing,
}

/// Server payload names stay in the transport so the rest of the app uses
/// Puja Expert terminology. The shared server still expects this legacy key.
const _expertKey = 'astrologer_id';

class ConsultationSignal {
  const ConsultationSignal(this.type, [this.data = const {}]);

  final SignalType type;
  final Map<String, dynamic> data;

  String? get sessionId => nonEmptyText(data['call_id'] ?? data['callId']);
  String? get expertId => nonEmptyText(data['expert_id'] ?? data[_expertKey]);
  int? get maximumMinutes =>
      int.tryParse('${data['maximum_minutes'] ?? data['max_minutes']}');

  String? get failureReason {
    final error = data['error'];
    final message =
        nonEmptyText(data['message']) ??
        nonEmptyText(data['error_message']) ??
        nonEmptyText(error is Map ? error['message'] : error);
    return message?.replaceAllMapped(
      RegExp(r'\bastrologer(s)?\b', caseSensitive: false),
      (match) => match[1] == null ? 'Puja Expert' : 'Puja Experts',
    );
  }

  bool get isTyping {
    final value = data['is_typing'] ?? data['isTyping'] ?? data['typing'];
    return value == true || value == 1 || value == 'true' || value == '1';
  }

  bool get fromUser => data['sender'] == 'user' || data['user_type'] == 'user';

  DateTime? get sentAt {
    final raw = data['timestamp'] ?? data['created_at'] ?? data['createdAt'];
    final number = num.tryParse(raw?.toString() ?? '');
    if (number != null && number.isFinite) {
      final milliseconds = number.abs() < 1000000000000
          ? number * 1000
          : number;
      if (milliseconds.abs() > 8640000000000000) return null;
      return DateTime.fromMillisecondsSinceEpoch(milliseconds.toInt());
    }
    return raw is String ? DateTime.tryParse(raw) : null;
  }

  VoiceCredentials get voiceCredentials {
    final nested = data['agora_data'];
    String? read(String key) =>
        nonEmptyText(data[key]) ??
        (nested is Map ? nonEmptyText(nested[key]) : null);
    return VoiceCredentials(
      appId: read('agora_app_id'),
      channel: read('agora_channel'),
      token: read('agora_token'),
      uid: int.tryParse(read('agora_uid') ?? ''),
    );
  }
}

abstract interface class ConsultationSignaling {
  Stream<ConsultationSignal> get events;
  bool get isConnected;

  Future<bool> connect();
  void start(ConsultationType type, {required num? rate});
  Future<MessageDelivery> send({
    required String sessionId,
    required ConsultationMessage message,
    required String accessToken,
  });
  void typing(String sessionId, {required bool isTyping});
  void end(String? sessionId);
  Future<void> close();
}

/// Owns the authenticated app socket. Consultation routes borrow it so
/// registration and reconnect handling continue between sessions.
class ConsultationSocket {
  ConsultationSocket({required this.url});

  final String url;
  final _events = StreamController<ConsultationSignal>.broadcast();
  final _managerListeners = <void Function()>[];
  final _expertStatuses = ValueNotifier<Map<String, ExpertStatusUpdate>>({});
  final _pendingProfileUpdates = <String, void Function(ExpertStatusUpdate)>{};
  ValueListenable<Map<String, ExpertStatusUpdate>> get expertStatuses =>
      _expertStatuses;
  io.Socket? _socket;
  String? _userId;
  Completer<bool>? _connection;
  bool _closed = false;

  void setUser(String? userId) {
    if (_closed || _userId == userId) return;
    _disconnect();
    _pendingProfileUpdates.clear();
    _expertStatuses.value = {};
    _userId = userId;
    if (userId == null) {
      consultationDebug('Socket', 'Signed out');
      return;
    }
    if (!ApiEndpoints.isConsultationSocketUrl(url)) {
      consultationDebug(
        'Socket',
        'Connection skipped: invalid socket server URL',
      );
      return;
    }
    _open(userId);
  }

  void resume() {
    final socket = _socket;
    if (socket == null || socket.connected || socket.active) return;
    consultationDebug('Socket', 'Reopening disconnected socket');
    socket.connect();
  }

  void _open(String userId) {
    consultationDebug(
      'Socket',
      'Opening connection host=${Uri.parse(url).host}',
    );
    final socket = _socket = io.io(
      ApiEndpoints.consultationSocketServer(url),
      io.OptionBuilder()
          .setTransports(['websocket'])
          .setPath(ApiEndpoints.socketIoPath)
          .enableForceNew()
          .disableAutoConnect()
          .setQuery({'user_id': userId, 'platform': 'ios'})
          .build(),
    );
    socket.onConnect((_) {
      consultationDebug('Socket', 'Connected');
      socket.emit('register_user', {
        'user_id': userId,
        'user_type': 'user',
        'platform': 'ios',
      });
      consultationDebug('Socket', 'Emitted register_user platform=ios');
      _resolveConnection(true);
      _events.add(const ConsultationSignal(SignalType.connected));
    });
    socket.onDisconnect((reason) {
      const knownReasons = {
        'io server disconnect',
        'io client disconnect',
        'ping timeout',
        'transport close',
        'transport error',
      };
      final description = knownReasons.contains(reason)
          ? reason
          : reason.runtimeType;
      consultationDebug('Socket', 'Disconnected reason=$description');
      _events.add(const ConsultationSignal(SignalType.disconnected));
    });
    socket.onConnectError((error) {
      consultationDebug('Socket', 'Connect error type=${error.runtimeType}');
    });
    _managerListeners.addAll([
      socket.onReconnectAttempt((attempt) {
        consultationDebug(
          'Socket',
          'Reconnect attempt=${attempt is int ? attempt : "unknown"}',
        );
      }),
      socket.onReconnectError((error) {
        consultationDebug(
          'Socket',
          'Reconnect error type=${error.runtimeType}',
        );
      }),
      socket.onReconnectFailed((_) {
        consultationDebug('Socket', 'Reconnect attempts exhausted');
        _resolveConnection(false);
      }),
    ]);

    const events = {
      'call_initiated': SignalType.initiated,
      'call_connected': SignalType.answered,
      'call_rejected': SignalType.rejected,
      'call_busy': SignalType.rejected,
      'call_missed': SignalType.rejected,
      'call_ended': SignalType.ended,
      'call_error': SignalType.failed,
      'receive_message': SignalType.message,
      'typing_status': SignalType.typing,
    };
    for (final MapEntry(:key, :value) in events.entries) {
      socket.on(key, (data) {
        final signal = ConsultationSignal(value, switch (data) {
          Map() => Map<String, dynamic>.from(data),
          String()
              when value == SignalType.failed || value == SignalType.rejected =>
            {'message': data},
          _ => const {},
        });
        final reason = signal.failureReason;
        consultationDebug(
          'Socket',
          'Received $key hasSessionId=${signal.sessionId != null}'
              '${(value == SignalType.failed || value == SignalType.rejected) && reason != null ? ' reason=$reason' : ''}',
        );
        _events.add(signal);
      });
    }
    for (final event in const [
      'astrologer_status_update',
      'expert_status_update',
    ]) {
      socket.on(event, (data) {
        if (data is Map) applyExpertStatus(Map<String, dynamic>.from(data));
      });
    }
    socket.connect();
  }

  PujaExpert resolveExpert(PujaExpert expert) {
    final status = _expertStatuses.value[expert.id];
    return status == null ? expert : expert.withStatus(status);
  }

  Future<ExpertProfile> refreshExpertProfile(
    PujaExpert summary,
    Future<ExpertProfile> Function(PujaExpert) loadProfile,
  ) async {
    final id = summary.id;
    var updates = ExpertStatusUpdate(expertId: id);
    void collect(ExpertStatusUpdate patch) {
      updates = updates.merge(patch);
    }

    _pendingProfileUpdates[id] = collect;
    try {
      final profile = await loadProfile(resolveExpert(summary));
      if (_pendingProfileUpdates[id] == collect) {
        // The profile replaces cached presence. Channel updates received while
        // it was loading take precedence over the corresponding API values.
        final expert = profile.expert;
        final status = ExpertStatusUpdate(
          expertId: id,
          chatOnline: expert.chatOnline,
          voiceOnline: expert.voiceOnline,
          busy: expert.isBusy,
        ).merge(updates);
        _expertStatuses.value = {..._expertStatuses.value, id: status};
      }
      return profile;
    } finally {
      if (_pendingProfileUpdates[id] == collect) {
        _pendingProfileUpdates.remove(id);
      }
    }
  }

  /// Accepts both the reference app's channel events and full status payloads.
  /// Busy disables contact without discarding either channel's online state.
  void applyExpertStatus(Map<String, dynamic> data) {
    if (_closed) return;
    final id = nonEmptyText(
      data['expert_id'] ?? data[_expertKey] ?? data['_id'],
    );
    if (id == null) return;
    final status = nonEmptyText(data['status'])?.toLowerCase();
    final channel = nonEmptyText(data['call_type'])?.toLowerCase();
    // A session can become free while either channel remains offline.
    final online = status == 'free' ? null : _onlineValue(status);
    final chat =
        _onlineValue(data['is_chat_online'] ?? data['chat_available']) ??
        (channel == null || channel == 'chat' ? online : null);
    final voice =
        _onlineValue(data['is_voice_online'] ?? data['voice_available']) ??
        (channel == null || channel == 'voice' ? online : null);
    var busy = _onlineValue(data['is_busy'] ?? data['busy']);
    if (busy == null) {
      if (status == 'busy') {
        busy = true;
      } else if (status == 'free' ||
          online == true ||
          (channel == null && online == false)) {
        busy = false;
      }
    }
    if (chat == null && voice == null && busy == null) return;
    final patch = ExpertStatusUpdate(
      expertId: id,
      chatOnline: chat,
      voiceOnline: voice,
      busy: busy,
    );
    _pendingProfileUpdates[id]?.call(patch);
    _expertStatuses.value = {
      ..._expertStatuses.value,
      id: _expertStatuses.value[id]?.merge(patch) ?? patch,
    };
    consultationDebug(
      'Availability',
      'Expert status changed chat=$chat voice=$voice busy=$busy',
    );
  }

  bool? _onlineValue(Object? value) =>
      switch (value?.toString().trim().toLowerCase()) {
        'true' || '1' || 'on' || 'online' || 'free' => true,
        'false' || '0' || 'off' || 'offline' => false,
        _ => null,
      };

  io.Socket? _socketFor(String userId) => _userId == userId ? _socket : null;

  Future<bool> _waitForConnection(String userId) async {
    final socket = _socketFor(userId);
    if (socket == null) return false;
    if (socket.connected) {
      consultationDebug('Socket', 'Reusing the app connection');
      return true;
    }
    final connection = _connection ??= Completer<bool>();
    resume();
    // A consultation can time out while the app socket continues reconnecting.
    return connection.future.timeout(
      const Duration(seconds: 10),
      onTimeout: () {
        consultationDebug(
          'Socket',
          'Consultation timed out waiting for connection',
        );
        return false;
      },
    );
  }

  void _resolveConnection(bool connected) {
    final pending = _connection;
    _connection = null;
    pending?.complete(connected);
  }

  void _disconnect() {
    _resolveConnection(false);
    final socket = _socket;
    _socket = null;
    if (socket == null) return;
    for (final remove in _managerListeners) {
      remove();
    }
    _managerListeners.clear();
    socket.clearListeners();
    socket.dispose();
    consultationDebug('Socket', 'App connection closed');
    _events.add(const ConsultationSignal(SignalType.disconnected));
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _pendingProfileUpdates.clear();
    _disconnect();
    _userId = null;
    await _events.close();
    _expertStatuses.dispose();
  }
}

class SocketConsultationSignaling implements ConsultationSignaling {
  SocketConsultationSignaling({
    required this.connection,
    required this.userId,
    required this.expertId,
    this.userName,
    this.details,
  });

  final ConsultationSocket connection;
  final String userId;
  final String expertId;
  final String? userName;
  final ConsultationDetails? details;
  bool _closed = false;

  io.Socket? get _socket => _closed ? null : connection._socketFor(userId);

  @override
  Stream<ConsultationSignal> get events => connection._events.stream.where(
    (signal) =>
        !_closed && (_socket != null || signal.type == SignalType.disconnected),
  );

  @override
  bool get isConnected => _socket?.connected == true;

  @override
  Future<bool> connect() =>
      _closed ? Future.value(false) : connection._waitForConnection(userId);

  Map<String, String> get _participants => {
    'user_id': userId,
    _expertKey: expertId,
  };

  Map<String, String> initiationPayload(
    ConsultationType type, {
    required num? rate,
  }) {
    final name = nonEmptyText(userName);
    return {
      ..._participants,
      'call_type': type.name,
      'call_mode': rate == 0 ? 'free' : 'paid',
      if (details case final profile?)
        ...profile.requestFields
      else if (name != null) ...{
        'user_name': name,
        'name': name,
      },
    };
  }

  @override
  void start(ConsultationType type, {required num? rate}) {
    final socket = _socket;
    if (socket == null || !socket.connected) {
      throw StateError('Socket disconnected');
    }
    final payload = initiationPayload(type, rate: rate);
    consultationDebug(
      'Socket',
      'Emitting initiate_call type=${type.name} mode=${payload['call_mode']} '
          'hasUserName=${payload.containsKey('user_name')} '
          'hasBirthDetails=${details != null}',
    );
    socket.emit('initiate_call', payload);
  }

  @override
  Future<MessageDelivery> send({
    required String sessionId,
    required ConsultationMessage message,
    required String accessToken,
  }) async {
    if (!isConnected) {
      consultationDebug('Socket', 'Skipped send_message while disconnected');
      return MessageDelivery.failed;
    }
    consultationDebug(
      'Socket',
      'Emitting send_message image=${message.isImage}',
    );
    final bearer = 'Bearer $accessToken';
    try {
      final receipt = await _socket!
          .timeout(8000)
          .emitWithAckAsync('send_message', {
            ..._participants,
            'call_id': sessionId,
            'client_message_id': message.id,
            'message': message.content,
            'messageType': message.isImage ? 'image' : 'text',
            'sender': 'user',
            'timestamp': DateTime.now().millisecondsSinceEpoch,
            'authorization': bearer,
            'bearerToken': bearer,
          });
      if (receipt == false || (receipt is Map && receipt['success'] == false)) {
        consultationDebug('Socket', 'send_message rejected');
        return MessageDelivery.failed;
      }
      consultationDebug('Socket', 'send_message acknowledged');
      return MessageDelivery.confirmed;
    } catch (error) {
      consultationDebug(
        'Socket',
        'send_message unconfirmed type=${error.runtimeType}',
      );
      // A timeout can also mean that the server delivered without acknowledging.
      return MessageDelivery.unconfirmed;
    }
  }

  @override
  void typing(String sessionId, {required bool isTyping}) {
    if (!isConnected) return;
    final event = isTyping ? 'typing_start' : 'typing_end';
    consultationDebug('Socket', 'Emitting $event');
    _socket!.emit(event, {
      ..._participants,
      'call_id': sessionId,
      'user_type': 'user',
    });
  }

  @override
  void end(String? sessionId) {
    if (!isConnected) {
      consultationDebug('Socket', 'Skipped end_call while disconnected');
      return;
    }
    consultationDebug(
      'Socket',
      'Emitting end_call hasSessionId=${sessionId != null}',
    );
    _socket!.emit(
      'end_call',
      sessionId == null ? _participants : {'call_id': sessionId},
    );
  }

  @override
  Future<void> close() async {
    _closed = true;
    consultationDebug('Session', 'Route closed. App socket retained');
  }
}
