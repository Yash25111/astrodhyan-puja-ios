import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:puja_experts/core/network/api_endpoints.dart';
import 'package:puja_experts/core/network/http_service.dart';
import 'package:puja_experts/core/storage/local_storage.dart';
import 'package:puja_experts/features/expert_consultation/data/expert_account_repository.dart';
import 'package:puja_experts/features/expert_consultation/data/expert_directory.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(
    () => SharedPreferences.setMockInitialValues({
      LocalStorage.accessToken: 'test-token',
    }),
  );

  test(
    'wallet uses the consultation host, bearer token, server balance and pagination',
    () async {
      final repository = _repository((request) async {
        expect(
          request.url.toString(),
          'http://3.108.80.130:5001/api/user/transactions/walletHistory?page=2',
        );
        expect(request.headers['Authorization'], 'Bearer test-token');
        return _response({
          'data': {
            'currentBalance': '155.75',
            'walletHistory': [
              {
                '_id': 'credit-1',
                'transaction_type': 'credit',
                'amount': 100,
                'description': 'Recharge',
                'timestamp': '2026-11-23T10:00:00Z',
              },
              {
                '_id': 'debit-1',
                'transaction_type': 'debit',
                'amount': '12.50',
                'description': 'Chat with astrologer',
                'timestamp': 'bad date',
              },
            ],
          },
          'pagination': {'currentPage': 2, 'totalPages': 3},
        });
      });
      final wallet = await repository.loadWallet(page: 2);
      expect(wallet.balance, 155.75);
      expect(wallet.items.first.isCredit, isTrue);
      expect(wallet.items.last.isCredit, isFalse);
      expect(wallet.items.last.amount, 12.5);
      expect(wallet.items.last.description, 'Chat with Puja Expert');
      expect(wallet.items.last.createdAt, isNull);
      expect(wallet.hasMore, isTrue);
    },
  );

  test(
    'account routes preserve a custom consultation host, port and API prefix',
    () async {
      final repository = _repository(
        (request) async {
          expect(
            request.url.toString(),
            'https://experts.example.com:8443/company/v2/user/transactions/walletHistory?page=3',
          );
          expect(request.url.fragment, isEmpty);
          expect(request.headers['Authorization'], 'Bearer test-token');
          return _response({
            'data': {'currentBalance': 17.5, 'walletHistory': []},
            'pagination': {'currentPage': 3, 'totalPages': 3},
          });
        },
        config: const ConsultationConfig(
          directoryUrl:
              'https://experts.example.com:8443/company/v2/user/experts/list?region=in#catalog',
        ),
      );
      final wallet = await repository.loadWallet(page: 3);
      expect(wallet.balance, 17.5);
      expect(wallet.hasMore, isFalse);
    },
  );

  test('malformed wallet cannot silently become a zero balance', () async {
    final repository = _repository(
      (_) async => _response({
        'data': {'walletHistory': []},
      }),
    );
    await expectLater(repository.loadWallet(), throwsFormatException);
  });

  test(
    'chat list and transcript preserve server IDs, timestamps and message ownership',
    () async {
      final repository = _repository((request) async {
        if (request.url.path.endsWith('getUserChats')) {
          return _response({
            'data': {
              'chatList': [
                {
                  'astrologer_id': 'expert-1',
                  'name': 'Expert One',
                  'profile_img': 'uploads/one.jpg',
                  'unreadCount': 2,
                  'lastMessage': {
                    'message': 'Photo URL',
                    'messageType': 'image',
                    'timestamp': '2026-11-23T10:00:00Z',
                  },
                },
              ],
              'pagination': {'currentPage': 1, 'totalPages': 2},
            },
          });
        }
        expect(request.url.queryParameters, {
          'astrologer_id': 'expert-1',
          'page': '2',
        });
        return _response({
          'data': [
            {
              '_id': 'm1',
              'sender': 'user',
              'message': 'My question',
              'timestamp': '2026-11-23T10:00:00Z',
            },
            {
              '_id': 'm2',
              'sender': 'astrologer',
              'message':
                  'astrodhyaanimage******#####@@@@%%%%https://example.com/photo.jpg',
              'message_type': 'image',
            },
          ],
          'pagination': {'currentPage': 2, 'totalPages': 2},
        });
      });
      final chats = await repository.loadConversations();
      expect(chats.hasMore, isTrue);
      expect(chats.items.single.expert.id, 'expert-1');
      expect(
        chats.items.single.expert.imageUrl,
        '${ApiEndpoints.imageBaseUrl}/uploads/one.jpg',
      );
      expect(chats.items.single.lastMessage, 'Photo');
      final messages = await repository.loadMessages('expert-1', page: 2);
      expect(messages.hasMore, isFalse);
      expect(messages.items.first.isMine, isTrue);
      expect(messages.items.last.isMine, isFalse);
      expect(messages.items.last.isImage, isTrue);
      expect(messages.items.last.content, 'https://example.com/photo.jpg');
      expect(messages.items.first.sentAt, DateTime.utc(2026, 11, 23, 10));
    },
  );

  test(
    'recharge uses reference offer and order contract with authoritative GST',
    () async {
      final repository = _repository((request) async {
        if (request.method == 'GET') {
          return _response({
            'gstPercent': 18,
            'minRechargeAmount': '25',
            'data': [
              {
                '_id': 'offer-1',
                'amount': 100,
                'bonusType': 'percent',
                'bonusValue': 10,
                'couponName': 'Welcome',
              },
            ],
          });
        }
        expect(request.url.path, '/api/user/transactions/recharge');
        expect(jsonDecode(request.body), {
          'amount': '100',
          'offerId': 'offer-1',
        });
        return _response({
          'data': {'razorpayOrder': 'order-1', 'gst': 18, 'bonus': 10},
        });
      });
      final options = await repository.loadRechargeOptions();
      expect(options.minimumAmount, 25);
      expect(options.offers.single.bonus, 10);
      final order = await repository.createRecharge(
        amount: 100,
        offerId: options.offers.single.id,
      );
      expect(order.total, 118);
      expect(order.bonus, 10);
    },
  );
}

ExpertAccountRepository _repository(
  Future<http.Response> Function(http.Request) handler, {
  ConsultationConfig config = const ConsultationConfig(),
}) {
  final service = HttpService(
    storage: LocalStorage(),
    client: MockClient(handler),
  );
  addTearDown(service.dispose);
  return ExpertAccountRepository(service, config);
}

http.Response _response(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);
