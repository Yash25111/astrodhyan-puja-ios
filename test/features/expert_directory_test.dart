import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:puja_experts/core/network/http_service.dart';
import 'package:puja_experts/core/network/api_endpoints.dart';
import 'package:puja_experts/core/storage/local_storage.dart';
import 'package:puja_experts/features/expert_consultation/data/expert_directory.dart';
import 'package:puja_experts/features/expert_consultation/domain/consultation.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      LocalStorage.accessToken: 'test-token',
    });
  });

  ExpertDirectory directory(
    ConsultationConfig config,
    Future<http.Response> Function(http.Request) respond,
  ) {
    final service = HttpService(
      storage: LocalStorage(),
      client: MockClient(respond),
    );
    addTearDown(service.dispose);
    return ExpertDirectory(service, config);
  }

  test(
    'default consultation socket follows the app server without a REST namespace',
    () {
      const config = ConsultationConfig();
      expect(config.socketUrl, ApiEndpoints.baseUrl);
      expect(config.isConfigured, isTrue);
      expect(
        ApiEndpoints.consultationSocketServer(config.socketUrl),
        Uri.parse(ApiEndpoints.baseUrl).origin,
      );
      expect(
        Uri.parse(ApiEndpoints.consultationSocketServer(config.socketUrl)).path,
        isEmpty,
      );
    },
  );

  test(
    'socket validation accepts the app HTTP origin and preserves explicit HTTPS namespaces',
    () {
      expect(
        ApiEndpoints.isConsultationSocketUrl(ApiEndpoints.baseUrl),
        isTrue,
      );
      expect(
        ApiEndpoints.isConsultationSocketUrl('http://other.example.com'),
        isFalse,
      );
      expect(
        ApiEndpoints.isConsultationSocketUrl('https://user:pass@example.com'),
        isFalse,
      );
      expect(ApiEndpoints.isConsultationSocketUrl(''), isFalse);
      const custom = 'https://socket.example.com/consultations';
      expect(ApiEndpoints.isConsultationSocketUrl(custom), isTrue);
      expect(ApiEndpoints.consultationSocketServer(custom), custom);
      expect(ConsultationConfig.isSecureUrl(ApiEndpoints.baseUrl), isFalse);
    },
  );

  test(
    'consultation requests and assets follow appOrigin while rejecting foreign HTTP hosts',
    () {
      const config = ConsultationConfig();
      expect(config.isConfigured, isTrue);
      expect(Uri.parse(config.directoryUrl).origin, ApiEndpoints.appOrigin);
      final image = ApiEndpoints.expertImage(
        'uploads/expert.png',
        endpoint: Uri.parse(config.directoryUrl),
        publicAssets: true,
      );
      expect(image, '${ApiEndpoints.appOrigin}/public/uploads/expert.png');
      expect(ApiEndpoints.isConsultationUrl(image), isTrue);
      expect(
        ApiEndpoints.isConsultationUrl('http://other.example.com/photo.png'),
        isFalse,
      );
      const uploads = ConsultationConfig(
        imageUploadUrl: '${ApiEndpoints.baseUrl}/upload',
      );
      expect(uploads.supportsImageUpload, isTrue);
      const foreign = ConsultationConfig(
        directoryUrl: 'http://other.example.com/api/user/experts/',
      );
      expect(foreign.isConfigured, isFalse);
    },
  );

  test('uploads chat photos using the default multipart API', () async {
    final temp = Directory.systemTemp.createTempSync('chat-photo-test-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final photo = File('${temp.path}/chat-photo.jpg')
      ..writeAsStringSync('photo-bytes');
    var requests = 0;
    const config = ConsultationConfig();
    expect(config.supportsImageUpload, isTrue);
    final repository = directory(config, (request) async {
      requests++;
      expect(request.method, 'POST');
      expect(request.url.origin, ApiEndpoints.appOrigin);
      expect(request.url.path, '/api/media/upload');
      expect(request.headers['authorization'], 'Bearer test-token');
      expect(
        request.headers['content-type'],
        startsWith('multipart/form-data; boundary='),
      );
      expect(request.body, contains('name="name"'));
      expect(request.body, contains('name="file"; filename="chat-photo.jpg"'));
      expect(request.body, contains('photo-bytes'));
      return http.Response(
        jsonEncode({
          'data': {'fileUrl': '/public/uploads/chat-photo.jpg'},
        }),
        201,
      );
    });

    final url = await repository.uploadImage(
      path: photo.path,
      name: 'chat-photo.jpg',
    );
    expect(url, '${ApiEndpoints.appOrigin}/public/uploads/chat-photo.jpg');
    expect(requests, 1);
  });

  test(
    'default directory lists active experts across skills and maps availability',
    () async {
      const config = ConsultationConfig();
      expect(config.isConfigured, isTrue);
      final repository = directory(config, (request) async {
        expect(request.url.origin, ApiEndpoints.appOrigin);
        expect(request.url.path, '/api/user/experts/');
        expect(request.headers['authorization'], 'Bearer test-token');
        return http.Response(
          jsonEncode({
            'success': true,
            'data': [
              {
                '_id': 'expert-1',
                'name': 'Professional',
                'status': 'Active',
                'skills': [
                  {'name': 'Puja-Path Recommendation'},
                ],
                'profile_img': '/uploads/profile.png',
                'is_chat_online': 'on',
                'is_voice_online': 'on',
                'is_voice_call': 'off',
                'per_min_chat': 12,
                'per_min_voice_call': '20',
              },
              {
                '_id': 'busy-expert',
                'name': 'Busy Professional',
                'skills': [
                  {'name': ' Puja-Path Recommendation '},
                ],
                'is_chat_online': 'on',
                'is_voice_online': 'on',
                'busy': true,
              },
              {
                '_id': 'other-specialty',
                'name': 'Other Professional',
                'status': 'Active',
                'skills': [
                  {'name': 'Other specialty'},
                ],
              },
              {
                '_id': 'no-skills',
                'name': 'Additional Professional',
                'status': 'Active',
              },
              {
                '_id': 'inactive',
                'name': 'Inactive Professional',
                'status': 'Inactive',
                'skills': [
                  {'name': 'Puja-Path Recommendation'},
                ],
              },
              {
                '_id': 'bot',
                'name': 'Bot',
                'ai_astro': true,
                'skills': [
                  {'name': 'Puja-Path Recommendation'},
                ],
              },
            ],
            'ai_astrologers': [
              {'_id': 'another-bot', 'name': 'Other Bot'},
            ],
          }),
          200,
        );
      });

      final experts = await repository.load();
      expect(experts.map((expert) => expert.id), [
        'expert-1',
        'busy-expert',
        'other-specialty',
        'no-skills',
      ]);
      expect(experts.first.canChat, isTrue);
      expect(experts.first.canCall, isFalse);
      expect(experts[1].canChat, isFalse);
      expect(experts[1].canCall, isFalse);
      expect(experts.last.canChat, isFalse);
      expect(experts.first.chatRate, 12);
      expect(experts.first.voiceRate, 20);
      expect(
        experts.first.imageUrl,
        'http://3.108.80.130:5001/public/uploads/profile.png',
      );
    },
  );

  test(
    'profile uses the selected ID and refreshes contact options and rates',
    () async {
      final repository = directory(const ConsultationConfig(), (request) async {
        expect(request.url.path, '/api/user/experts/expert-1');
        expect(request.headers['authorization'], 'Bearer test-token');
        return http.Response(
          jsonEncode({
            'data': {
              'astrologer': {
                '_id': 'expert-1',
                'name': 'Fresh Expert',
                'about': 'Guidance with Puja preparations.',
                'experience': 12,
                'rating': '4.8',
                'total_reviews': 25,
                'languages': [
                  {'name': 'Hindi'},
                ],
                'skills': [
                  {'name': 'Puja guidance'},
                ],
                'is_chat_online': 'off',
                'is_voice_online': 'on',
                'per_min_voice_call': 23,
              },
              'latestReviews': [
                {
                  'review': 'Clear instructions',
                  'rating': '5',
                  'user_id': {'name': 'Devotee'},
                },
              ],
            },
          }),
          200,
        );
      });
      final profile = await repository.loadProfile(
        const PujaExpert(
          id: 'expert-1',
          name: 'Old Expert',
          canChat: true,
          canCall: false,
          chatRate: 8,
        ),
      );
      expect(profile.expert.name, 'Fresh Expert');
      expect(profile.expert.canChat, isFalse);
      expect(profile.expert.canCall, isTrue);
      expect(profile.expert.chatRate, 8);
      expect(profile.expert.voiceRate, 23);
      expect(profile.about, 'Guidance with Puja preparations.');
      expect(profile.yearsOfExperience, 12);
      expect(profile.rating, 4.8);
      expect(profile.reviewCount, 25);
      expect(profile.languages, ['Hindi']);
      expect(profile.specialties, ['Puja guidance']);
      expect(profile.reviews.single.comment, 'Clear instructions');
    },
  );

  test('prints every character of a long directory response', () async {
    final chunks = <String>[];
    final originalDebugPrint = debugPrint;
    debugPrint = (message, {wrapWidth}) {
      if (message?.startsWith('API Response') == true) {
        chunks.add(message!.substring(message.indexOf(': ') + 2));
      }
    };
    addTearDown(() => debugPrint = originalDebugPrint);

    const prefix = '{"experts":[],"extra":"';
    final response = '$prefix${'x' * (799 - prefix.length)}😀last field"}';
    final repository = directory(
      const ConsultationConfig(
        directoryUrl: 'https://example.com/puja-experts',
      ),
      (_) async => http.Response(
        response,
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      ),
    );

    expect(await repository.load(), isEmpty);
    expect(chunks, hasLength(2));
    expect(chunks.last, startsWith('😀'));
    expect(chunks.join(), response);
  });

  test('a dedicated directory still supports its own URL and fields', () async {
    const config = ConsultationConfig(
      directoryUrl: 'https://example.com/puja-experts',
    );
    final repository = directory(config, (request) async {
      expect(request.url.toString(), config.directoryUrl);
      return http.Response(
        jsonEncode({
          'experts': [
            {
              'expert_id': 'puja-1',
              'name': 'Professional Puja Expert',
              'chat_available': false,
              'image_url': '/photos/puja.png',
              'voice_rate': 25,
            },
          ],
        }),
        200,
      );
    });

    final expert = (await repository.load()).single;
    expect(expert.id, 'puja-1');
    expect(expert.canChat, isFalse);
    expect(expert.canCall, isTrue);
    expect(expert.voiceRate, 25);
    expect(expert.imageUrl, 'https://example.com/photos/puja.png');
  });
}
