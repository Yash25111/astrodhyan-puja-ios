import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_endpoints.dart';
import '../application/chat_audio_playback.dart';

class ChatAudioMessageContent extends StatelessWidget {
  const ChatAudioMessageContent({
    super.key,
    required this.messageId,
    required this.link,
    required this.foregroundColor,
  });

  final String messageId;
  final String link;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    final textStyle = TextStyle(color: foregroundColor);
    if (!ApiEndpoints.isConsultationUrl(link)) {
      return Text('Audio unavailable', style: textStyle);
    }

    final url = Uri.parse(link);
    final playback = context.watch<ChatAudioPlayback>();
    final selected = playback.isCurrent(messageId, url);
    final loading = selected && playback.busy;
    final playing = selected && playback.playing;
    final position = selected ? playback.position : Duration.zero;
    final duration = selected ? playback.duration : Duration.zero;
    final failed = selected && playback.failed;

    return SizedBox(
      width: 240,
      child: Row(
        children: [
          if (loading)
            SizedBox.square(
              dimension: kMinInteractiveDimension,
              child: Center(
                child: SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(
                    color: foregroundColor,
                    strokeWidth: 2,
                    semanticsLabel: 'Loading audio',
                  ),
                ),
              ),
            )
          else
            IconButton(
              tooltip: playing ? 'Pause audio message' : 'Play audio message',
              icon: Icon(playing ? Icons.pause : Icons.play_arrow),
              color: foregroundColor,
              onPressed: playback.busy
                  ? null
                  : () => playback.toggle(messageId, url),
            ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 5,
              children: [
                Text(
                  failed
                      ? 'Could not play audio. Tap to retry.'
                      : 'Audio message',
                  style: textStyle,
                ),
                LinearProgressIndicator(
                  value: duration > Duration.zero
                      ? (position.inMilliseconds / duration.inMilliseconds)
                            .clamp(0.0, 1.0)
                      : 0,
                  color: foregroundColor,
                  backgroundColor: foregroundColor.withValues(alpha: 0.24),
                ),
                if (duration > Duration.zero)
                  Text(
                    '${_clock(position)} / ${_clock(duration)}',
                    style: textStyle.copyWith(fontSize: 11),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _clock(Duration time) {
    final seconds = time.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '${time.inMinutes}:$seconds';
  }
}
