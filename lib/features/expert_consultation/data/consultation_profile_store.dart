import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../data/models/location_result.dart';
import '../domain/consultation.dart';

class ConsultationProfileStore {
  // Profile step 1: Include the account ID in the preference key so each
  // signed-in account can access its own profiles on this device.
  ConsultationProfileStore(String accountId)
    : _key = 'consultation_profiles.$accountId';

  final String _key;

  Future<List<ConsultationDetails>> load() async {
    final preferences = await SharedPreferences.getInstance();
    final records = preferences.getStringList(_key) ?? const <String>[];
    return records.map(_decode).nonNulls.toList();
  }

  Future<void> save(List<ConsultationDetails> profiles) async {
    final records = profiles
        .map(
          (profile) => jsonEncode({
            'name': profile.name,
            'dateOfBirth': profile.dateOfBirth,
            'timeOfBirth': profile.timeOfBirth,
            'location': profile.location,
            'latitude': profile.latitude,
            'longitude': profile.longitude,
          }),
        )
        .toList();
    final preferences = await SharedPreferences.getInstance();
    try {
      if (!await preferences.setStringList(_key, records)) {
        throw StateError('Could not save consultation profiles.');
      }
    } catch (_) {
      // SharedPreferences changes its cache before the device write completes.
      await preferences.reload();
      rethrow;
    }
  }

  ConsultationDetails? _decode(String record) {
    try {
      if (jsonDecode(record) case {
        'name': final String name,
        'dateOfBirth': final String date,
        'timeOfBirth': final String time,
        'location': final String place,
        'latitude': final num latitude,
        'longitude': final num longitude,
      } when name.trim().isNotEmpty && date.isNotEmpty && time.isNotEmpty) {
        final location = LocationResult(
          displayName: place,
          latitude: latitude.toDouble(),
          longitude: longitude.toDouble(),
        );
        if (!location.isValid) return null;
        return ConsultationDetails(
          name: name,
          dateOfBirth: date,
          timeOfBirth: time,
          location: location.displayName,
          latitude: location.latitude,
          longitude: location.longitude,
        );
      }
    } on FormatException {
      // Skip an unreadable profile so the other saved profiles can still load.
    }
    return null;
  }
}
