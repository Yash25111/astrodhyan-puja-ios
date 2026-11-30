import 'dart:async';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:permission_handler/permission_handler.dart';

import '../consultation_debug.dart';
import '../domain/consultation.dart';

abstract interface class VoiceAudio {
  Future<bool> requestPermission();
  Future<void> join(
    VoiceCredentials credentials, {
    required void Function(bool present) onExpertPresence,
    required void Function() onConnectionFailed,
  });
  Future<void> setMuted(bool value);
  Future<void> setSpeaker(bool value);
  Future<void> close();
}

/// Agora owns the audio session and routing. The consultation controller owns
/// the signaling session, so both resources can be closed from one place.
class AgoraVoiceAudio implements VoiceAudio {
  RtcEngine? _engine;
  Future<void>? _joining;
  Future<void>? _closing;
  Completer<void>? _joined;
  bool _closed = false;

  @override
  Future<bool> requestPermission() async {
    consultationDebug('Voice', 'Requesting microphone access');
    final status = await Permission.microphone.request();
    consultationDebug('Voice', 'Microphone permission=${status.name}');
    return status.isGranted;
  }

  @override
  Future<void> join(
    VoiceCredentials credentials, {
    required void Function(bool present) onExpertPresence,
    required void Function() onConnectionFailed,
  }) {
    if (_closed || _joining != null) {
      throw StateError('Voice audio is unavailable');
    }
    return _joining = _join(credentials, onExpertPresence, onConnectionFailed);
  }

  Future<void> _join(
    VoiceCredentials credentials,
    void Function(bool) onExpertPresence,
    void Function() onConnectionFailed,
  ) async {
    consultationDebug('Voice', 'Initializing Agora');
    final engine = _engine = createAgoraRtcEngine();
    await engine.initialize(
      RtcEngineContext(
        appId: credentials.appId,
        channelProfile: ChannelProfileType.channelProfileCommunication,
      ),
    );
    if (_closed) return;
    await engine.enableAudio();
    await engine.setDefaultAudioRouteToSpeakerphone(false);
    if (_closed) return;

    final joined = _joined = Completer<void>();
    final remoteUsers = <int>{};
    engine.registerEventHandler(
      RtcEngineEventHandler(
        onJoinChannelSuccess: (_, _) {
          consultationDebug('Voice', 'Joined Agora channel');
          if (!joined.isCompleted) joined.complete();
        },
        onUserJoined: (_, uid, _) {
          if (!_closed && remoteUsers.add(uid)) {
            consultationDebug('Voice', 'Expert audio joined');
            onExpertPresence(true);
          }
        },
        onUserOffline: (_, uid, _) {
          if (!_closed && remoteUsers.remove(uid)) {
            consultationDebug('Voice', 'Remote audio left');
            onExpertPresence(remoteUsers.isNotEmpty);
          }
        },
        onError: (code, _) => consultationDebug('Voice', 'Agora error=$code'),
        onConnectionStateChanged: (_, state, reason) {
          consultationDebug('Voice', 'Agora connection=$state reason=$reason');
          if (!_closed && state == ConnectionStateType.connectionStateFailed) {
            onConnectionFailed();
          }
        },
      ),
    );
    consultationDebug('Voice', 'Joining Agora channel');
    await engine.joinChannel(
      token: credentials.token ?? '',
      channelId: credentials.channel!,
      uid: credentials.uid ?? 0,
      options: const ChannelMediaOptions(
        clientRoleType: ClientRoleType.clientRoleBroadcaster,
        channelProfile: ChannelProfileType.channelProfileCommunication,
        publishMicrophoneTrack: true,
        autoSubscribeAudio: true,
      ),
    );
    await joined.future.timeout(const Duration(seconds: 15));
  }

  @override
  Future<void> setMuted(bool value) async {
    await _engine?.muteLocalAudioStream(value);
    consultationDebug('Voice', 'Mute enabled=$value');
  }

  @override
  Future<void> setSpeaker(bool value) async {
    await _engine?.setEnableSpeakerphone(value);
    consultationDebug('Voice', 'Speaker enabled=$value');
  }

  @override
  Future<void> close() => _closing ??= _release();

  Future<void> _release() async {
    _closed = true;
    final joined = _joined;
    if (joined != null && !joined.isCompleted) joined.complete();
    try {
      await _joining;
    } catch (_) {
      // The controller handles join errors. Release even after a failed join.
    }
    final engine = _engine;
    _engine = null;
    if (engine == null) return;
    try {
      await engine.leaveChannel();
    } catch (_) {
      // An engine that failed to initialize may reject leaveChannel.
    } finally {
      await engine.release();
      consultationDebug('Voice', 'Released Agora engine');
    }
  }
}
