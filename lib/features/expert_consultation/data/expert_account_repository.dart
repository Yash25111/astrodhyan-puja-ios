import '../../../core/network/api_endpoints.dart';
import '../../../core/network/http_service.dart';
import '../consultation_debug.dart';
import '../domain/consultation.dart';
import '../domain/expert_account.dart';
import 'chat_message_timestamp.dart';
import 'chat_message_type.dart';
import 'expert_directory.dart';

/// Uses the consultation backend and the app's existing authenticated HTTP
/// client. Wallet balances are always read from the server, never calculated
/// from a payment callback or the visible transaction page.
class ExpertAccountRepository {
  const ExpertAccountRepository(this.http, this.config);

  final HttpService http;
  final ConsultationConfig config;

  String _endpoint(String route) => ApiEndpoints.consultationAccount(
    route,
    directoryUrl: config.directoryUrl,
  );

  Future<void> submitExpertReview({
    required String expertId,
    required int rating,
    required String review,
  }) async {
    await http.post(
      _endpoint(ApiEndpoints.expertReview),
      body: {'astrologer_id': expertId, 'rating': rating, 'review': review},
    );
  }

  Future<ExpertAccountPage<ExpertWalletEntry>> loadWallet({
    int page = 1,
  }) async {
    consultationDebug('Wallet', 'Loading wallet page=$page');
    final root = _map(
      await http.get(
        _endpoint(ApiEndpoints.walletHistory),
        query: {'page': page},
      ),
    );
    final data = _map(root['data']);
    final balance = _number(data['currentBalance']);
    final rows = data['walletHistory'];
    if (balance == null || rows is! List) {
      throw const FormatException('Invalid expert wallet response');
    }
    return _page(root, data, page, [
      for (final row in rows.whereType<Map>())
        ExpertWalletEntry(
          id: _text(row['_id']),
          amount: (_number(row['amount']) ?? 0).abs(),
          isCredit: [
            'credit',
            'recharge',
            'refund',
          ].contains(_text(row['transaction_type']).toLowerCase()),
          description: _cleanLabel(_text(row['description'])).isNotEmpty
              ? _cleanLabel(_text(row['description']))
              : (_text(row['call_type']) == 'chat'
                    ? 'Expert chat consultation'
                    : 'Wallet transaction'),
          createdAt: _date(row['timestamp']),
        ),
    ], balance: balance);
  }

  Future<ExpertAccountPage<ExpertConversation>> loadConversations({
    int page = 1,
  }) async {
    consultationDebug('History', 'Loading conversations page=$page');
    final root = _map(
      await http.get(
        _endpoint(ApiEndpoints.chatConversations),
        query: {'page': page},
      ),
    );
    final data = _map(root['data']);
    final rows = data['chatList'];
    if (rows is! List) throw const FormatException('Invalid chat history');
    final items = <ExpertConversation>[];
    for (final row in rows.whereType<Map>()) {
      final id = _text(
        row['expert_id'] ?? row['astrologer_id'] ?? row['user_id'],
      );
      if (id.isEmpty) continue;
      final last = _map(row['lastMessage']);
      final lastMessage = _text(last['message']);
      items.add(
        ExpertConversation(
          expert: PujaExpert(
            id: id,
            name: _text(row['name']).isEmpty
                ? 'Professional Puja Expert'
                : _text(row['name']),
            imageUrl: _imageUrl(row['profile_img']),
          ),
          lastMessage: switch (readChatMessageType(last)) {
            ConsultationMessageType.audio => 'Audio message',
            ConsultationMessageType.image => 'Photo',
            _ when lastMessage.startsWith(_legacyImagePrefix) => 'Photo',
            _ => lastMessage,
          },
          unreadCount: (_number(row['unreadCount']) ?? 0).toInt(),
          updatedAt: _date(last['timestamp']),
        ),
      );
    }
    return _page(root, data, page, items);
  }

  Future<ExpertAccountPage<ConsultationMessage>> loadMessages(
    String expertId, {
    int page = 1,
  }) async {
    consultationDebug('History', 'Loading saved messages page=$page');
    final root = _map(
      await http.get(
        _endpoint(ApiEndpoints.chatMessages),
        // This is the existing backend's wire key, also used by its socket.
        query: {'astrologer_id': expertId, 'page': page},
      ),
    );
    final rows = root['data'];
    if (rows is! List) throw const FormatException('Invalid saved messages');
    return _page(root, const {}, page, [
      for (final row in rows.whereType<Map>()) _savedMessage(row),
    ], continueWithoutPagination: rows.isNotEmpty);
  }

  // The reference app also stored image URLs with this protocol prefix.
  static const _legacyImagePrefix = 'astrodhyaanimage******#####@@@@%%%%';

  ConsultationMessage _savedMessage(Map row) {
    final raw = _text(row['message']);
    final type = readChatMessageType(row);
    final prefixedImage =
        type != ConsultationMessageType.audio &&
        raw.startsWith(_legacyImagePrefix);
    final timestamp = readChatMessageTimestamp(row);
    return ConsultationMessage(
      id: _text(row['_id']),
      content: prefixedImage
          ? raw.substring(_legacyImagePrefix.length).trim()
          : raw,
      isMine: _text(row['sender']).toLowerCase() == 'user',
      type: prefixedImage ? ConsultationMessageType.image : type,
      sentAt: timestamp?.sentAt,
      serverClockTime: timestamp?.serverClockTime,
    );
  }

  Future<ExpertRechargeOptions> loadRechargeOptions() async {
    final root = _map(await http.get(_endpoint(ApiEndpoints.rechargeOffers)));
    final rows = root['data'];
    if (rows is! List) throw const FormatException('Invalid recharge offers');
    final offers = <ExpertRechargeOffer>[];
    for (final row in rows.whereType<Map>()) {
      final amount = (_number(row['amount']) ?? 0).toInt();
      final id = _text(row['_id']);
      if (amount <= 0 || id.isEmpty) continue;
      final value = _number(row['bonusValue']) ?? 0;
      offers.add(
        ExpertRechargeOffer(
          id: id,
          amount: amount,
          bonus: row['bonusType'] == 'percent'
              ? (amount * value / 100).round()
              : row['bonusType'] == 'flat'
              ? value
              : 0,
          label: _cleanLabel(_text(row['couponName'])),
        ),
      );
    }
    return ExpertRechargeOptions(
      offers: offers,
      gstPercent: _number(root['gstPercent']) ?? 18,
      minimumAmount: (_number(root['minRechargeAmount']) ?? 25).toInt(),
    );
  }

  Future<ExpertRechargeOrder> createRecharge({
    required int amount,
    String offerId = '',
  }) async {
    final root = _map(
      await http.post(
        _endpoint(ApiEndpoints.walletRecharge),
        body: {'amount': '$amount', 'offerId': offerId},
      ),
    );
    final data = _map(root['data']);
    final id = _text(data['razorpayOrder']);
    final gst = _number(data['gst']);
    if (id.isEmpty || gst == null || gst < 0) {
      throw const FormatException('Invalid recharge order');
    }
    return ExpertRechargeOrder(
      id: id,
      key: _text(data['key'] ?? root['key']),
      amount: amount,
      gst: gst,
      bonus: _number(data['bonus']) ?? 0,
    );
  }

  ExpertAccountPage<T> _page<T>(
    Map root,
    Map data,
    int requestedPage,
    List<T> items, {
    num? balance,
    bool continueWithoutPagination = false,
  }) {
    final pagination = _map(data['pagination'] ?? root['pagination']);
    final page = (_number(pagination['currentPage']) ?? requestedPage).toInt();
    final total = _number(pagination['totalPages']);
    return ExpertAccountPage(
      items: items,
      page: page,
      hasMore: total == null ? continueWithoutPagination : page < total,
      balance: balance,
    );
  }

  String _imageUrl(dynamic value) {
    final path = _text(value);
    if (path.isEmpty) return '';
    if (ApiEndpoints.isConsultationUrl(path)) return path;
    if (Uri.tryParse(path)?.hasScheme ?? true) return '';
    final base = Uri.parse(config.directoryUrl);
    return base
        .replace(path: ApiEndpoints.publicAssetPath, query: '', fragment: '')
        .resolve(
          path.startsWith(ApiEndpoints.publicAssetPath)
              ? path
              : path.replaceFirst(RegExp(r'^/+'), ''),
        )
        .toString();
  }

  static Map _map(dynamic value) => value is Map ? value : const {};
  static String _text(dynamic value) => value?.toString().trim() ?? '';
  static num? _number(dynamic value) {
    final parsed = value is num ? value : num.tryParse(_text(value));
    return parsed != null && parsed.isFinite ? parsed : null;
  }

  static DateTime? _date(dynamic value) => DateTime.tryParse(_text(value));
  static String _cleanLabel(String value) => value.replaceAll(
    RegExp('astrologers?', caseSensitive: false),
    'Puja Expert',
  );
}
