import 'package:flutter/material.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../services/url_launcher_service.dart';
import '../../../widgets/app_dialog.dart';
import '../../../widgets/app_snackbar.dart';
import '../data/product_message_parser.dart';
import '../data/puja_message_parser.dart';
import '../domain/consultation.dart';
import 'chat_audio_message_content.dart';
import 'product_message_content.dart';
import 'puja_message_content.dart';

/// Shared by a live consultation and the saved conversation transcript.
/// A double tick marks a confirmed outgoing message.
class ConsultationMessageBubble extends StatelessWidget {
  const ConsultationMessageBubble({super.key, required this.message});

  final ConsultationMessage message;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final background = message.isMine ? colors.primary : colors.surface;
    final foreground = message.isMine ? colors.onPrimary : colors.onSurface;
    final metadata = message.isMine
        ? colors.onPrimary.withValues(alpha: 0.78)
        : colors.onSurfaceVariant;
    // Chat time step 2: Format the server's clock time as shown in the bubble.
    final timestamp = message.displayTime;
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
                      _buildContent(foreground),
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
                                    TimeOfDay.fromDateTime(timestamp),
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
                                    Icons.done_all,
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

  Widget _buildContent(Color foreground) {
    final content = message.content;
    final textStyle = TextStyle(color: foreground, fontSize: 15, height: 1.35);

    // Audio step 2: Audio links use the inline player. Regular links still
    // use the browser action below.
    if (message.type == ConsultationMessageType.audio) {
      return ChatAudioMessageContent(
        messageId: message.id,
        link: content,
        foregroundColor: foreground,
      );
    }

    // Chat step 1: Check for the product prefix in the shared bubble so both
    // live chat and saved conversations can render the same product card.
    if (ProductMessageParser.isProductMessage(content)) {
      final recommendation = ProductMessageParser.tryParse(content);
      if (recommendation == null) {
        return Text(
          'Product information unavailable',
          style: TextStyle(color: foreground),
        );
      }
      return ProductMessageContent(
        product: recommendation.product,
        hasStockQuantity: recommendation.hasStockQuantity,
        foregroundColor: foreground,
      );
    }

    if (PujaMessageParser.isPujaMessage(content)) {
      final puja = PujaMessageParser.tryParse(content);
      if (puja == null) {
        return Text(
          'Puja information unavailable',
          style: TextStyle(color: foreground),
        );
      }
      return PujaMessageContent(puja: puja, foregroundColor: foreground);
    }

    if (message.isImage) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: _ChatPhoto(url: content),
      );
    }

    // Chat step 4: Pull out a leading web URL and keep any following text.
    final text = content.trimLeft();
    final url = _ChatLink.leadingUrl(text);
    if (url != null) return _ChatLink(text: text, url: url, style: textStyle);

    return SelectableText(content, style: textStyle);
  }
}

class _ChatLink extends StatelessWidget {
  const _ChatLink({required this.text, required this.url, required this.style});

  static final _leadingWebUrl = RegExp(
    r'^https?://[^\s<>]+',
    caseSensitive: false,
  );

  final String text;
  final String url;
  final TextStyle style;

  static String? leadingUrl(String text) {
    final candidate = _leadingWebUrl.stringMatch(text);
    if (candidate == null) return null;
    final uri = Uri.tryParse(candidate);
    return uri != null && uri.host.isNotEmpty ? candidate : null;
  }

  @override
  Widget build(BuildContext context) => Semantics(
    link: true,
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        // Chat step 5: Open the URL only when tapped and report a failed launch.
        onTap: () async {
          final opened = await UrlLauncherService.openUrl(url);
          if (!opened && context.mounted) {
            AppSnackBar.error(context, 'Could not open the link.');
          }
        },
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: url,
                style: const TextStyle(decoration: TextDecoration.underline),
              ),
              TextSpan(text: text.substring(url.length)),
            ],
          ),
          style: style,
        ),
      ),
    ),
  );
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
    final imageUrl = ApiEndpoints.image(url);
    if (!ApiEndpoints.isConsultationUrl(imageUrl)) {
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
            child: InteractiveViewer(child: Center(child: _image(imageUrl))),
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
        child: _image(imageUrl),
      ),
    );
  }

  Widget _image(String imageUrl) => Image.network(
    imageUrl,
    fit: BoxFit.contain,
    semanticLabel: 'Chat photo',
    errorBuilder: (_, _, _) => const Text('Photo unavailable'),
  );
}
