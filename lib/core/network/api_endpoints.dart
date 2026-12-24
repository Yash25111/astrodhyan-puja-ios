import 'api_exception.dart';

/// Single source for app API paths, server addresses and external service URLs.
/// Keep endpoint definitions and dynamic route construction in this file.
class ApiEndpoints {
  ApiEndpoints._();

  // Main app server and authentication/profile APIs.
  static const appOrigin = 'http://3.108.80.130:5001';
  static const baseUrl = '$appOrigin/api';
  static const publicAssetPath = '/public/';
  static const imageBaseUrl =
      'https://pub-f74779ae9f9d4d02aa3012572bca5709.r2.dev';
  // static const imageBaseUrl = '$appOrigin/public';
  static const login = '/user/auth/login';
  static const verifyOtp = '/user/auth/verify_otp';
  static const pujaHome = '/user/dashboard/getPujaHomePageData';
  static const puja = '/user/puja/';
  static const createPujaOrder = '/user/payment/create_puja_order';
  static const transactions = '/user/payment/puja_transactions';
  static const transactionDetails = '/user/payment/puja_transaction_details';
  static const submitReview = '/user/pujaReview/submit';
  static const profile = '/user/auth/profile';
  static const updateProfile = '/user/auth/update_profile';
  static const deleteProfile = '/user/auth/delete_profile';

  // Shop catalog, cart, delivery, and order history.
  static const shopCategories = '/user/category/';
  static const shopHome = '/user/category/home_categories_products';
  static const shopCart = '/user/cart';
  static const shopCartCount = '$shopCart/count';
  static const shopCartAdd = '$shopCart/add';
  static const shopCartUpdate = '$shopCart/update/';
  static const shopAddresses = '/user/address/';
  static const shopAddressStates = '${shopAddresses}states';
  static const shopAddressCities = '${shopAddresses}cities';
  static const shopPostalLookupUrl = 'https://api.postalpincode.in/pincode';
  static const shopDelivery = '/user/delivery/estimateCharges';
  static const shopCoupon = '/user/product/validateCoupon';
  static const createShopOrder = '/user/payment/create_product_order';
  static const shopOrders = '/user/payment/product_transactions';
  static const shopReview = '/user/productReview/submit';

  static String shopProducts(String id) =>
      '/user/product/byCategory/${Uri.encodeComponent(id)}';
  static String shopProduct(String id) =>
      '/user/product/${Uri.encodeComponent(id)}';
  static String shopCartRemove(String id) =>
      '$shopCart/remove/${Uri.encodeComponent(id)}';
  static String shopAddress(String id) =>
      '$shopAddresses${Uri.encodeComponent(id)}';
  static Uri shopPostalLocation(String pincode) =>
      Uri.parse('$shopPostalLookupUrl/${Uri.encodeComponent(pincode)}');
  static String shopOrderDetail(String transactionId, String productId) =>
      '/user/payment/getProductDetailsFromOrder/${Uri.encodeComponent(transactionId)}/${Uri.encodeComponent(productId)}';

  // Consultation REST endpoints use the same app server and API base.
  static const consultationOrigin = appOrigin;
  static const consultationApiPath = '/api';
  static const consultationBaseUrl = baseUrl;
  static const expertResourcePath = '/user/experts/';
  static const expertList = expertResourcePath;
  static const sharedExpertDirectoryPath = '$consultationApiPath$expertList';
  static const expertDirectoryUrl = String.fromEnvironment(
    'PUJA_EXPERT_DIRECTORY_URL',
    defaultValue: '$consultationBaseUrl$expertList',
  );
  // Chat/call sockets follow the same server as the app's REST base URL.
  static const consultationSocketUrl = baseUrl;
  static const socketIoPath = '/socket.io/';
  // Photo step 1: Enable the shared media upload route on the app server.
  static const consultationImageUploadUrl = String.fromEnvironment(
    'PUJA_EXPERT_IMAGE_UPLOAD_URL',
    defaultValue: '$consultationBaseUrl/media/upload',
  );

  // Authenticated account routes use the consultation server, including when
  // a deployment supplies a different expert-directory host/API prefix.
  static const walletHistory = '/user/transactions/walletHistory';
  static const chatConversations = '/user/experts/getUserChats';
  static const chatMessages = '/user/experts/chatList';
  static const rechargeOffers = '/user/recharge_offers';
  static const walletRecharge = '/user/transactions/recharge';
  static const expertReview = '/user/experts/addRatingAndReview';

  // Public location service and app links.
  static const locationSearchUrl = 'https://nominatim.openstreetmap.org/search';
  static const openStreetMapCopyrightUrl =
      'https://www.openstreetmap.org/copyright';
  static const termsPrivacyUrl = 'https://luxury-fox-213083.netlify.app/';

  static String pujaDetail(String id) => '$puja${Uri.encodeComponent(id)}';
  static String transactionDetail(String id) =>
      '$transactionDetails/${Uri.encodeComponent(id)}';

  static Uri expertProfile(String id, {required String directoryUrl}) {
    final directory = _consultationDirectory(directoryUrl);
    final segments = directory.pathSegments
        .where((segment) => segment.isNotEmpty)
        .toList();
    if (segments.isNotEmpty && segments.last == 'list') segments.removeLast();
    return Uri(
      scheme: directory.scheme,
      host: directory.host,
      port: directory.hasPort ? directory.port : null,
      pathSegments: [...segments, id],
    );
  }

  static String consultationAccount(
    String route, {
    required String directoryUrl,
  }) {
    final directory = _consultationDirectory(directoryUrl);
    final index = directory.path.lastIndexOf(expertResourcePath);
    if (index < 0) {
      throw const ApiException('Expert account API configuration is invalid.');
    }
    return Uri(
      scheme: directory.scheme,
      host: directory.host,
      port: directory.hasPort ? directory.port : null,
      path: '${directory.path.substring(0, index)}$route',
    ).toString();
  }

  static Uri _consultationDirectory(String value) {
    if (!isConsultationUrl(value)) {
      throw const ApiException('Expert account services are unavailable.');
    }
    return Uri.parse(value);
  }

  static bool isSecureUrl(String value) {
    final uri = Uri.tryParse(value);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty;
  }

  /// The configured app origin may serve consultation APIs and files over
  /// HTTP. Independent hosts still require HTTPS.
  static bool isConsultationUrl(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
      return false;
    }
    return uri.scheme == 'https' ||
        (uri.scheme == 'http' && uri.origin == Uri.parse(appOrigin).origin);
  }

  static bool isConsultationSocketUrl(String value) => isConsultationUrl(value);

  static String consultationSocketServer(String value) {
    final uri = Uri.parse(value);
    final base = Uri.parse(baseUrl);
    // The client interprets a URL path as a Socket.IO namespace. Strip only
    // the configured REST prefix; explicit custom namespaces remain supported.
    if (uri.origin == base.origin && uri.path == base.path) return uri.origin;
    return value;
  }

  /// Resolve app image paths and legacy app-server URLs against the R2
  /// image host. Keep absolute URLs from other providers unchanged.
  static String image(String? value) {
    final input = value?.trim() ?? '';
    if (input.isEmpty) return '';
    final uri = Uri.tryParse(input);
    if (uri == null) return '';
    if (uri.hasAuthority || uri.hasScheme) {
      if (!uri.hasAuthority || uri.userInfo.isNotEmpty) return '';
      final absolute = uri.hasScheme ? uri : uri.replace(scheme: 'https');
      if (absolute.scheme != 'https' && absolute.scheme != 'http') return '';
      if (absolute.origin != Uri.parse(appOrigin).origin) {
        return absolute.toString();
      }
    }
    final segments = uri.pathSegments.toList();
    while (segments.isNotEmpty && segments.first.isEmpty) {
      segments.removeAt(0);
    }
    if (segments.isNotEmpty && segments.first == 'public') {
      segments.removeAt(0);
    }
    if (segments.isEmpty || segments.every((segment) => segment.isEmpty)) {
      return '';
    }
    return Uri.parse(imageBaseUrl)
        .replace(
          pathSegments: segments,
          query: uri.hasQuery ? uri.query : null,
          fragment: uri.hasFragment ? uri.fragment : null,
        )
        .toString();
  }
}
