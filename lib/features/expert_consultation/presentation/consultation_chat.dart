import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';

import '../application/chat_audio_playback.dart';
import '../application/consultation_cubit.dart';
import '../data/expert_directory.dart';
import 'consultation_message_bubble.dart';

class ConsultationChat extends StatefulWidget {
  const ConsultationChat({
    super.key,
    required this.state,
    required this.controller,
    required this.directory,
  });

  final ConsultationState state;
  final ConsultationCubit controller;
  final ExpertDirectory directory;

  @override
  State<ConsultationChat> createState() => _ConsultationChatState();
}

class _ConsultationChatState extends State<ConsultationChat> {
  final _draft = TextEditingController();
  final _composerFocus = FocusNode(debugLabel: 'Consultation message');
  bool _submitting = false;
  bool _uploading = false;

  @override
  void dispose() {
    _draft.dispose();
    _composerFocus.dispose();
    super.dispose();
  }

  Future<void> _sendText() async {
    final text = _draft.text;
    if (text.trim().isEmpty || _submitting || !widget.state.canSend) return;
    setState(() => _submitting = true);
    try {
      if (await widget.controller.sendMessage(text)) {
        if (mounted && _draft.text == text) _draft.clear();
      } else {
        _showNotice('Could not send. Check your connection and try again.');
      }
    } catch (_) {
      _showNotice('Could not send. Please try again.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _sendImage() async {
    if (_uploading || !widget.state.canSend) return;
    setState(() => _uploading = true);
    try {
      // Photo step 2: Let the user take a photo or choose one from the library.
      final source = await showModalBottomSheet<ImageSource>(
        context: context,
        useSafeArea: true,
        builder: (sheetContext) => SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text('Camera'),
                onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Photo library'),
                onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
              ),
            ],
          ),
        ),
      );
      if (source == null || !mounted || !widget.state.canSend) return;
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (file == null || !mounted || !widget.state.canSend) return;
      // Photo step 3: Upload the file, then send its returned URL as an image.
      final imageUrl = await widget.directory.uploadImage(
        path: file.path,
        name: file.name,
      );
      if (!mounted) return;
      if (!await widget.controller.sendMessage(imageUrl, isImage: true)) {
        _showNotice('Could not send the photo.');
      }
    } catch (_) {
      _showNotice('Could not attach the photo.');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  void _showNotice(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final colors = Theme.of(context).colorScheme;
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Column(
        children: [
          Expanded(
            child: ChangeNotifierProvider(
              create: (_) => ChatAudioPlayback(),
              child: ListView.builder(
                reverse: true,
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.manual,
                itemCount: state.messages.length,
                itemBuilder: (_, index) => ConsultationMessageBubble(
                  message: state.messages[state.messages.length - 1 - index],
                ),
              ),
            ),
          ),
          if (state.expertTyping)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '${widget.controller.expert.name} is typing…',
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          if (!state.phase.isFinished)
            // Sending and attaching belong to the input's tap region, so these
            // controls keep the keyboard open while taps outside dismiss it.
            TextFieldTapRegion(
              child: Container(
                color: colors.surface,
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (widget.directory.config.supportsImageUpload)
                      IconButton(
                        tooltip: 'Attach photo',
                        onPressed: state.canSend && !_uploading
                            ? _sendImage
                            : null,
                        icon: _uploading
                            ? const SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.add_photo_alternate_outlined),
                      ),
                    Expanded(
                      child: TextField(
                        controller: _draft,
                        focusNode: _composerFocus,
                        maxLines: 4,
                        minLines: 1,
                        maxLength: 4000,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.send,
                        onChanged: widget.controller.typingChanged,
                        // Flutter's default send action ends editing and drops focus.
                        // Keep this field focused for the next message instead.
                        onEditingComplete: () {},
                        onSubmitted: (_) => _sendText(),
                        onTapOutside: (_) => _composerFocus.unfocus(),
                        style: const TextStyle(fontSize: 15),
                        decoration: InputDecoration(
                          hintText: state.connected
                              ? 'Type a message…'
                              : 'Reconnecting…',
                          counterText: '',
                          isDense: true,
                          filled: true,
                          fillColor: colors.surfaceContainerLow,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _draft,
                      builder: (context, value, _) => IconButton.filled(
                        tooltip: 'Send message',
                        onPressed:
                            state.canSend &&
                                !_submitting &&
                                value.text.trim().isNotEmpty
                            ? _sendText
                            : null,
                        icon: const Icon(Icons.arrow_upward_rounded),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
