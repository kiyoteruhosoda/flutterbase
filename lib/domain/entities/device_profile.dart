/// What a diagnostic report says about the phone it came from.
///
/// Nothing in it names the person: the model, the OS, the language and the
/// time zone are what a bug depends on (docs/adr/0020-*).
final class DeviceProfile {
  const DeviceProfile({
    required this.platform,
    required this.osVersion,
    required this.model,
    required this.locale,
    required this.timeZone,
  });

  /// `android`, `ios`, …
  final String platform;

  /// e.g. `Android 16 (SDK 36)`.
  final String osVersion;

  /// e.g. `Google Pixel 9`.
  final String model;

  /// e.g. `ja-JP`.
  final String locale;

  /// e.g. `Asia/Tokyo`.
  final String timeZone;
}
