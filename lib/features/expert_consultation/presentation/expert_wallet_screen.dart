import 'package:flutter/material.dart';

import '../../../services/payment_service.dart';
import '../../../widgets/app_appbar.dart';
import '../../../widgets/app_card.dart';
import '../data/expert_account_repository.dart';
import '../domain/expert_account.dart';
import 'expert_account_widgets.dart';
import 'expert_recharge_screen.dart';

class ExpertWalletScreen extends StatefulWidget {
  const ExpertWalletScreen({
    super.key,
    required this.repository,
    this.createPaymentService,
  });

  final ExpertAccountRepository repository;
  final PaymentService Function()? createPaymentService;

  @override
  State<ExpertWalletScreen> createState() => _ExpertWalletScreenState();
}

class _ExpertWalletScreenState extends State<ExpertWalletScreen>
    with WidgetsBindingObserver {
  final _listKey = GlobalKey<ExpertPagedListState<ExpertWalletEntry>>();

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
    if (state == AppLifecycleState.resumed) _listKey.currentState?.reload();
  }

  Future<void> _recharge() async {
    final paid = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ExpertRechargeScreen(
          repository: widget.repository,
          storage: widget.repository.http.storage,
          createPaymentService: widget.createPaymentService,
        ),
      ),
    );
    if (!mounted) return;
    if (paid == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Payment received. Your balance updates after server confirmation.',
          ),
        ),
      );
    }
    await _listKey.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const AppAppBar(titleText: 'User wallet'),
    body: SafeArea(
      child: ExpertPagedList<ExpertWalletEntry>(
        key: _listKey,
        load: (page) => widget.repository.loadWallet(page: page),
        itemKey: (item) => item.id,
        emptyMessage: 'No wallet transactions yet.',
        errorMessage: 'Could not load your wallet.',
        headerBuilder: (context, page, loading, error) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ExpertWalletCard(
                balance: page?.balance,
                loading: loading && page == null,
                error: error != null && page == null,
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _recharge,
                icon: const Icon(Icons.add),
                label: const Text('Add money'),
              ),
              const SizedBox(height: 16),
              Text(
                'Wallet activity',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          ),
        ),
        itemBuilder: (context, item) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                item.isCredit ? Icons.south_west : Icons.north_east,
              ),
              title: Text(item.description),
              subtitle: item.createdAt == null
                  ? null
                  : Text(expertDate(item.createdAt)),
              trailing: Text(
                '${item.isCredit ? '+' : '−'}${expertMoney(item.amount)}',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: item.isCredit ? Colors.green.shade800 : null,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
