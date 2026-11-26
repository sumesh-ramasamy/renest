import 'dart:io';

import 'package:android_id/android_id.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';

/// Stable device identifier used ONLY for free-credit abuse prevention:
/// the backend stores a hash of it, never the raw value.
///
/// Android: SSAID: survives reinstall, resets on factory reset.
/// iOS: identifierForVendor as a secondary signal (the keychain-persisted
/// anonymous auth already survives reinstalls there).
class DeviceIdService {
  static String? _cached;

  static Future<String> deviceId() async {
    if (_cached != null) return _cached!;
    try {
      if (Platform.isAndroid) {
        _cached = await const AndroidId().getId() ?? 'unknown';
      } else if (Platform.isIOS) {
        final info = await DeviceInfoPlugin().iosInfo;
        _cached = info.identifierForVendor ?? 'unknown';
      } else {
        _cached = 'unknown';
      }
    } catch (e) {
      debugPrint('Device id unavailable: $e');
      _cached = 'unknown';
    }
    return _cached!;
  }
}
