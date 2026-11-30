/// A selected geocoding result keeps its label and coordinates together.
/// The form never derives coordinates from manually typed location text.
class LocationResult {
  const LocationResult({
    required this.displayName,
    required this.latitude,
    required this.longitude,
  });

  final String displayName;
  final double latitude;
  final double longitude;

  bool get isValid =>
      displayName.trim().isNotEmpty &&
      latitude.isFinite &&
      longitude.isFinite &&
      latitude >= -90 &&
      latitude <= 90 &&
      longitude >= -180 &&
      longitude <= 180;

  factory LocationResult.fromJson(Map<String, dynamic> json) {
    final latitude = double.tryParse('${json['lat']}');
    final longitude = double.tryParse('${json['lon']}');
    if (latitude == null || longitude == null) {
      throw const FormatException('Invalid location coordinates');
    }
    final result = LocationResult(
      displayName: '${json['display_name'] ?? ''}'.trim(),
      latitude: latitude,
      longitude: longitude,
    );
    if (!result.isValid) throw const FormatException('Invalid location result');
    return result;
  }
}
