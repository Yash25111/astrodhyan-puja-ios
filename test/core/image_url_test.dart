import 'package:flutter_test/flutter_test.dart';
import 'package:puja_experts/core/network/api_endpoints.dart';

void main() {
  test('app image paths and legacy server URLs use the R2 image host', () {
    const path =
        '/astro_profile_images_thumb/profile_img-1798019454847-755915445.webp';
    const expected = '${ApiEndpoints.imageBaseUrl}$path';
    expect(ApiEndpoints.image(path), expected);
    expect(ApiEndpoints.image('public$path'), expected);
    expect(ApiEndpoints.image('/public$path'), expected);
    expect(
      ApiEndpoints.image('${ApiEndpoints.appOrigin}/public$path'),
      expected,
    );
    expect(ApiEndpoints.image('${ApiEndpoints.appOrigin}$path'), expected);
    expect(
      ApiEndpoints.image(' $path?size=small#photo '),
      '$expected?size=small#photo',
    );
  });

  test('external image URLs stay intact and empty values stay empty', () {
    const external = 'https://example.com/images/photo.jpeg?token=abc';
    expect(ApiEndpoints.image(external), external);
    expect(
      ApiEndpoints.image('//example.com/photo.webp'),
      'https://example.com/photo.webp',
    );
    expect(ApiEndpoints.image(null), isEmpty);
    expect(ApiEndpoints.image(''), isEmpty);
    expect(ApiEndpoints.image('file:///tmp/photo.jpg'), isEmpty);
  });
}
