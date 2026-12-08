import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../services/time_format_service.dart';
import '../../../widgets/app_appbar.dart';
import '../application/consultation_cubit.dart';
import '../data/expert_directory.dart';
import '../domain/consultation.dart';
import 'consultation_chat.dart';
import 'consultation_voice.dart';
import 'expert_widgets.dart';

/// Shared session layout. Media-specific controls live in their own widgets.
class ConsultationScreen extends StatefulWidget {
  const ConsultationScreen({super.key, required this.directory});

  final ExpertDirectory directory;

  @override
  State<ConsultationScreen> createState() => _ConsultationScreenState();
}

class _ConsultationScreenState extends State<ConsultationScreen>
    with WidgetsBindingObserver {
  bool _leaving = false;

  void _done(ConsultationState state) {
    if (_leaving) return;
    _leaving = true;
    Navigator.of(context).pop(state.wasAccepted);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      context.read<ConsultationCubit>().refreshClock();
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.read<ConsultationCubit>();
    final isChat = controller.type == ConsultationType.chat;
    return BlocBuilder<ConsultationCubit, ConsultationState>(
      builder: (context, state) {
        final phase = state.phase;
        final showChat =
            isChat &&
            (phase == ConsultationPhase.active || state.messages.isNotEmpty);
        final colors = Theme.of(context).colorScheme;
        return PopScope(
          canPop: phase.isFinished,
          child: Scaffold(
            backgroundColor: colors.surface,
            appBar: showChat
                ? AppAppBar(
                    title: Row(
                      children: [
                        ExpertAvatar(expert: controller.expert, radius: 18),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                controller.expert.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                phase.isFinished
                                    ? 'Chat ended'
                                    : state.connected
                                    ? 'In consultation'
                                    : 'Reconnecting…',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    automaticallyImplyLeading: phase.isFinished,
                    actions: [
                      if (!phase.isFinished)
                        IconButton(
                          tooltip: 'End chat',
                          onPressed: controller.end,
                          icon: Icon(Icons.call_end, color: colors.error),
                        ),
                    ],
                  )
                : null,
            body: SafeArea(
              child: Column(
                children: [
                  if (showChat && phase == ConsultationPhase.active)
                    Container(
                      color: colors.primaryContainer.withValues(alpha: 0.35),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 9,
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.schedule, size: 16, color: colors.primary),
                          const SizedBox(width: 8),
                          Text(
                            state.hasTimeLimit
                                ? 'Time remaining'
                                : 'Chat duration',
                          ),
                          const Spacer(),
                          Text(
                            TimeFormatService.formatDuration(state.seconds),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                  if (showChat && !phase.isFinished && !state.connected)
                    const LinearProgressIndicator(
                      semanticsLabel: 'Reconnecting to the consultation',
                    ),
                  Expanded(
                    child: showChat
                        ? ConsultationChat(
                            state: state,
                            controller: controller,
                            directory: widget.directory,
                          )
                        : ConsultationVoice(
                            state: state,
                            controller: controller,
                          ),
                  ),
                  if (showChat && phase.isFinished)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: Text(
                        state.statusMessage,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  if (!showChat || phase.isFinished)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                      child: phase.isFinished
                          ? SizedBox(
                              width: double.infinity,
                              child: FilledButton(
                                onPressed: () => _done(state),
                                child: const Text('Done'),
                              ),
                            )
                          : Column(
                              children: [
                                IconButton.filled(
                                  tooltip: phase == ConsultationPhase.active
                                      ? 'End call'
                                      : 'Cancel request',
                                  onPressed: controller.end,
                                  style: IconButton.styleFrom(
                                    backgroundColor: Colors.red.shade600,
                                    foregroundColor: Colors.white,
                                    fixedSize: const Size.square(72),
                                    shape: const CircleBorder(),
                                    padding: const EdgeInsets.all(20),
                                  ),
                                  icon: const Icon(Icons.call_end, size: 30),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  phase == ConsultationPhase.active
                                      ? 'End call'
                                      : 'Cancel request',
                                ),
                              ],
                            ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
