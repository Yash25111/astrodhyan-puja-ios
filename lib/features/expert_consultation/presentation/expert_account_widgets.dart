import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/network/api_exception.dart';
import '../../../widgets/app_card.dart';
import '../domain/expert_account.dart';
import 'expert_widgets.dart';

String expertMoney(num amount) => NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: amount == amount.roundToDouble() ? 0 : 2,
).format(amount);

String expertDate(DateTime? date) => date == null
    ? ''
    : DateFormat('dd MMM yyyy, h:mm a', 'en_US').format(date.toLocal());

/// Calendar dates use the device's local day, including across daylight saving
/// changes. A chat displays this label once above the day's first message.
String expertChatDayLabel(DateTime date, {DateTime? now}) {
  final local = date.toLocal();
  final today = DateUtils.dateOnly((now ?? DateTime.now()).toLocal());
  if (DateUtils.isSameDay(local, today)) return 'Today';
  final yesterday = DateTime(today.year, today.month, today.day - 1);
  if (DateUtils.isSameDay(local, yesterday)) return 'Yesterday';
  return DateFormat('dd MMM yyyy', 'en_US').format(local);
}

String expertAccountError(Object? error, String fallback) =>
    error is ApiException && error.isUnauthorized
    ? 'Please sign in again to view your expert account.'
    : fallback;

/// Equal-width account buttons share one row above the expert list.
class ExpertAccountActions extends StatelessWidget {
  const ExpertAccountActions({
    super.key,
    required this.balance,
    required this.onWallet,
    required this.onHistory,
    required this.onRetry,
    this.loading = false,
    this.error = false,
  });

  final num? balance;
  final bool loading;
  final bool error;
  final VoidCallback onWallet;
  final VoidCallback onHistory;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final style = OutlinedButton.styleFrom(
      foregroundColor: colors.primary,
      backgroundColor: colors.surface,
      side: BorderSide(color: colors.primary.withValues(alpha: 0.45)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      minimumSize: const Size(0, 64),
    );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: onWallet,
              style: style,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('User wallet', textAlign: TextAlign.center),
                  const SizedBox(height: 2),
                  Text(
                    error
                        ? 'Balance unavailable'
                        : loading || balance == null
                        ? 'Loading…'
                        : expertMoney(balance!),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (error)
            IconButton(
              tooltip: 'Retry wallet balance',
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 18),
            ),
          const SizedBox(width: 12),
          Expanded(
            child: OutlinedButton(
              onPressed: onHistory,
              style: style,
              child: const Text('Chat history', textAlign: TextAlign.center),
            ),
          ),
        ],
      ),
    );
  }
}

/// The full wallet screen uses a larger balance card.
/// A missing balance is shown explicitly; it never masquerades as a zero wallet.
class ExpertWalletCard extends StatelessWidget {
  const ExpertWalletCard({
    super.key,
    required this.balance,
    this.loading = false,
    this.error = false,
    this.onTap,
    this.onRetry,
  });

  final num? balance;
  final bool loading;
  final bool error;
  final VoidCallback? onTap;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AppCard(
      padding: EdgeInsets.zero,
      color: colors.primaryContainer,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Icon(
          Icons.account_balance_wallet_outlined,
          color: colors.onPrimaryContainer,
        ),
        title: const Text('User wallet'),
        subtitle: Text(
          error
              ? 'Balance unavailable'
              : loading
              ? 'Loading balance…'
              : expertMoney(balance!),
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: colors.onPrimaryContainer,
          ),
        ),
        trailing: error && onRetry != null
            ? IconButton(
                tooltip: 'Retry wallet balance',
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
              )
            : onTap == null
            ? null
            : const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}

/// Handles refresh, retry and incremental pages without clearing already loaded
/// records on a failed request. Keys deduplicate overlapping server pages.
class ExpertPagedList<T> extends StatefulWidget {
  const ExpertPagedList({
    super.key,
    required this.load,
    required this.itemKey,
    required this.itemBuilder,
    required this.emptyMessage,
    required this.errorMessage,
    this.headerBuilder,
    this.groupHeaderBuilder,
    this.reverse = false,
    this.compare,
  });

  final Future<ExpertAccountPage<T>> Function(int page) load;
  final String Function(T item) itemKey;
  final Widget Function(BuildContext context, T item) itemBuilder;

  /// The previous item is the earlier neighbour in visual reading order.
  /// Looking across all loaded pages keeps a group header from repeating when
  /// an older page contains more records from the same day.
  final Widget? Function(BuildContext context, T item, T? previousItem)?
  groupHeaderBuilder;
  final Widget Function(
    BuildContext context,
    ExpertAccountPage<T>? page,
    bool loading,
    Object? error,
  )?
  headerBuilder;
  final String emptyMessage;
  final String errorMessage;
  final bool reverse;
  final Comparator<T>? compare;

  @override
  State<ExpertPagedList<T>> createState() => ExpertPagedListState<T>();
}

class ExpertPagedListState<T> extends State<ExpertPagedList<T>> {
  ExpertAccountPage<T>? _page;
  final _items = <T>[];
  Object? _error;
  bool _loading = false;
  bool _failedRefresh = false;
  bool _refreshQueued = false;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() => _fetch(refresh: true);

  Future<void> _fetch({bool refresh = false}) async {
    if (_loading) {
      _refreshQueued = _refreshQueued || refresh;
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.load(refresh ? 1 : (_page?.page ?? 0) + 1);
      if (!mounted) return;
      final oldKeys = _items.map(widget.itemKey).toSet();
      final merged = <String, T>{
        if (!refresh)
          for (final item in _items) widget.itemKey(item): item,
        for (final item in result.items) widget.itemKey(item): item,
      };
      setState(() {
        _items
          ..clear()
          ..addAll(merged.values);
        if (widget.compare != null) _items.sort(widget.compare);
        // Some message APIs omit pagination. Stop when a page contributes no
        // new IDs, including servers that ignore the page query parameter.
        final madeProgress =
            refresh ||
            result.items.any((item) => !oldKeys.contains(widget.itemKey(item)));
        _page = ExpertAccountPage(
          items: List.unmodifiable(_items),
          page: result.page,
          hasMore: madeProgress && result.hasMore,
          balance: result.balance,
        );
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _failedRefresh = refresh;
          _error = error;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
        if (_refreshQueued) {
          _refreshQueued = false;
          _fetch(refresh: true);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (widget.headerBuilder != null)
          widget.headerBuilder!(context, _page, _loading, _error),
        if (_loading) const LinearProgressIndicator(),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.center,
              children: [
                Text(expertAccountError(_error, widget.errorMessage)),
                TextButton(
                  onPressed: _loading
                      ? null
                      : () => _fetch(refresh: _page == null || _failedRefresh),
                  child: const Text('Try again'),
                ),
              ],
            ),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: reload,
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              reverse: widget.reverse,
              itemCount: _items.isEmpty
                  ? 1
                  : _items.length + (_page?.hasMore == true ? 1 : 0),
              itemBuilder: (context, index) {
                if (_items.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 48),
                    child: ConsultationNotice(
                      message: _loading
                          ? 'Loading…'
                          : _error == null
                          ? widget.emptyMessage
                          : 'Pull to refresh.',
                    ),
                  );
                }
                if (index == _items.length) {
                  return Center(
                    child: TextButton.icon(
                      onPressed: _loading ? null : _fetch,
                      icon: const Icon(Icons.expand_more),
                      label: Text(
                        widget.reverse ? 'Load older messages' : 'Load more',
                      ),
                    ),
                  );
                }
                final item = _items[index];
                final previousIndex = widget.reverse ? index + 1 : index - 1;
                final previous =
                    previousIndex >= 0 && previousIndex < _items.length
                    ? _items[previousIndex]
                    : null;
                final header = widget.groupHeaderBuilder?.call(
                  context,
                  item,
                  previous,
                );
                final child = widget.itemBuilder(context, item);
                return header == null
                    ? child
                    : Column(children: [header, child]);
              },
            ),
          ),
        ),
      ],
    );
  }
}
