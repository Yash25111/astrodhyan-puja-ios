import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// One player per chat keeps voice notes from playing over each other.
class ChatAudioPlayback extends ChangeNotifier {
  static const _networkTimeout = Duration(seconds: 20);

  final _subscriptions = <StreamSubscription<dynamic>>[];
  AudioPlayer? _player;
  http.Client? _download;
  Directory? _temporaryAudio;
  String? _messageId;
  Uri? _url;
  bool _busy = false;
  bool _failed = false;
  bool _disposed = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  bool isCurrent(String messageId, Uri url) =>
      _messageId == messageId && _url == url;

  bool get busy => _busy;
  bool get failed => _failed;
  bool get playing => !_failed && _player?.state == PlayerState.playing;
  Duration get position => _position;
  Duration get duration => _duration;

  // Audio step 3: Load the link only when tapped, then pause or resume the
  // current player on subsequent taps.
  Future<void> toggle(String messageId, Uri url) async {
    if (_busy || _disposed) return;
    final current = isCurrent(messageId, url);
    final needsSource = !current || _player == null || _failed;
    _messageId = messageId;
    _url = url;
    _busy = true;
    _failed = false;
    if (needsSource) {
      _position = Duration.zero;
      _duration = Duration.zero;
    }
    notifyListeners();

    try {
      if (needsSource) {
        await _open(url);
      } else if (playing) {
        await _player!.pause();
      } else {
        await _player!.resume();
      }
    } catch (_) {
      _failed = true;
      await _releasePlayer();
    } finally {
      _busy = false;
      if (_disposed) {
        await _releasePlayer();
      } else {
        notifyListeners();
      }
    }
  }

  Future<void> _open(Uri url) async {
    final previous = _player;
    if (previous != null) {
      await previous.release();
      await _deleteTemporaryAudio();
      _position = Duration.zero;
    }
    if (_disposed) return;
    final source = await _sourceFor(url);
    if (_disposed) return;
    final player = previous ?? await _createPlayer();
    if (_disposed) return;
    await player.setSource(source);
    if (!_disposed) await player.resume();
  }

  Future<AudioPlayer> _createPlayer() async {
    final player = _player = AudioPlayer();
    player.positionUpdater = TimerPositionUpdater(
      getPosition: player.getCurrentPosition,
      interval: const Duration(milliseconds: 250),
    );
    _subscriptions.addAll([
      player.onPlayerStateChanged.listen((state) {
        if (state == PlayerState.completed) _position = Duration.zero;
        _refresh();
      }),
      player.onPositionChanged.listen((position) {
        if (player.state == PlayerState.completed) return;
        _position = position;
        _refresh();
      }),
      player.onDurationChanged.listen((duration) {
        _duration = duration;
        _refresh();
      }, onError: _onPlaybackError),
    ]);
    await player.setReleaseMode(ReleaseMode.stop);
    await player.setAudioContext(
      AudioContext(
        iOS: AudioContextIOS(category: AVAudioSessionCategory.playback),
      ),
    );
    return player;
  }

  void _onPlaybackError(Object error) {
    _failed = true;
    _refresh();
  }

  void _refresh() {
    if (!_disposed) notifyListeners();
  }

  // Audio step 4: Stream HTTPS media directly. Download links from the
  // configured HTTP app server to a temporary file for native playback.
  Future<Source> _sourceFor(Uri url) async {
    if (url.scheme == 'https') return UrlSource(url.toString());

    final client = _download = http.Client();
    try {
      final response = await client
          .send(http.Request('GET', url))
          .timeout(_networkTimeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw StateError('Audio download failed.');
      }
      final folder = _temporaryAudio = await Directory.systemTemp.createTemp(
        'puja-chat-audio-',
      );
      final extension = RegExp(r'\.[a-zA-Z0-9]{1,5}$').stringMatch(url.path);
      final file = File('${folder.path}/audio${extension ?? ''}');
      final output = file.openWrite();
      try {
        await output.addStream(
          response.stream.timeout(
            _networkTimeout,
            onTimeout: (sink) {
              sink
                ..addError(TimeoutException('Audio download timed out.'))
                ..close();
            },
          ),
        );
      } finally {
        await output.close();
      }
      final mimeType = response.headers['content-type']?.split(';').first;
      return DeviceFileSource(
        file.path,
        mimeType: mimeType?.startsWith('audio/') == true ? mimeType : null,
      );
    } finally {
      client.close();
      _download = null;
    }
  }

  Future<void> _releasePlayer() async {
    final player = _player;
    _player = null;
    final cleanup = [
      if (player != null) player.dispose(),
      for (final subscription in _subscriptions) subscription.cancel(),
    ];
    _subscriptions.clear();
    try {
      await Future.wait(cleanup);
    } catch (_) {
      // A native player can fail to initialize before we reach cleanup.
    } finally {
      await _deleteTemporaryAudio();
    }
  }

  Future<void> _deleteTemporaryAudio() async {
    final directory = _temporaryAudio;
    _temporaryAudio = null;
    if (directory == null) return;
    try {
      await directory.delete(recursive: true);
    } on FileSystemException {
      // The operating system may have already removed the temporary file.
    }
  }

  // Audio step 5: Stop playback and clean up when the chat screen closes.
  @override
  void dispose() {
    _disposed = true;
    _download?.close();
    if (!_busy) unawaited(_releasePlayer());
    super.dispose();
  }
}
