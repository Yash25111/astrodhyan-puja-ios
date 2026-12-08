import 'package:flutter/material.dart';

import '../../../core/storage/local_storage.dart';
import '../../../services/payment_service.dart';
import '../../../widgets/app_appbar.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/app_dialog.dart';
import '../data/expert_account_repository.dart';
import '../domain/expert_account.dart';
import 'expert_account_widgets.dart';
import 'expert_widgets.dart';

/// Reuses the app's iOS payment gateway. The server creates the Razorpay order
/// and credits the wallet after verification; the client never adds the money.
class ExpertRechargeScreen extends StatefulWidget {
  const ExpertRechargeScreen({
    super.key,
    required this.repository,
    required this.storage,
    this.createPaymentService,
  });

  final ExpertAccountRepository repository;
  final LocalStorage storage;
  final PaymentService Function()? createPaymentService;

  @override
  State<ExpertRechargeScreen> createState() => _ExpertRechargeScreenState();
}

class _ExpertRechargeScreenState extends State<ExpertRechargeScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  late Future<ExpertRechargeOptions> _options;
  ExpertRechargeOffer? _selected;
  PaymentService? _payment;
  bool _paying = false;

  @override
  void initState() {
    super.initState();
    _options = widget.repository.loadRechargeOptions();
  }

  @override
  void dispose() {
    _amount.dispose();
    _payment?.dispose();
    super.dispose();
  }

  Future<void> _pay() async {
    if (_paying || !_formKey.currentState!.validate()) return;
    final amount = int.parse(_amount.text.trim());
    setState(() {
      _paying = true;
    });
    try {
      final order = await widget.repository.createRecharge(
        amount: amount,
        offerId: _selected?.id ?? '',
      );
      if (!mounted) return;
      // Show the authoritative fees and bonus before opening native checkout.
      final approved = await AppDialog.show<bool>(
        context: context,
        builder: (dialogContext) => AppDialog(
          title: 'Review recharge',
          icon: Icons.receipt_long_outlined,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Recharge: ${expertMoney(order.amount)}'),
              Text('GST: ${expertMoney(order.gst)}'),
              Text('Bonus: ${expertMoney(order.bonus)}'),
              const Divider(),
              Text(
                'You pay: ${expertMoney(order.total)}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              Text('Wallet credit: ${expertMoney(order.amount + order.bonus)}'),
            ],
          ),
          actions: [
            AppDialogAction(
              label: 'Cancel',
              onPressed: () => Navigator.pop(dialogContext, false),
            ),
            AppDialogAction.primary(
              label: 'Pay now',
              onPressed: () => Navigator.pop(dialogContext, true),
            ),
          ],
        ),
      );
      if (approved != true || !mounted) return;
      final contact = await widget.storage.getString(LocalStorage.phone) ?? '';
      if (!mounted) return;
      _payment ??= widget.createPaymentService?.call() ?? PaymentService();
      final result = await _payment!.startCheckout(
        orderId: order.id,
        amountInRupees: order.total,
        contact: contact,
        key: const String.fromEnvironment(
          'PUJA_EXPERT_RAZORPAY_KEY',
          defaultValue: PaymentService.liveKey,
        ),
        description: 'Astrodhyaan wallet recharge',
      );
      if (result.paymentId.isEmpty || result.orderId != order.id) {
        throw const PaymentException(
          'Payment confirmation could not be matched. Please refresh your wallet.',
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is PaymentException
                  ? error.message
                  : expertAccountError(
                      error,
                      'Could not start the recharge. Please try again.',
                    ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _paying = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_paying,
    child: Scaffold(
      appBar: const AppAppBar(titleText: 'Add money'),
      body: SafeArea(
        child: FutureBuilder<ExpertRechargeOptions>(
          future: _options,
          builder: (context, snapshot) {
            if (!snapshot.hasData && !snapshot.hasError) {
              return const ConsultationNotice(
                message: 'Loading recharge options…',
                loading: true,
              );
            }
            if (snapshot.hasError) {
              return ConsultationNotice(
                message: expertAccountError(
                  snapshot.error,
                  'Could not load recharge options.',
                ),
                action: TextButton(
                  onPressed: () {
                    setState(() {
                      _options = widget.repository.loadRechargeOptions();
                    });
                  },
                  child: const Text('Try again'),
                ),
              );
            }
            final options = snapshot.data!;
            return Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    'Recharge your expert wallet',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Minimum ${expertMoney(options.minimumAmount)} · GST ${options.gstPercent}%',
                  ),
                  const SizedBox(height: 20),
                  TextFormField(
                    controller: _amount,
                    enabled: !_paying,
                    decoration: const InputDecoration(
                      labelText: 'Amount in rupees',
                      prefixText: '₹ ',
                    ),
                    keyboardType: TextInputType.number,
                    onChanged: (_) {
                      setState(() {
                        _selected = null;
                      });
                    },
                    validator: (value) {
                      final amount = int.tryParse(value?.trim() ?? '');
                      if (amount == null || amount < options.minimumAmount) {
                        return 'Enter at least ${expertMoney(options.minimumAmount)}.';
                      }
                      return null;
                    },
                  ),
                  if (options.offers.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    Text(
                      'Recharge offers',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    for (final offer in options.offers)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: AppCard(
                          padding: EdgeInsets.zero,
                          child: ListTile(
                            selected: _selected?.id == offer.id,
                            leading: Icon(
                              _selected?.id == offer.id
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_unchecked,
                            ),
                            title: Text(expertMoney(offer.amount)),
                            subtitle: Text(
                              [
                                if (offer.label.isNotEmpty) offer.label,
                                if (offer.bonus > 0)
                                  '${expertMoney(offer.bonus)} extra in wallet',
                              ].join(' · '),
                            ),
                            onTap: _paying
                                ? null
                                : () {
                                    setState(() {
                                      _selected = offer;
                                      _amount.text = '${offer.amount}';
                                    });
                                  },
                          ),
                        ),
                      ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: _paying ? null : _pay,
                    icon: _paying
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.lock_outline),
                    label: Text(_paying ? 'Processing…' : 'Review recharge'),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Your final payment and wallet credit are shown before checkout.',
                  ),
                ],
              ),
            );
          },
        ),
      ),
    ),
  );
}
