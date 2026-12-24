import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_endpoints.dart';
import '../data/consultation_signaling.dart';
import '../domain/consultation.dart';

class ExpertAvailabilityBuilder extends StatelessWidget {
  const ExpertAvailabilityBuilder({
    super.key,
    required this.expert,
    required this.builder,
  });

  final PujaExpert expert;
  final Widget Function(BuildContext context, PujaExpert expert) builder;

  @override
  Widget build(BuildContext context) {
    final socket = context.read<ConsultationSocket>();
    return ValueListenableBuilder<Map<String, ExpertStatusUpdate>>(
      valueListenable: socket.expertStatuses,
      builder: (context, statuses, _) => builder(
        context,
        statuses[expert.id] == null
            ? expert
            : expert.withStatus(statuses[expert.id]!),
      ),
    );
  }
}

class ExpertAvailabilityLabel extends StatelessWidget {
  const ExpertAvailabilityLabel({
    super.key,
    required this.expert,
    required this.type,
  });

  final PujaExpert expert;
  final ConsultationType type;

  @override
  Widget build(BuildContext context) {
    final status = expert.availabilityFor(type);
    final color = switch (status) {
      'Busy' => Colors.orange.shade800,
      'Online' => Colors.green.shade700,
      _ => Theme.of(context).colorScheme.outline,
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.circle, size: 7, color: color),
        const SizedBox(width: 5),
        Text(
          '${type == ConsultationType.chat ? 'Chat' : 'Call'} $status',
          style: TextStyle(color: color, fontSize: 12),
        ),
      ],
    );
  }
}

class ExpertAvatar extends StatelessWidget {
  const ExpertAvatar({super.key, required this.expert, this.radius = 26});

  final PujaExpert expert;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final imageUrl = ApiEndpoints.image(expert.imageUrl);
    return CircleAvatar(
      radius: radius,
      backgroundColor: colors.primaryContainer,
      foregroundColor: colors.onPrimaryContainer,
      foregroundImage: imageUrl.isNotEmpty ? NetworkImage(imageUrl) : null,
      onForegroundImageError: imageUrl.isNotEmpty ? (_, _) {} : null,
      child: Icon(Icons.person_outline, size: radius),
    );
  }
}

class ConsultationNotice extends StatelessWidget {
  const ConsultationNotice({
    super.key,
    required this.message,
    this.action,
    this.loading = false,
  });

  final String message;
  final Widget? action;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final button = action;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (loading) ...[
              const CircularProgressIndicator(),
              const SizedBox(height: 20),
            ],
            Text(message, textAlign: TextAlign.center),
            if (button != null) ...[const SizedBox(height: 12), button],
          ],
        ),
      ),
    );
  }
}
