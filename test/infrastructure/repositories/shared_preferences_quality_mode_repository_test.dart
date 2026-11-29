import 'package:flutter_test/flutter_test.dart';
import 'package:flutterbase/domain/value_objects/quality_mode.dart';
import 'package:flutterbase/infrastructure/repositories/shared_preferences_quality_mode_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<SharedPreferencesQualityModeRepository> repository([
    Map<String, Object> values = const <String, Object>{},
  ]) async {
    SharedPreferences.setMockInitialValues(values);
    return SharedPreferencesQualityModeRepository(
      await SharedPreferences.getInstance(),
    );
  }

  test('nothing stored is off', () async {
    expect((await repository()).load().isOn, isFalse);
  });

  test('round-trips a consent', () async {
    final repo = await repository();
    final mode = QualityMode(
      consentVersion: QualityMode.currentConsentVersion,
      consentedAt: DateTime.utc(2026, 11, 29, 1),
      installationId: 'install-1',
    );
    await repo.save(mode);
    final loaded = repo.load();
    expect(loaded.isOn, isTrue);
    expect(loaded.consentVersion, mode.consentVersion);
    expect(loaded.consentedAt, mode.consentedAt);
    expect(loaded.installationId, 'install-1');
  });

  test('saving off forgets the consent and the installation id', () async {
    final repo = await repository();
    await repo.save(
      const QualityMode(
        consentVersion: QualityMode.currentConsentVersion,
        consentedAt: null,
        installationId: 'install-1',
      ),
    );
    await repo.save(const QualityMode.off());
    final loaded = repo.load();
    expect(loaded.consentVersion, isNull);
    expect(loaded.installationId, isNull);
    expect(loaded.consentedAt, isNull);
  });
}
