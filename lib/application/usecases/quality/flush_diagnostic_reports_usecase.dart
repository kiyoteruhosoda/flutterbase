import 'package:flutterbase/application/ports/app_logger.dart';
import 'package:flutterbase/domain/repositories/diagnostic_report_repository.dart';
import 'package:flutterbase/domain/repositories/quality_mode_repository.dart';

/// Sends the reports that waited on the phone (no network, server down, the
/// sign-in ran out). Run at start and after a sign-in (docs/adr/0020-*).
final class FlushDiagnosticReportsUseCase {
  const FlushDiagnosticReportsUseCase(this._mode, this._reports, this._logger);

  final QualityModeRepository _mode;
  final DiagnosticReportRepository _reports;
  final AppLogger _logger;

  /// Answers how many went. Never throws.
  Future<int> execute() async {
    if (!_mode.load().isOn) return 0;
    try {
      final sent = await _reports.flushPending();
      if (sent > 0) _logger.info('[Quality] sent $sent waiting report(s)');
      return sent;
    } on Exception catch (e) {
      _logger.warning('[Quality] sending waiting reports failed', error: e);
      return 0;
    }
  }
}
