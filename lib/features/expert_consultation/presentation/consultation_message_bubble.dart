import 'package:flutter/material.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../widgets/app_dialog.dart';
import '../data/puja_message_parser.dart';
import '../domain/consultation.dart';
import 'puja_message_content.dart';

/// Shared by a live consultation and the saved conversation transcript.
/// Receipt text stays out of the bubble; a check only appears after confirmation.
class ConsultationMessageBubble extends StatelessWidget {
  const ConsultationMessageBubble({super.key, required this.message});

  final ConsultationMessage message;

  @override
  Widget build(BuildContext context) {
    final isPuja = PujaMessageParser.isPujaMessage(message.content);
    final puja = isPuja ? PujaMessageParser.tryParse(message.content) : null;
    final colors = Theme.of(context).colorScheme;
    final background = message.isMine ? colors.primary : colors.surface;
    final foreground = message.isMine ? colors.onPrimary : colors.onSurface;
    final metadata = message.isMine
        ? colors.onPrimary.withValues(alpha: 0.78)
        : colors.onSurfaceVariant;
    final timestamp = message.sentAt;
    final confirmed =
        message.isMine && message.delivery == MessageDelivery.confirmed;
    final failed = message.isMine && message.delivery == MessageDelivery.failed;
    return LayoutBuilder(
      builder: (context, constraints) => Align(
        alignment: message.isMine
            ? Alignment.centerRight
            : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: (constraints.maxWidth * 0.84).clamp(0, 460),
          ),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  top: 0,
                  left: message.isMine ? null : -6,
                  right: message.isMine ? -6 : null,
                  child: CustomPaint(
                    size: const Size(8, 10),
                    painter: _BubbleTailPainter(
                      color: background,
                      outgoing: message.isMine,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.fromLTRB(10, 8, 8, 5),
                  decoration: BoxDecoration(
                    color: background,
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(message.isMine ? 8 : 0),
                      topRight: Radius.circular(message.isMine ? 0 : 8),
                      bottomLeft: const Radius.circular(8),
                      bottomRight: const Radius.circular(8),
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x0A000000),
                        blurRadius: 2,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isPuja)
                        if (puja != null)
                          PujaMessageContent(
                            puja: puja,
                            foregroundColor: foreground,
                          )
                        else
                          Text(
                            'Puja information unavailable',
                            style: TextStyle(color: foreground),
                          )
                      else if (message.isImage)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: _ChatPhoto(url: message.content),
                        )
                      else
                        SelectableText(
                          message.content,
                          style: TextStyle(
                            color: foreground,
                            fontSize: 15,
                            height: 1.35,
                          ),
                        ),
                      if (timestamp != null || confirmed || failed)
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (timestamp != null)
                                Text(
                                  MaterialLocalizations.of(
                                    context,
                                  ).formatTimeOfDay(
                                    TimeOfDay.fromDateTime(timestamp.toLocal()),
                                  ),
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: metadata,
                                  ),
                                ),
                              if (confirmed) ...[
                                const SizedBox(width: 4),
                                Tooltip(
                                  message: 'Sent',
                                  child: Icon(
                                    Icons.check,
                                    size: 14,
                                    color: metadata,
                                  ),
                                ),
                              ],
                              // Explicit failures remain visible without claiming
                              // that an unacknowledged message was delivered.
                              if (failed) ...[
                                const SizedBox(width: 4),
                                Tooltip(
                                  message: 'Could not send',
                                  child: Icon(
                                    Icons.error_outline,
                                    size: 14,
                                    color: message.isMine
                                        ? colors.onPrimary
                                        : colors.error,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BubbleTailPainter extends CustomPainter {
  const _BubbleTailPainter({required this.color, required this.outgoing});

  final Color color;
  final bool outgoing;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(outgoing ? 0 : size.width, 0)
      ..lineTo(outgoing ? size.width : 0, 0)
      ..quadraticBezierTo(
        outgoing ? size.width : 0,
        2,
        outgoing ? 0 : size.width,
        size.height,
      )
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _BubbleTailPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.outgoing != outgoing;
}

class _ChatPhoto extends StatelessWidget {
  const _ChatPhoto({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    if (!ApiEndpoints.isConsultationUrl(url)) {
      return const Text('Photo unavailable');
    }
    return InkWell(
      onTap: () => AppDialog.show<void>(
        context: context,
        builder: (dialogContext) => AppDialog(
          title: 'Chat photo',
          content: SizedBox(
            width: double.infinity,
            height: MediaQuery.sizeOf(dialogContext).height * 0.55,
            child: InteractiveViewer(child: Center(child: _image())),
          ),
          actions: [
            AppDialogAction.primary(
              label: 'Close',
              onPressed: () => Navigator.pop(dialogContext),
            ),
          ],
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 210),
        child: _image(),
      ),
    );
  }

  Widget _image() => Image.network(
    url,
    fit: BoxFit.contain,
    semanticLabel: 'Chat photo',
    errorBuilder: (_, _, _) => const Text('Photo unavailable'),
  );
}
