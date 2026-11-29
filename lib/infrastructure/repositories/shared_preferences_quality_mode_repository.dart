import 'package:flutterbase/domain/repositories/quality_mode_repository.dart';
import 'package:flutterbase/domain/value_objects/quality_mode.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// [QualityModeRepository] backed by [SharedPreferences].
final class SharedPreferencesQualityModeRepository
    implements QualityModeRepository {
  SharedPreferencesQualityModeRepository(this._prefs);

  final SharedPreferences _prefs;

  static const String _keyConsentVersion = 'quality_mode_consent_version';
  static const String _keyConsentedAt = 'quality_mode_consented_at';
  static const String _keyInstallationId = 'quality_mode_installation_id';

  @override
  QualityMode load() {
    final version = _prefs.getInt(_keyConsentVersion);
    final installationId = _prefs.getString(_keyInstallationId);
    if (version == null || installationId == null) {
      return const QualityMode.off();
    }
    final at = _prefs.getString(_keyConsentedAt);
    return QualityMode(
      consentVersion: version,
      consentedAt: at == null ? null : DateTime.tryParse(at)?.toUtc(),
      installationId: installationId,
    );
  }

  @override
  Future<void> save(QualityMode mode) async {
    final version = mode.consentVersion;
    final installationId = mode.installationId;
    if (version == null || installationId == null) {
      await _prefs.remove(_keyConsentVersion);
      await _prefs.remove(_keyConsentedAt);
      await _prefs.remove(_keyInstallationId);
      return;
    }
    await _prefs.setInt(_keyConsentVersion, version);
    await _prefs.setString(_keyInstallationId, installationId);
    final at = mode.consentedAt;
    if (at == null) {
      await _prefs.remove(_keyConsentedAt);
    } else {
      await _prefs.setString(_keyConsentedAt, at.toUtc().toIso8601String());
    }
  }
}
