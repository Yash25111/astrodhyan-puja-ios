import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../widgets/app_appbar.dart';
import '../../widgets/app_card.dart';
import 'data/expert_directory.dart';
import 'data/expert_account_repository.dart';
import 'domain/expert_account.dart';
import 'presentation/expert_account_widgets.dart';
import 'presentation/expert_chat_history_screen.dart';
import 'presentation/expert_wallet_screen.dart';
import 'domain/consultation.dart';
import 'presentation/consultation_connection.dart';
import 'presentation/expert_profile_screen.dart';
import 'presentation/expert_widgets.dart';

/// Reusable entry point for the home screen or any other authenticated screen.
class ExpertConsultationEntry extends StatelessWidget {
  const ExpertConsultationEntry({super.key});

  static bool get isSupported => ConsultationConnection.isSupported;

  @override
  Widget build(BuildContext context) {
    if (!isSupported) return const SizedBox.shrink();
    return AppCard(
      padding: EdgeInsets.zero,
      child: ListTile(
        leading: const Icon(Icons.support_agent),
        title: const Text('Professional Puja Experts'),
        subtitle: const Text('Chat or call an expert for puja guidance'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (_) => const _ExpertDirectoryScreen()),
        ),
      ),
    );
  }
}

class _ExpertDirectoryScreen extends StatefulWidget {
  const _ExpertDirectoryScreen();

  @override
  State<_ExpertDirectoryScreen> createState() => _ExpertDirectoryScreenState();
}

class _ExpertDirectoryScreenState extends State<_ExpertDirectoryScreen>
    with WidgetsBindingObserver {
  late final ExpertDirectory _directory;
  late Future<List<PujaExpert>> _experts;
  late final ExpertAccountRepository _account;
  late Future<ExpertAccountPage<ExpertWalletEntry>> _wallet;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _directory = context.read<ExpertDirectory>();
    if (_directory.config.isConfigured) _experts = _directory.load();
    _account = ExpertAccountRepository(_directory.http, _directory.config);
    _wallet = _account.loadWallet();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshWallet();
  }

  Future<void> _refreshWallet() async {
    if (!mounted) return;
    final next = _account.loadWallet();
    setState(() {
      _wallet = next;
    });
    try {
      await next;
    } catch (_) {
      // The wallet shortcut offers a retry.
    }
  }

  Future<void> _openWallet() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ExpertWalletScreen(repository: _account),
      ),
    );
    if (mounted) await _refreshWallet();
  }

  Future<void> _openExpert(PujaExpert expert) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            ExpertProfileScreen(summary: expert, directory: _directory),
      ),
    );
    if (mounted) await _refreshWallet();
  }

  Future<void> _reloadExperts() async {
    _refreshWallet();
    final refreshed = _directory.load();
    setState(() {
      _experts = refreshed;
    });
    try {
      await refreshed;
    } catch (_) {
      // The FutureBuilder displays the error and allows another retry.
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppAppBar(titleText: 'Professional Puja Experts'),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: FutureBuilder<ExpertAccountPage<ExpertWalletEntry>>(
                future: _wallet,
                builder: (context, snapshot) => ExpertAccountActions(
                  balance: snapshot.data?.balance,
                  loading: !snapshot.hasData && !snapshot.hasError,
                  error: snapshot.hasError,
                  onWallet: _openWallet,
                  onRetry: _refreshWallet,
                  onHistory: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) =>
                          ExpertChatHistoryScreen(repository: _account),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: !_directory.config.isConfigured
                  ? const ConsultationNotice(
                      message: 'Expert consultations are unavailable.',
                    )
                  : FutureBuilder<List<PujaExpert>>(
                      future: _experts,
                      builder: (context, snapshot) {
                        if (snapshot.connectionState != ConnectionState.done &&
                            !snapshot.hasData) {
                          return const ConsultationNotice(
                            message: 'Loading Puja Experts…',
                            loading: true,
                          );
                        }
                        if (snapshot.hasError) {
                          return ConsultationNotice(
                            message: 'Could not load Puja Experts.',
                            action: TextButton(
                              onPressed: _reloadExperts,
                              child: const Text('Try again'),
                            ),
                          );
                        }
                        final experts = snapshot.data ?? [];
                        if (experts.isEmpty) {
                          return const ConsultationNotice(
                            message: 'No Puja Experts available.',
                          );
                        }
                        return RefreshIndicator(
                          onRefresh: _reloadExperts,
                          child: ListView.separated(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.all(16),
                            itemCount: experts.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 12),
                            itemBuilder: (_, index) {
                              final expert = experts[index];
                              return ExpertAvailabilityBuilder(
                                expert: expert,
                                builder: (context, current) => AppCard(
                                  padding: EdgeInsets.zero,
                                  child: ListTile(
                                    leading: ExpertAvatar(expert: current),
                                    title: Text(current.name),
                                    subtitle: Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Wrap(
                                        spacing: 12,
                                        runSpacing: 4,
                                        children: [
                                          ExpertAvailabilityLabel(
                                            expert: current,
                                            type: ConsultationType.chat,
                                          ),
                                          ExpertAvailabilityLabel(
                                            expert: current,
                                            type: ConsultationType.voice,
                                          ),
                                        ],
                                      ),
                                    ),
                                    trailing: const Icon(Icons.chevron_right),
                                    onTap: () => _openExpert(current),
                                  ),
                                ),
                              );
                            },
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
