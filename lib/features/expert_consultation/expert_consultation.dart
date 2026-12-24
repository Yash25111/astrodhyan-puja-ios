import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../widgets/app_appbar.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_search_field.dart';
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
import 'presentation/home_expert_section.dart';

// Step 6: Use the same title on the home shortcut and the directory screen.
const _expertDirectoryTitle = 'Puja Experts';

/// Reusable entry point for the home screen or any other authenticated screen.
class ExpertConsultationEntry extends StatelessWidget {
  const ExpertConsultationEntry({super.key, this.experts = const []});

  final List<PujaExpert> experts;

  static bool get isSupported => ConsultationConnection.isSupported;

  @override
  Widget build(BuildContext context) {
    if (!isSupported) return const SizedBox.shrink();

    // Home experts · Step 8. View All opens the searchable directory.
    // Connect passes only the selected expert to the existing profile flow.
    void openDirectory() => Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const _ExpertDirectoryScreen()),
    );

    if (experts.isNotEmpty) {
      return HomeExpertSection(
        experts: experts,
        onViewAll: openDirectory,
        onConnect: (expert) => _showExpertProfile(context, expert),
      );
    }
    return AppCard(
      padding: EdgeInsets.zero,
      child: ListTile(
        leading: const Icon(Icons.support_agent),
        title: const Text(_expertDirectoryTitle),
        subtitle: const Text('Chat or call an expert for puja guidance'),
        trailing: const Icon(Icons.chevron_right),
        onTap: openDirectory,
      ),
    );
  }
}

// Home experts · Step 10. Both entry points pass the same summary to the
// profile, which loads current rates and availability by expert ID.
Future<void> _showExpertProfile(BuildContext context, PujaExpert expert) {
  final directory = context.read<ExpertDirectory>();
  return Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) =>
          ExpertProfileScreen(summary: expert, directory: directory),
    ),
  );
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

  // Step 1: Keep the typed text in a controller so the search field can clear it.
  // Store the normalized query separately for matching expert names.
  final _searchController = TextEditingController();
  String _searchQuery = '';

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
    // Step 2: Release the text controller when the user leaves the screen.
    _searchController.dispose();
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
    await _showExpertProfile(context, expert);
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
      appBar: AppAppBar(
        titleText: _expertDirectoryTitle,
        actions: [
          // Step 7: Put the wallet in the app bar. The same future supplies its
          // balance when it loads or refreshes.
          FutureBuilder<ExpertAccountPage<ExpertWalletEntry>>(
            future: _wallet,
            builder: (context, snapshot) => ExpertWalletAction(
              balance: snapshot.data?.balance,
              error: snapshot.hasError,
              onPressed: _openWallet,
              onRetry: _refreshWallet,
            ),
          ),
          // Step 8: Open the existing chat history screen from the chat icon.
          IconButton(
            tooltip: 'Chat history',
            icon: const Icon(Icons.chat_outlined),
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => ExpertChatHistoryScreen(repository: _account),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Step 3: Reuse the app's search field. Typing or clearing calls
            // onChanged, and setState rebuilds the list with the updated query.
            if (_directory.config.isConfigured)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: AppSearchField(
                  controller: _searchController,
                  hintText: 'Search experts by name',
                  onChanged: (value) {
                    setState(() {
                      _searchQuery = value.trim().toLowerCase();
                    });
                  },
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
                        // Step 4: Match any part of the name using the list
                        // already loaded by the FutureBuilder. An empty query
                        // shows every expert.
                        final matchingExperts = _searchQuery.isEmpty
                            ? experts
                            : experts
                                  .where(
                                    (expert) => expert.name
                                        .toLowerCase()
                                        .contains(_searchQuery),
                                  )
                                  .toList();
                        return RefreshIndicator(
                          onRefresh: _reloadExperts,
                          child: ListView.separated(
                            key: ValueKey(_searchQuery),
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.all(16),
                            // Step 5: Show the matching cards or one message.
                            // Keeping the message in the list allows refresh.
                            itemCount: matchingExperts.isEmpty
                                ? 1
                                : matchingExperts.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 12),
                            itemBuilder: (_, index) {
                              if (matchingExperts.isEmpty) {
                                return const ConsultationNotice(
                                  message: 'No experts match your search.',
                                );
                              }
                              final expert = matchingExperts[index];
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
