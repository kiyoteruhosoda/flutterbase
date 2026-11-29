import 'dart:math';

import 'package:flutterbase/application/ports/app_logger.dart';
import 'package:flutterbase/domain/repositories/quality_mode_repository.dart';
import 'package:flutterbase/domain/value_objects/quality_mode.dart';
import 'package:flutterbase/domain/value_objects/random_uuid.dart';

/// Records that the person agreed to the consent the debug page showed, and
/// turns the quality improvement mode on (docs/adr/0020-*).
///
/// Each consent gets a new installation id, so reports sent before a
/// turn-off cannot be tied to the ones after it.
final class EnableQualityModeUseCase {
  EnableQualityModeUseCase(
    this._repository,
    this._logger, {
    DateTime Function()? now,
    Random? random,
  }) : _now = now ?? DateTime.now,
       _random = random ?? Random.secure();

  final QualityModeRepository _repository;
  final AppLogger _logger;
  final DateTime Function() _now;
  final Random _random;

  Future<QualityMode> execute() async {
    final mode = QualityMode(
      consentVersion: QualityMode.currentConsentVersion,
      consentedAt: _now().toUtc(),
      installationId: randomUuidV4(_random),
    );
    await _repository.save(mode);
    _logger.info(
      '[Quality] mode on (consent v${QualityMode.currentConsentVersion})',
    );
    return mode;
  }
}
