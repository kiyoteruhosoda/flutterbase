import 'package:flutterbase/application/ports/app_logger.dart';
import 'package:flutterbase/domain/repositories/diagnostic_report_repository.dart';
import 'package:flutterbase/domain/repositories/quality_mode_repository.dart';
import 'package:flutterbase/domain/value_objects/quality_mode.dart';

/// Turns the quality improvement mode off and drops the reports still waiting
/// on the phone: once the person says no, nothing more leaves it
/// (docs/adr/0020-*).
final class DisableQualityModeUseCase {
  const DisableQualityModeUseCase(
    this._repository,
    this._reports,
    this._logger,
  );

  final QualityModeRepository _repository;
  final DiagnosticReportRepository _reports;
  final AppLogger _logger;

  Future<void> execute() async {
    await _repository.save(const QualityMode.off());
    try {
      await _reports.discardPending();
    } on Exception catch (e) {
      _logger.warning('[Quality] dropping waiting reports failed', error: e);
    }
    _logger.info('[Quality] mode off');
  }
}
