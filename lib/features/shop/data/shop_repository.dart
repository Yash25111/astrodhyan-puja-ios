import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/http_service.dart';
import 'shop_catalog.dart';
import 'shop_orders.dart';

export 'shop_catalog.dart';
export 'shop_orders.dart';

class ShopRepository {
  ShopRepository(this._http, {http.Client? postalClient})
    : _postalClient = postalClient;

  final HttpService _http;
  final http.Client? _postalClient;
  final _cartWrites = <String, Future<void>>{};

  Future<ShopCatalog> catalog() async =>
      ShopCatalog.fromJson(_response(await _http.get(ApiEndpoints.shopHome)));

  Future<List<ShopCategory>> categories({String search = ''}) async {
    final response = _response(
      await _http.get(
        ApiEndpoints.shopCategories,
        query: {if (search.trim().isNotEmpty) 'search': search.trim()},
      ),
    );
    return shopRows(response['categoryData'])
        .map(ShopCategory.fromJson)
        .where((category) => category.id.isNotEmpty && category.name.isNotEmpty)
        .toList();
  }

  Future<ShopPage<ShopProduct>> products(
    String categoryId, {
    required int page,
    String search = '',
  }) async {
    final response = _response(
      await _http.get(
        ApiEndpoints.shopProducts(categoryId),
        query: {
          'page': page,
          if (search.trim().isNotEmpty) 'search': search.trim(),
        },
      ),
    );
    return ShopPage(
      ShopProduct.fromRows(response['productData']),
      pagination: shopObject(response['pagination']),
      requestedPage: page,
    );
  }

  Future<ShopProductDetails> product(String id) async {
    final response = _response(await _http.get(ApiEndpoints.shopProduct(id)));
    final details = ShopProductDetails.fromJson(shopObject(response['data']));
    if (details.product.id.isEmpty) {
      throw const ApiException('This product is unavailable.');
    }
    return details;
  }

  Future<int> cartCount() async =>
      shopNumber(
        _response(await _http.get(ApiEndpoints.shopCartCount))['totalItems'],
      )?.toInt() ??
      0;

  Future<ShopCart> cart() async => ShopCart.fromJson(
    shopObject(_response(await _http.get(ApiEndpoints.shopCart))['cart']),
  );

  Future<ShopCart> cartAfterUpdates() async {
    await Future.wait(_cartWrites.values);
    return cart();
  }

  Future<void> add(ShopProduct product, int quantity) => _writeCartItem(
    product.id,
    () async {
      final currentCart = await cart();
      final matchingItem = currentCart.items
          .where((item) => item.productId == product.id)
          .firstOrNull;
      final stock = matchingItem?.stock ?? product.stock;
      if ((matchingItem?.quantity ?? 0) + quantity > stock) {
        throw ApiException(
          stock <= 0 ? 'Out of stock.' : 'Out of stock. Only $stock available.',
        );
      }
      await _http.post(
        ApiEndpoints.shopCartAdd,
        body: {'productId': product.id, 'quantity': quantity},
      );
    },
  );

  Future<void> updateQuantity(String id, int quantity) =>
      _writeCartItem(id, () async {
        await _http.put(
          ApiEndpoints.shopCartUpdate,
          body: {'productId': id, 'quantity': quantity},
        );
      });

  Future<void> remove(String id) => _writeCartItem(id, () async {
    await _http.delete(ApiEndpoints.shopCartRemove(id));
  });

  Future<void> _writeCartItem(String id, Future<void> Function() write) async {
    final previous = _cartWrites[id];
    final completed = Completer<void>();
    _cartWrites[id] = completed.future;
    try {
      if (previous != null) await previous;
      await write();
    } finally {
      completed.complete();
      if (identical(_cartWrites[id], completed.future)) _cartWrites.remove(id);
    }
  }

  Future<List<ShopAddress>> addresses() async =>
      shopRows(
            _response(await _http.get(ApiEndpoints.shopAddresses))['addresses'],
          )
          .map(ShopAddress.fromJson)
          .where((address) => address.id.isNotEmpty)
          .toList();

  Future<List<({String name, String code})>> addressStates() async {
    final response = _response(await _http.get(ApiEndpoints.shopAddressStates));
    return [
      for (final row in shopRows(response['data']))
        if (shopText(row['name']).isNotEmpty &&
            shopText(row['isoCode']).isNotEmpty)
          (name: shopText(row['name']), code: shopText(row['isoCode'])),
    ];
  }

  Future<List<String>> addressCities(String stateCode) async {
    final response = _response(
      await _http.get(
        ApiEndpoints.shopAddressCities,
        query: {'stateCode': stateCode},
      ),
    );
    return {
      for (final row in shopRows(response['data']))
        if (shopText(row['name']).isNotEmpty) shopText(row['name']),
    }.toList();
  }

  Future<({String state, String city})?> addressLocation(String pincode) async {
    final uri = ApiEndpoints.shopPostalLocation(pincode);
    final response = await (_postalClient?.get(uri) ?? http.get(uri)).timeout(
      _http.timeout,
    );
    if (response.statusCode != 200) {
      throw const ApiException('The PIN code lookup is unavailable.');
    }
    for (final result in shopRows(jsonDecode(response.body))) {
      if (result['Status'] != 'Success') continue;
      for (final office in shopRows(result['PostOffice'])) {
        final state = shopText(office['State']);
        final city = shopText(office['District']);
        if (state.isNotEmpty && city.isNotEmpty) {
          return (state: state, city: city);
        }
      }
    }
    return null;
  }

  Future<void> saveAddress(ShopAddress address) async {
    if (address.id.isEmpty) {
      await _http.post(ApiEndpoints.shopAddresses, body: address.toJson());
    } else {
      await _http.put(
        ApiEndpoints.shopAddress(address.id),
        body: address.toJson(),
      );
    }
  }

  Future<void> removeAddress(String id) async {
    await _http.delete(ApiEndpoints.shopAddress(id));
  }

  Future<ShopDelivery> delivery(String pincode) async => ShopDelivery.fromJson(
    _response(
      await _http.get(
        ApiEndpoints.shopDelivery,
        query: {'pincode': pincode},
        auth: false,
      ),
    ),
  );

  Future<ShopCoupon> coupon(String code, num subtotal) async {
    final response = _response(
      await _http.post(
        ApiEndpoints.shopCoupon,
        body: {'code': code, 'subtotal': subtotal},
      ),
    );
    final discount = shopNumber(response['discount']);
    if (discount == null || discount < 0) {
      throw const ApiException('The coupon discount is unavailable.');
    }
    final coupon = shopObject(response['coupon']);
    final appliedCode = shopText(coupon['code']);
    return ShopCoupon(
      appliedCode.isEmpty ? code : appliedCode,
      discount,
      percentage: shopText(coupon['discountType']).toUpperCase() == 'PERCENTAGE'
          ? shopNumber(coupon['discountValue'])
          : null,
    );
  }

  Future<ShopPaymentOrder> createOrder({
    required String addressId,
    String? productId,
    int quantity = 1,
    String? coupon,
  }) async {
    final response = _response(
      await _http.post(
        ApiEndpoints.createShopOrder,
        body: {
          'addressId': addressId,
          'fromCart': productId == null,
          if (productId != null)
            'products': [
              {'productId': productId, 'quantity': quantity},
            ],
          'couponCode': ?coupon,
        },
      ),
    );
    final order = ShopPaymentOrder.fromJson(response);
    if (!order.valid) {
      throw const ApiException('The server did not return a payable order.');
    }
    return order;
  }

  Future<ShopPage<ShopOrder>> orders(int page) async {
    final response = _response(
      await _http.get(ApiEndpoints.shopOrders, query: {'page': page}),
    );
    return ShopPage(
      shopRows(response['transactions']).map(ShopOrder.fromJson).toList(),
      pagination: shopObject(response['pagination']),
      requestedPage: page,
    );
  }

  Future<ShopOrderDetails> orderDetails(
    String transactionId,
    String productId,
  ) async {
    final response = _response(
      await _http.get(ApiEndpoints.shopOrderDetail(transactionId, productId)),
    );
    final details = ShopOrderDetails.fromJson(response);
    if (details.product.productId.isEmpty) {
      throw const ApiException('The order details are unavailable.');
    }
    return details;
  }

  Future<void> submitReview({
    required String transactionId,
    required String productId,
    required int rating,
    required String review,
  }) async {
    await _http.post(
      ApiEndpoints.shopReview,
      body: {
        'transactionId': transactionId,
        'productId': productId,
        'rating': rating,
        'review': review,
      },
    );
  }

  ShopJson _response(Object? response) {
    if (response is ShopJson) return response;
    throw const ApiException('The shop returned an unexpected response.');
  }
}
