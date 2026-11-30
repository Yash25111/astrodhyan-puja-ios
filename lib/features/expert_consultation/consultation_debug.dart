import 'package:flutter/foundation.dart';

/// Keep these logs in debug builds and pass event metadata only.
void consultationDebug(String area, String message) {
  if (kDebugMode) debugPrint('[PujaExperts][$area] $message');
}
