import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../constants.dart';
import '../../../core/storage/local_storage.dart';
import '../../../widgets/app_appbar.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/app_dialog.dart';
import '../../../widgets/app_snackbar.dart';
import '../application/consultation_cubit.dart';
import '../data/consultation_signaling.dart';
import '../data/expert_account_repository.dart';
import '../data/expert_directory.dart';
import '../data/voice_audio.dart';
import '../domain/consultation.dart';
import 'consultation_details_screen.dart';
import 'consultation_screen.dart';
import 'expert_account_widgets.dart';
import 'expert_rating_dialog.dart';
import 'expert_recharge_screen.dart';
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
  static const _minimumMinutes = 5;

  late final _account = ExpertAccountRepository(
    widget.directory.http,
    widget.directory.config,
  );
  late Future<ExpertProfile> _profile = widget.directory.loadProfile(
    widget.summary,
  );
  bool _openingSession = false;
  bool _checkingWallet = false;
  ConsultationDetails? _details;

  void _refreshProfile(PujaExpert expert) {
    final profile = context.read<ConsultationSocket>().refreshExpertProfile(
      expert,
      widget.directory.loadProfile,
    );
    setState(() {
      _profile = profile;
    });
  }

  Future<bool> _hasMinimumBalance(
    PujaExpert expert,
    ConsultationType type,
    LocalStorage storage,
  ) async {
    final rate = expert.rateFor(type);
    if (rate == 0) return true;

    final mode = type == ConsultationType.chat ? 'chat' : 'calling';
    final minimumPaise = rate == null ? null : rate * _minimumMinutes * 100;
    if (minimumPaise == null || !minimumPaise.isFinite || minimumPaise < 0) {
      AppSnackBar.error(
        context,
        'Could not confirm the $mode rate. Please try again.',
      );
      return false;
    }

    num balance;
    setState(() => _checkingWallet = true);
    try {
      final wallet = await _account.loadWallet();
      final currentBalance = wallet.balance;
      if (currentBalance == null) {
        throw const FormatException('Missing wallet balance');
      }
      balance = currentBalance;
    } catch (error) {
      if (mounted) {
        AppSnackBar.error(
          context,
          expertAccountError(
            error,
            'Could not check your wallet balance. Please try again.',
          ),
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _checkingWallet = false);
    }

    if (!mounted) return false;
    final requiredPaise = minimumPaise.round();
    if ((balance * 100).round() >= requiredPaise) return true;

    final recharge = await AppDialog.show<bool>(
      context: context,
      builder: (dialogContext) => AppDialog(
        title: 'Insufficient balance',
        icon: Icons.account_balance_wallet_outlined,
        content: Text(
          'You need ${expertMoney(requiredPaise / 100)} for $_minimumMinutes minutes '
          'of $mode. Your wallet balance is ${expertMoney(balance)}.',
        ),
        actions: [
          AppDialogAction(
            label: 'Cancel',
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          AppDialogAction.primary(
            label: 'Recharge',
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (recharge == true && mounted) {
      final paid = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) =>
              ExpertRechargeScreen(repository: _account, storage: storage),
        ),
      );
      if (paid == true && mounted) {
        AppSnackBar.success(
          context,
          'Payment received. Your balance updates after server confirmation.',
        );
      }
    }
    return false;
  }

  bool _isAvailable(PujaExpert expert, ConsultationType type) {
    final available = type == ConsultationType.chat
        ? expert.canChat
        : expert.canCall;
    if (!available) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${expert.name} is now ${expert.availabilityFor(type).toLowerCase()}.',
          ),
        ),
      );
    }
    return available;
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

      if (!await _hasMinimumBalance(expert, type, storage) || !mounted) return;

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
      if (!_isAvailable(currentExpert, type)) return;
      if (!await _hasMinimumBalance(currentExpert, type, storage) || !mounted) {
        return;
      }

      final sessionExpert = connection.resolveExpert(expert);
      if (!_isAvailable(sessionExpert, type)) return;
      connection.setUser(userId);
      final shouldRate = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => BlocProvider(
            create: (_) => ConsultationCubit(
              expert: sessionExpert,
              type: type,
              signaling: SocketConsultationSignaling(
                connection: connection,
                userId: userId,
                expertId: sessionExpert.id,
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
      if (!mounted) return;
      _refreshProfile(sessionExpert);
      if (shouldRate == true) {
        final submitted = await ExpertRatingDialog.show(
          context,
          expert: sessionExpert,
          repository: _account,
        );
        if (submitted == true && mounted) {
          AppSnackBar.success(context, 'Review submitted.');
          _refreshProfile(sessionExpert);
        }
      }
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
        final showAvailability = !loading && !snapshot.hasError;
        return ExpertAvailabilityBuilder(
          expert: profile?.expert ?? widget.summary,
          builder: (context, expert) => Scaffold(
            appBar: const AppAppBar(titleText: 'Expert profile'),
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _ExpertHeader(
                  expert: expert,
                  profile: profile,
                  showAvailability: showAvailability,
                ),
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
                      onPressed: () => _refreshProfile(expert),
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
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: AppConstants.gap,
                  children: [
                    if (_checkingWallet)
                      const LinearProgressIndicator(
                        semanticsLabel: 'Checking wallet balance',
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: _contactButton(
                            expert,
                            ConsultationType.chat,
                            showAvailability: showAvailability,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _contactButton(
                            expert,
                            ConsultationType.voice,
                            showAvailability: showAvailability,
                          ),
                        ),
                      ],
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
    required bool showAvailability,
  }) {
    final chat = type == ConsultationType.chat;
    final action = chat ? 'Chat' : 'Call';
    final available = chat ? expert.canChat : expert.canCall;
    final label = switch ((showAvailability, available, expert.rateFor(type))) {
      (false, _, _) => action,
      (true, false, _) => '$action · ${expert.availabilityFor(type)}',
      (true, true, null) => action,
      (true, true, 0) => 'Free $action',
      (true, true, final rate) => '$action · ₹$rate/min',
    };
    return FilledButton.tonalIcon(
      onPressed: showAvailability && available && !_openingSession
          ? () => _openSession(expert, type)
          : null,
      icon: Icon(chat ? Icons.chat_bubble_outline : Icons.phone_outlined),
      label: Text(label, textAlign: TextAlign.center),
    );
  }
}

class _ExpertHeader extends StatelessWidget {
  const _ExpertHeader({
    required this.expert,
    required this.showAvailability,
    this.profile,
  });

  final PujaExpert expert;
  final ExpertProfile? profile;
  final bool showAvailability;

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
          if (showAvailability)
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
