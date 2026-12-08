import 'consultation.dart';

/// A server page, shared by saved conversations, messages and wallet activity.
class ExpertAccountPage<T> {
  const ExpertAccountPage({
    required this.items,
    required this.page,
    required this.hasMore,
    this.balance,
  });

  final List<T> items;
  final int page;
  final bool hasMore;
  final num? balance;
}

class ExpertConversation {
  const ExpertConversation({
    required this.expert,
    required this.lastMessage,
    required this.unreadCount,
    this.updatedAt,
  });

  final PujaExpert expert;
  final String lastMessage;
  final int unreadCount;
  final DateTime? updatedAt;
}

class ExpertWalletEntry {
  const ExpertWalletEntry({
    required this.id,
    required this.amount,
    required this.isCredit,
    required this.description,
    this.createdAt,
  });

  final String id;
  final num amount;
  final bool isCredit;
  final String description;
  final DateTime? createdAt;
}

class ExpertRechargeOffer {
  const ExpertRechargeOffer({
    required this.id,
    required this.amount,
    required this.bonus,
    required this.label,
  });

  final String id;
  final int amount;
  final num bonus;
  final String label;
}

class ExpertRechargeOptions {
  const ExpertRechargeOptions({
    required this.offers,
    required this.gstPercent,
    required this.minimumAmount,
  });

  final List<ExpertRechargeOffer> offers;
  final num gstPercent;
  final int minimumAmount;
}

class ExpertRechargeOrder {
  const ExpertRechargeOrder({
    required this.id,
    required this.amount,
    required this.gst,
    required this.bonus,
    this.key = '',
  });

  final String id;
  final String key;
  final int amount;
  final num gst;
  final num bonus;
  num get total => amount + gst;
}
