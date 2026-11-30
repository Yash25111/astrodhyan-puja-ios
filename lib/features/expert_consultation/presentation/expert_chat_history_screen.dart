import 'package:flutter/material.dart';

import '../../../widgets/app_appbar.dart';
import '../../../widgets/app_card.dart';
import '../data/expert_account_repository.dart';
import '../domain/consultation.dart';
import '../domain/expert_account.dart';
import 'consultation_message_bubble.dart';
import 'expert_account_widgets.dart';
import 'expert_widgets.dart';

class ExpertChatHistoryScreen extends StatefulWidget {
  const ExpertChatHistoryScreen({super.key, required this.repository});

  final ExpertAccountRepository repository;

  @override
  State<ExpertChatHistoryScreen> createState() =>
      _ExpertChatHistoryScreenState();
}

class _ExpertChatHistoryScreenState extends State<ExpertChatHistoryScreen> {
  final _listKey = GlobalKey<ExpertPagedListState<ExpertConversation>>();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const AppAppBar(titleText: 'Chat history'),
    body: SafeArea(
      child: ExpertPagedList<ExpertConversation>(
        key: _listKey,
        load: (page) => widget.repository.loadConversations(page: page),
        itemKey: (item) => item.expert.id,
        emptyMessage: 'Your conversations with Puja Experts will appear here.',
        errorMessage: 'Could not load chat history.',
        itemBuilder: (context, item) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: AppCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 8,
              ),
              leading: ExpertAvatar(expert: item.expert),
              title: Text(item.expert.name),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.lastMessage.isEmpty
                        ? 'View saved conversation'
                        : item.lastMessage,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (item.updatedAt != null)
                    Text(
                      expertChatDayLabel(item.updatedAt!),
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                ],
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                await Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => ExpertChatTranscriptScreen(
                      repository: widget.repository,
                      expert: item.expert,
                    ),
                  ),
                );
                if (mounted) await _listKey.currentState?.reload();
              },
            ),
          ),
        ),
      ),
    ),
  );
}

/// Reading a saved transcript does not create a socket consultation or start
/// billing. New consultations still go through the expert profile and form.
class ExpertChatTranscriptScreen extends StatelessWidget {
  const ExpertChatTranscriptScreen({
    super.key,
    required this.repository,
    required this.expert,
  });

  final ExpertAccountRepository repository;
  final PujaExpert expert;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppAppBar(titleText: expert.name),
    body: SafeArea(
      child: Column(
        children: [
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('Saved conversation · Professional Puja Expert'),
          ),
          Expanded(
            child: ExpertPagedList<ConsultationMessage>(
              load: (page) => repository.loadMessages(expert.id, page: page),
              itemKey: (item) => item.id,
              reverse: true,
              compare: (a, b) => (b.sentAt ?? DateTime(1970)).compareTo(
                a.sentAt ?? DateTime(1970),
              ),
              emptyMessage: 'No saved messages in this conversation.',
              errorMessage: 'Could not load saved messages.',
              groupHeaderBuilder: (context, item, previous) {
                final date = item.sentAt?.toLocal();
                if (date == null ||
                    DateUtils.isSameDay(date, previous?.sentAt?.toLocal())) {
                  return null;
                }
                return Padding(
                  padding: const EdgeInsets.fromLTRB(0, 12, 0, 16),
                  child: Text(
                    expertChatDayLabel(date),
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                );
              },
              itemBuilder: (context, item) =>
                  ConsultationMessageBubble(message: item),
            ),
          ),
        ],
      ),
    ),
  );
}
