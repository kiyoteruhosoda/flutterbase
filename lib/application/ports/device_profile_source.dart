import 'package:flutterbase/domain/entities/device_profile.dart';

/// Reads what a diagnostic report says about this phone.
abstract interface class DeviceProfileSource {
  /// Never throws: what cannot be read comes back as `unknown`.
  Future<DeviceProfile> read();
}
