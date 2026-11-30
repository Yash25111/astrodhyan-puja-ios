import 'package:flutter/material.dart';

import '../../../services/time_format_service.dart';
import '../application/consultation_cubit.dart';
import '../domain/consultation.dart';
import 'expert_widgets.dart';

/// One call layout follows the request through ringing, audio and completion.
class ConsultationVoice extends StatelessWidget {
  const ConsultationVoice({
    super.key,
    required this.state,
    required this.controller,
  });

  final ConsultationState state;
  final ConsultationCubit controller;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context).textTheme;
    final phase = state.phase;
    final voice = controller.type == ConsultationType.voice;
    final active = phase == ConsultationPhase.active;
    final pending = !active && !phase.isFinished;
    final status = switch (phase) {
      ConsultationPhase.connecting => 'Connecting…',
      ConsultationPhase.waiting => voice ? 'Calling…' : 'Requesting chat…',
      ConsultationPhase.joiningAudio => 'Connecting audio…',
      ConsultationPhase.active =>
        !state.connected
            ? 'Reconnecting…'
            : state.expertInAudio
            ? 'Voice connected'
            : 'Waiting for expert audio…',
      ConsultationPhase.ended =>
        state.statusMessage.isEmpty
            ? 'Consultation ended'
            : state.statusMessage,
      ConsultationPhase.failed =>
        state.statusMessage.isEmpty ? 'Unable to connect' : state.statusMessage,
    };
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            colors.primaryContainer.withValues(alpha: 0.42),
            colors.surface,
          ],
        ),
      ),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox.square(
                dimension: 168,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 154,
                      height: 154,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: colors.primary.withValues(alpha: 0.12),
                          width: 12,
                        ),
                      ),
                    ),
                    if (pending)
                      SizedBox.square(
                        dimension: 154,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: colors.primary,
                          backgroundColor: Colors.transparent,
                          semanticsLabel: status,
                        ),
                      ),
                    ExpertAvatar(expert: controller.expert, radius: 62),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text(
                controller.expert.name,
                textAlign: TextAlign.center,
                style: theme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Professional Puja Expert',
                style: theme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    voice
                        ? Icons.phone_in_talk_outlined
                        : Icons.chat_bubble_outline,
                    size: 18,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      status,
                      textAlign: TextAlign.center,
                      style: theme.titleMedium,
                    ),
                  ),
                ],
              ),
              if (active || state.seconds > 0) ...[
                const SizedBox(height: 12),
                Text(
                  TimeFormatService.formatDuration(state.seconds),
                  style: theme.displaySmall?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  state.hasTimeLimit ? 'Time remaining' : 'Call duration',
                  style: theme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
              if (state.statusMessage.isNotEmpty && !phase.isFinished)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(state.statusMessage, textAlign: TextAlign.center),
                ),
              if (voice && active) ...[
                const SizedBox(height: 32),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _AudioControl(
                      label: state.muted ? 'Unmute' : 'Mute',
                      icon: state.muted ? Icons.mic_off : Icons.mic_none,
                      selected: state.muted,
                      onPressed: () => controller.setMuted(!state.muted),
                    ),
                    const SizedBox(width: 28),
                    _AudioControl(
                      label: 'Speaker',
                      icon: state.speaker ? Icons.volume_up : Icons.hearing,
                      selected: state.speaker,
                      onPressed: () => controller.setSpeaker(!state.speaker),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AudioControl extends StatelessWidget {
  const _AudioControl({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.filledTonal(
          onPressed: onPressed,
          tooltip: label,
          isSelected: selected,
          selectedIcon: Icon(icon),
          icon: Icon(icon),
          padding: const EdgeInsets.all(18),
          style: IconButton.styleFrom(
            backgroundColor: selected
                ? Theme.of(context).colorScheme.primaryContainer
                : Theme.of(context).colorScheme.surfaceContainerHighest,
          ),
        ),
        const SizedBox(height: 8),
        Text(label),
      ],
    );
  }
}
