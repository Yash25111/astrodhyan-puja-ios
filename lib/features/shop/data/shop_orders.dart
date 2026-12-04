import 'shop_catalog.dart';

class ShopCartItem {
  ShopCartItem.fromJson(ShopJson json)
    : productId = shopText(json['productId']),
      name = shopText(json['name']),
      image = shopImage(json['img']),
      quantity = shopNumber(json['quantity'])?.toInt() ?? 0,
      stock = shopNumber(json['availableQuantity'])?.toInt(),
      listPrice = shopNumber(json['displayedPrice']),
      unitPrice =
          shopNumber(json['actualPrice']) ?? shopNumber(json['displayedPrice']),
      amount = shopNumber(json['subtotal']);

  final String productId;
  final String name;
  final String image;
  final int quantity;
  final int? stock;
  final num? unitPrice;
  final num? listPrice;
  final num? amount;

  num? get subtotal =>
      amount ?? (unitPrice == null ? null : unitPrice! * quantity);
}

class ShopCart {
  factory ShopCart.fromJson(ShopJson json) {
    final items = shopRows(json['items']).map(ShopCartItem.fromJson).toList();
    final summary = shopObject(json['summary']);
    final delivery = shopObject(summary['delivery']);
    final subtotal = shopNumber(summary['subtotal']);
    final saved = shopNumber(summary['savedAmount']);
    return ShopCart._(
      items: items,
      subtotal: subtotal,
      saved: saved,
      itemCount:
          shopNumber(summary['totalItems'])?.toInt() ??
          items.fold(0, (total, item) => total + item.quantity),
      mrpTotal:
          shopNumber(summary['mrpTotal']) ??
          (subtotal == null ? null : subtotal + (saved ?? 0)),
      gst: shopNumber(shopObject(summary['gst'])['amount']),
      total: shopNumber(summary['totalAmount']),
      shipping: delivery['freeDeliveryApplied'] == true
          ? 0
          : shopNumber(delivery['charge']),
      amountToFreeShipping: shopNumber(delivery['amountToFreeShipping']),
    );
  }

  const ShopCart._({
    required this.items,
    required this.subtotal,
    required this.saved,
    required this.itemCount,
    required this.mrpTotal,
    required this.gst,
    required this.total,
    required this.shipping,
    required this.amountToFreeShipping,
  });

  final List<ShopCartItem> items;
  final num? subtotal;
  final num? saved;
  final int itemCount;
  final num? mrpTotal;
  final num? gst;
  final num? total;
  final num? shipping;
  final num? amountToFreeShipping;
}

class ShopAddress {
  const ShopAddress({
    this.id = '',
    required this.name,
    required this.phone,
    this.alternatePhone = '',
    required this.line,
    this.landmark = '',
    required this.city,
    required this.state,
    required this.pincode,
    this.type = 'Home',
    this.isDefault = false,
  });

  factory ShopAddress.fromJson(ShopJson json) {
    final address = json['address'] is Map ? shopObject(json['address']) : json;
    return ShopAddress(
      id: shopText(json['_id']),
      name: shopText(json['name']),
      phone: shopText(json['mobileNumber']),
      alternatePhone: shopText(json['alternateNumber']),
      line: shopText(address['address']),
      landmark: shopText(address['landmark']),
      city: shopText(address['city']),
      state: shopText(address['state']),
      pincode: shopText(address['pincode']),
      type: shopText(json['addressType']),
      isDefault: json['isDefault'] == true,
    );
  }

  final String id;
  final String name;
  final String phone;
  final String alternatePhone;
  final String line;
  final String landmark;
  final String city;
  final String state;
  final String pincode;
  final String type;
  final bool isDefault;

  String get formatted => [
    line,
    landmark,
    city,
    state,
    pincode,
  ].where((part) => part.isNotEmpty).join(', ');

  ShopJson toJson() => {
    'name': name,
    'mobileNumber': phone,
    'alternateNumber': alternatePhone,
    'address': line,
    'landmark': landmark,
    'city': city,
    'state': state,
    'pincode': pincode,
    'addressType': type,
    'isDefault': isDefault,
  };
}

class ShopDelivery {
  factory ShopDelivery.fromJson(ShopJson json) {
    final charges = shopObject(json['customerCharges']);
    return ShopDelivery._(
      serviceable: json['serviceable'] == true,
      days: shopText(json['estimatedDays']),
      date: shopText(json['estimatedDate']),
      charge: charges['freeDelivery'] == true
          ? 0
          : shopNumber(charges['shipping']),
      amountToFreeShipping: shopNumber(
        charges['amountToFreeShipping'] ?? charges['amountOfFreeShipping'],
      ),
    );
  }

  const ShopDelivery._({
    required this.serviceable,
    required this.days,
    required this.date,
    required this.charge,
    required this.amountToFreeShipping,
  });

  final bool serviceable;
  final String days;
  final String date;
  final num? charge;
  final num? amountToFreeShipping;
}

class ShopCoupon {
  const ShopCoupon(this.code, this.discount, {this.percentage});

  final String code;
  final num discount;
  final num? percentage;
}

class ShopPaymentOrder {
  ShopPaymentOrder.fromJson(ShopJson json)
    : id = shopText(shopObject(json['order'])['id']),
      transactionId = shopText(json['transactionId']),
      key = shopText(json['key']),
      paise = shopNumber(shopObject(json['order'])['amount']),
      currency = shopText(shopObject(json['order'])['currency']),
      itemsAmount = shopNumber(shopObject(json['orderSummary'])['orderAmount']),
      gst = shopNumber(shopObject(json['orderSummary'])['gstAmount']),
      shipping = shopNumber(
        shopObject(json['orderSummary'])['shippingCharges'],
      );

  final String id;
  final String transactionId;
  final String key;
  final num? paise;
  final String currency;
  final num? itemsAmount;
  final num? gst;
  final num? shipping;

  bool get valid =>
      id.isNotEmpty &&
      paise != null &&
      paise! > 0 &&
      paise == paise!.round() &&
      (currency.isEmpty || currency == 'INR');
  num get total => paise! / 100;
}

class ShopOrderItem {
  ShopOrderItem.fromJson(ShopJson json)
    : productId = shopText(json['productId']),
      name = shopText(json['name']),
      image = shopImage(json['img']),
      quantity = shopNumber(json['quantity'])?.toInt(),
      total = shopNumber(json['finalPrice']) ?? shopNumber(json['totalPrice']),
      listPrice = shopNumber(json['displayedPrice']),
      unitPrice = shopNumber(json['actualPrice']),
      discount = shopNumber(json['discountAmount']),
      couponDiscount =
          shopNumber(json['CouponDiscountAmount']) ??
          shopNumber(json['couponDiscountAmount']),
      gst = shopNumber(json['gstAmount']),
      shipping = shopNumber(json['shippingCharge']),
      status = shopText(json['deliveryStatus']),
      estimatedDelivery = shopText(json['estimatedDelivery']),
      deliveredAt = shopText(json['deliveryDate']),
      rating = shopNumber(json['rating']),
      report = json['labReport'] == true
          ? shopObject(json['labReportData'])
          : const {},
      tracking = [
        for (final row in shopRows(json['deliveryHistory']))
          (
            status: shopText(row['status']),
            message: shopText(row['message']),
            date: shopText(row['changedAt']),
          ),
      ];

  final String productId;
  final String name;
  final String image;
  final int? quantity;
  final num? total;
  final num? listPrice;
  final num? unitPrice;
  final num? discount;
  final num? couponDiscount;
  final num? gst;
  final num? shipping;
  final String status;
  final String estimatedDelivery;
  final String deliveredAt;
  final num? rating;
  final ShopJson report;
  final List<({String status, String message, String date})> tracking;

  bool get canReview =>
      status.toUpperCase() == 'DELIVERED' && (rating ?? 0) <= 0;
}

class ShopOrder {
  ShopOrder.fromJson(ShopJson json)
    : recordId = shopText(json['_id']),
      transactionId = shopText(json['transactionId']),
      orderId = shopText(json['orderId']),
      status = shopText(json['status']),
      date = shopText(json['created_at']),
      product = ShopOrderItem.fromJson(shopObject(json['product']));

  final String recordId;
  final String transactionId;
  final String orderId;
  final String status;
  final String date;
  final ShopOrderItem product;

  String get detailId => recordId.isEmpty ? transactionId : recordId;
}

class ShopOrderDetails {
  ShopOrderDetails.fromJson(ShopJson json)
    : product = ShopOrderItem.fromJson(shopObject(json['mainProduct'])),
      otherItems = shopRows(
        json['otherItemsInOrder'],
      ).map(ShopOrderItem.fromJson).toList(),
      transactionId = shopText(shopObject(json['orderInfo'])['transactionId']),
      orderId = shopText(shopObject(json['orderInfo'])['orderId']),
      status = shopText(shopObject(json['orderInfo'])['status']),
      date = shopText(shopObject(json['orderInfo'])['orderDate']),
      address = ShopAddress.fromJson(
        shopObject(shopObject(json['orderInfo'])['shippingDetails']),
      );

  final ShopOrderItem product;
  final List<ShopOrderItem> otherItems;
  final String transactionId;
  final String orderId;
  final String status;
  final String date;
  final ShopAddress address;
}
