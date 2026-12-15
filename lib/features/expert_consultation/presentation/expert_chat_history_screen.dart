import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../widgets/app_appbar.dart';
import '../../../widgets/app_card.dart';
import '../application/chat_audio_playback.dart';
import '../data/expert_account_repository.dart';
import '../data/expert_directory.dart';
import '../domain/consultation.dart';
import '../domain/expert_account.dart';
import 'consultation_message_bubble.dart';
import 'expert_account_widgets.dart';
import 'expert_profile_screen.dart';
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
                      expertChatDayLabel(item.updatedAt!.toLocal()),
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
    appBar: AppAppBar(
      titleText: expert.name,
      actions: [
        IconButton(
          tooltip: 'Expert profile',
          icon: const Icon(Icons.call,color: Colors.green,),
          onPressed: () => Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => ExpertProfileScreen(
                summary: expert,
                directory: context.read<ExpertDirectory>(),
              ),
            ),
          ),
        ),
      ],
    ),    body: SafeArea(
      child: Column(
        children: [
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('Saved conversation · Professional Puja Expert'),
          ),
          Expanded(
            child: ChangeNotifierProvider(
              create: (_) => ChatAudioPlayback(),
              child: ExpertPagedList<ConsultationMessage>(
                load: (page) => repository.loadMessages(expert.id, page: page),
                itemKey: (item) => item.id,
                reverse: true,
                compare: _compareMessages,
                emptyMessage: 'No saved messages in this conversation.',
                errorMessage: 'Could not load saved messages.',
                groupHeaderBuilder: (context, item, previous) {
                  final date = item.displayTime;
                  if (date == null ||
                      DateUtils.isSameDay(date, previous?.displayTime)) {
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
          ),
        ],
      ),
    ),
  );

  // Chat time step 3: Group saved messages by the same dates shown in the
  // bubbles. Within a day, keep the order of the original timestamps.
  static int _compareMessages(ConsultationMessage a, ConsultationMessage b) {
    final aDisplay = a.displayTime;
    final bDisplay = b.displayTime;
    if (aDisplay == null) return bDisplay == null ? 0 : 1;
    if (bDisplay == null) return -1;
    final dayOrder = DateUtils.dateOnly(
      bDisplay,
    ).compareTo(DateUtils.dateOnly(aDisplay));
    if (dayOrder != 0) return dayOrder;
    return (b.sentAt ?? bDisplay).compareTo(a.sentAt ?? aDisplay);
  }
}
