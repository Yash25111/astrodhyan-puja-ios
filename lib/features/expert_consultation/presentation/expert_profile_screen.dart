import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/storage/local_storage.dart';
import '../../../widgets/app_appbar.dart';
import '../../../widgets/app_card.dart';
import '../application/consultation_cubit.dart';
import '../data/consultation_signaling.dart';
import '../data/expert_directory.dart';
import '../data/voice_audio.dart';
import '../domain/consultation.dart';
import 'consultation_details_screen.dart';
import 'consultation_screen.dart';
import 'expert_widgets.dart';

class ExpertProfileScreen extends StatefulWidget {
  const ExpertProfileScreen({
    super.key,
    required this.summary,
    required this.directory,
  });

  final PujaExpert summary;
  final ExpertDirectory directory;

  @override
  State<ExpertProfileScreen> createState() => _ExpertProfileScreenState();
}

class _ExpertProfileScreenState extends State<ExpertProfileScreen> {
  late Future<ExpertProfile> _profile = widget.directory.loadProfile(
    widget.summary,
  );
  bool _openingSession = false;
  ConsultationDetails? _details;

  void _retry() {
    final profile = widget.directory.loadProfile(widget.summary);
    setState(() {
      _profile = profile;
    });
  }

  Future<void> _openSession(PujaExpert expert, ConsultationType type) async {
    if (_openingSession) return;
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    setState(() => _openingSession = true);
    final storage = context.read<LocalStorage>();
    try {
      final userId = (await storage.getString(LocalStorage.userId))?.trim();
      final token = (await storage.getString(LocalStorage.accessToken))?.trim();
      final userName = await storage.getString(LocalStorage.name);
      if (!mounted) return;
      if (userId == null || userId.isEmpty || token == null || token.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please sign in again to consult an expert.'),
          ),
        );
        return;
      }

      final details = await Navigator.of(context).push<ConsultationDetails>(
        MaterialPageRoute(
          builder: (_) => ConsultationDetailsScreen(
            expert: expert,
            type: type,
            initialName: userName,
            initialDetails: _details,
          ),
        ),
      );
      if (!mounted || details == null) return;
      _details = details;

      final connection = context.read<ConsultationSocket>();
      final currentExpert = connection.resolveExpert(expert);
      final available = type == ConsultationType.chat
          ? currentExpert.canChat
          : currentExpert.canCall;
      if (!available) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${currentExpert.name} is now ${currentExpert.availabilityFor(type).toLowerCase()}.',
            ),
          ),
        );
        return;
      }
      connection.setUser(userId);
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => BlocProvider(
            create: (_) => ConsultationCubit(
              expert: currentExpert,
              type: type,
              signaling: SocketConsultationSignaling(
                connection: connection,
                userId: userId,
                expertId: currentExpert.id,
                details: details,
              ),
              audio: AgoraVoiceAudio(),
              details: details,
              readAccessToken: () =>
                  storage.getString(LocalStorage.accessToken),
            )..start(),
            child: ConsultationScreen(directory: widget.directory),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _openingSession = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ExpertProfile>(
      future: _profile,
      builder: (context, snapshot) {
        final profile = snapshot.data;
        final loading = snapshot.connectionState != ConnectionState.done;
        return ExpertAvailabilityBuilder(
          expert: profile?.expert ?? widget.summary,
          builder: (context, expert) => Scaffold(
            appBar: const AppAppBar(titleText: 'Expert profile'),
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _ExpertHeader(expert: expert, profile: profile),
                if (loading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: LinearProgressIndicator(
                      semanticsLabel: 'Loading expert details',
                    ),
                  ),
                if (snapshot.hasError && !loading)
                  ConsultationNotice(
                    message: 'Could not load the full expert profile.',
                    action: TextButton(
                      onPressed: _retry,
                      child: const Text('Try again'),
                    ),
                  ),
                if (profile != null) ...[
                  if (profile.about case final about?)
                    _ProfileSection(title: 'About', child: Text(about)),
                  if (profile.languages.isNotEmpty)
                    _ProfileSection(
                      title: 'Languages',
                      child: Text(profile.languages.join(', ')),
                    ),
                  if (profile.specialties.isNotEmpty)
                    _ProfileSection(
                      title: 'Specialties',
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          for (final specialty in profile.specialties)
                            Chip(label: Text(specialty)),
                        ],
                      ),
                    ),
                  if (profile.reviews.isNotEmpty)
                    _ProfileSection(
                      title: 'Recent reviews',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final review in profile.reviews)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(review.comment),
                              subtitle: review.author == null
                                  ? null
                                  : Text(review.author!),
                              trailing: review.rating == null
                                  ? null
                                  : Text('${review.rating} / 5'),
                            ),
                        ],
                      ),
                    ),
                ],
              ],
            ),
            bottomNavigationBar: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: _contactButton(
                        expert,
                        ConsultationType.chat,
                        available: expert.canChat,
                        enabled: !loading && !_openingSession,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _contactButton(
                        expert,
                        ConsultationType.voice,
                        available: expert.canCall,
                        enabled: !loading && !_openingSession,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _contactButton(
    PujaExpert expert,
    ConsultationType type, {
    required bool available,
    required bool enabled,
  }) {
    final chat = type == ConsultationType.chat;
    final action = chat ? 'Chat' : 'Call';
    final label = !available
        ? '$action · ${expert.availabilityFor(type)}'
        : switch (expert.rateFor(type)) {
            null => action,
            0 => 'Free $action',
            final rate => '$action · ₹$rate/min',
          };
    return FilledButton.tonalIcon(
      onPressed: available && enabled ? () => _openSession(expert, type) : null,
      icon: Icon(chat ? Icons.chat_bubble_outline : Icons.phone_outlined),
      label: Text(label, textAlign: TextAlign.center),
    );
  }
}

class _ExpertHeader extends StatelessWidget {
  const _ExpertHeader({required this.expert, this.profile});

  final PujaExpert expert;
  final ExpertProfile? profile;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return AppCard(
      child: Column(
        children: [
          ExpertAvatar(expert: expert, radius: 42),
          const SizedBox(height: 12),
          Text(
            expert.name,
            style: textTheme.headlineSmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          const Text('Professional Puja Expert'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              ExpertAvailabilityLabel(
                expert: expert,
                type: ConsultationType.chat,
              ),
              ExpertAvailabilityLabel(
                expert: expert,
                type: ConsultationType.voice,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            alignment: WrapAlignment.center,
            children: [
              if (profile?.yearsOfExperience case final years?)
                Text('$years years of experience'),
              if (profile?.rating case final rating?)
                Text('${rating.toStringAsFixed(1)} / 5'),
              if (profile?.reviewCount case final count?)
                Text('$count reviews'),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProfileSection extends StatelessWidget {
  const _ProfileSection({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      margin: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}
