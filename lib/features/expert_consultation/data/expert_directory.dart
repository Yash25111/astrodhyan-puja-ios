import '../../../core/network/api_exception.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/http_service.dart';
import '../consultation_debug.dart';
import '../domain/consultation.dart';

/// Uses the configured app server by default. Deployments with a dedicated
/// Puja Expert directory can provide an HTTPS override.
class ConsultationConfig {
  const ConsultationConfig({
    this.directoryUrl = ApiEndpoints.expertDirectoryUrl,
    this.socketUrl = ApiEndpoints.consultationSocketUrl,
    this.imageUploadUrl = ApiEndpoints.consultationImageUploadUrl,
  });

  final String directoryUrl;
  final String socketUrl;
  final String imageUploadUrl;

  bool get isConfigured =>
      ApiEndpoints.isConsultationUrl(directoryUrl) &&
      ApiEndpoints.isConsultationSocketUrl(socketUrl);
  bool get supportsImageUpload =>
      ApiEndpoints.isConsultationUrl(imageUploadUrl);

  static bool isSecureUrl(String value) => ApiEndpoints.isSecureUrl(value);
}

class ExpertDirectory {
  const ExpertDirectory(this.http, this.config);

  final HttpService http;
  final ConsultationConfig config;

  // Home experts · Step 5. Reuse the directory's ID, name, busy and chat
  // flags for each card. Skip invalid rows and preserve the dashboard order.
  static List<PujaExpert> parseHomeExperts(Object? rows) {
    if (rows is! List) return const [];
    return [
      for (final row in rows.whereType<Map>())
        ?_parseExpert(row, isSharedDirectory: true),
    ];
  }

  Future<List<PujaExpert>> load() async {
    if (!config.isConfigured) {
      throw StateError('Expert consultations are unavailable.');
    }
    final endpoint = Uri.parse(config.directoryUrl);
    final isSharedDirectory =
        endpoint.path == ApiEndpoints.sharedExpertDirectoryPath;
    consultationDebug('Directory', 'Loading experts host=${endpoint.host}');
    try {
      final response = await http.get(config.directoryUrl);
      final data = response is Map ? response['data'] ?? response : response;
      final rows = data is Map ? data['experts'] : data;
      if (rows is! List) {
        throw const FormatException('Invalid expert directory');
      }

      final experts = [
        for (final row in rows.whereType<Map>())
          ?_parseExpert(row, isSharedDirectory: isSharedDirectory),
      ];
      consultationDebug('Directory', 'Loaded experts count=${experts.length}');
      return experts;
    } on ApiException catch (error) {
      consultationDebug(
        'Directory',
        'Expert directory request failed status=${error.statusCode ?? "unknown"}',
      );
      rethrow;
    }
  }

  /// The list and profile share a route prefix. Use the same server and
  /// latest profile availability when creating a consultation.
  Future<ExpertProfile> loadProfile(PujaExpert summary) async {
    if (!config.isConfigured) {
      throw StateError('Expert consultations are unavailable.');
    }
    final directory = Uri.parse(config.directoryUrl);
    final endpoint = ApiEndpoints.expertProfile(
      summary.id,
      directoryUrl: config.directoryUrl,
    );
    final response = await http.get(endpoint.toString());
    final data = response is Map ? response['data'] ?? response : response;
    if (data is! Map) throw const FormatException('Invalid expert profile');

    final row = data['expert'] ?? data['astrologer'] ?? data;
    if (row is! Map) throw const FormatException('Invalid expert profile');
    final returnedId = nonEmptyText(
      row['expert_id'] ?? row['_id'] ?? row['id'],
    );
    if (returnedId != null && returnedId != summary.id) {
      throw const FormatException('Expert profile ID does not match');
    }
    final expert = _parseExpert(
      row,
      isSharedDirectory:
          directory.path == ApiEndpoints.sharedExpertDirectoryPath,
      summary: summary,
    );
    if (expert == null) throw const FormatException('Invalid expert profile');

    final reviews = data['latestReviews'] ?? data['latest_reviews'];
    return ExpertProfile(
      expert: expert,
      about: nonEmptyText(row['about']),
      yearsOfExperience: int.tryParse('${row['experience']}'),
      rating: _nonNegativeNumber(row['rating']),
      reviewCount: int.tryParse('${row['total_reviews']}'),
      languages: _labels(row['languages']),
      specialties: _labels(row['skills']),
      reviews: [
        if (reviews is List)
          for (final review in reviews.whereType<Map>()) ?_parseReview(review),
      ],
    );
  }

  List<String> _labels(Object? values) => [
    if (values is List)
      for (final value in values)
        ?nonEmptyText(value is Map ? value['name'] : value),
  ];

  ExpertReview? _parseReview(Map row) {
    final comment = nonEmptyText(row['review']);
    if (comment == null) return null;
    final reviewer = row['user_id'];
    return ExpertReview(
      comment: comment,
      author: reviewer is Map ? nonEmptyText(reviewer['name']) : null,
      rating: _nonNegativeNumber(row['rating']),
    );
  }

  static PujaExpert? _parseExpert(
    Map row, {
    required bool isSharedDirectory,
    PujaExpert? summary,
  }) {
    final id =
        nonEmptyText(row['expert_id'] ?? row['_id'] ?? row['id']) ??
        summary?.id;
    final name = nonEmptyText(row['name']) ?? summary?.name;
    final status = nonEmptyText(row['status'])?.toLowerCase();
    final active =
        !_isEnabled(row['ai_astro']) &&
        (!isSharedDirectory || status == null || status == 'active');
    // The list omits inactive accounts. A profile already opened can still
    // display its details while both contact options are disabled.
    if (id == null || name == null || (!active && summary == null)) return null;

    // Dashboard, directory and profile photos all use the app image host.
    final image = ApiEndpoints.image(
      nonEmptyText(row['image_url'] ?? row['profile_img']),
    );
    final safeImage = ApiEndpoints.isConsultationUrl(image) ? image : '';
    return PujaExpert(
      id: id,
      name: name,
      imageUrl: safeImage.isEmpty ? summary?.imageUrl ?? '' : safeImage,
      isBusy: row['busy'] == null
          ? summary?.isBusy ?? false
          : _isEnabled(row['busy']),
      chatEnabled:
          active &&
          (row['is_chat'] == null
              ? summary?.chatEnabled ?? true
              : _isEnabled(row['is_chat'])),
      voiceEnabled:
          active &&
          (row['is_voice_call'] == null
              ? summary?.voiceEnabled ?? true
              : _isEnabled(row['is_voice_call'])),
      canChat: _channelOnline(
        available: row['chat_available'],
        online: row['is_chat_online'],
        defaultAvailable: summary?.chatOnline ?? !isSharedDirectory,
      ),
      canCall: _channelOnline(
        available: row['voice_available'],
        online: row['is_voice_online'],
        defaultAvailable: summary?.voiceOnline ?? !isSharedDirectory,
      ),
      chatRate:
          _nonNegativeNumber(row['chat_rate'] ?? row['per_min_chat']) ??
          summary?.chatRate,
      voiceRate:
          _nonNegativeNumber(row['voice_rate'] ?? row['per_min_voice_call']) ??
          summary?.voiceRate,
    );
  }

  static bool _channelOnline({
    required Object? available,
    required Object? online,
    required bool defaultAvailable,
  }) {
    final status = available ?? online;
    return status == null ? defaultAvailable : _isEnabled(status);
  }

  static bool _isEnabled(Object? value) => const {
    'true',
    '1',
    'on',
    'online',
  }.contains(value?.toString().trim().toLowerCase());

  static num? _nonNegativeNumber(Object? value) {
    final rate = num.tryParse(value.toString());
    return rate != null && rate.isFinite && rate >= 0 ? rate : null;
  }

  /// Uploads the file using the existing multipart contract, then sends its URL.
  Future<String> uploadImage({
    required String path,
    required String name,
  }) async {
    if (!config.supportsImageUpload) {
      throw StateError('Image upload unavailable');
    }
    final response = await http.postMultipart(
      config.imageUploadUrl,
      fields: {'name': name},
      filePath: path,
      fileField: 'file',
    );
    if (response is! Map) throw const FormatException('Invalid image upload');
    final nested = response['data'];
    final data = nested is Map ? {...response, ...nested} : response;
    final value = nonEmptyText(
      data['url'] ??
          data['imageUrl'] ??
          data['image_url'] ??
          data['fileUrl'] ??
          data['file_url'] ??
          data['path'],
    );
    final uri = value == null
        ? null
        : Uri.parse(config.imageUploadUrl).resolve(value);
    if (uri == null || !ApiEndpoints.isConsultationUrl(uri.toString())) {
      throw const FormatException('Missing image URL');
    }
    return uri.toString();
  }
}
