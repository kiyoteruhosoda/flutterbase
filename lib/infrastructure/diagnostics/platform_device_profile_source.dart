import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutterbase/application/ports/device_profile_source.dart';
import 'package:flutterbase/domain/entities/device_profile.dart';

/// [DeviceProfileSource] over `MainActivity`'s `nolumia/device_info` channel
/// (docs/adr/0020-quality-improvement-mode.md).
///
/// Android answers the model, the OS, the language and the IANA time zone
/// (`Asia/Tokyo`); Dart alone only knows the zone's abbreviation (`JST`).
/// Whatever the platform does not answer falls back to what Dart can see.
final class PlatformDeviceProfileSource implements DeviceProfileSource {
  const PlatformDeviceProfileSource([
    this._channel = const MethodChannel('nolumia/device_info'),
  ]);

  final MethodChannel _channel;

  @override
  Future<DeviceProfile> read() async {
    Map<String, Object?>? answer;
    try {
      answer = await _channel.invokeMapMethod<String, Object?>('profile');
    } on Exception {
      answer = null; // no channel (tests, other platforms): Dart's view
    }
    String text(String key, String fallback) {
      final value = answer?[key];
      return value is String && value.trim().isNotEmpty
          ? value.trim()
          : fallback;
    }

    final now = DateTime.now();
    return DeviceProfile(
      platform: Platform.operatingSystem,
      osVersion: text('osVersion', Platform.operatingSystemVersion),
      model: text('model', 'unknown'),
      locale: text('locale', Platform.localeName),
      timeZone: text('timeZone', '${now.timeZoneName} (${_offset(now)})'),
    );
  }

  static String _offset(DateTime local) {
    final minutes = local.timeZoneOffset.inMinutes;
    final sign = minutes < 0 ? '-' : '+';
    final abs = minutes.abs();
    final h = (abs ~/ 60).toString().padLeft(2, '0');
    final m = (abs % 60).toString().padLeft(2, '0');
    return '$sign$h:$m';
  }
}
