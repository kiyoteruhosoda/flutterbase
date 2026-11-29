import 'dart:math';

import 'package:flutterbase/application/ports/app_logger.dart';
import 'package:flutterbase/application/ports/device_profile_source.dart';
import 'package:flutterbase/domain/entities/diagnostic_report.dart';
import 'package:flutterbase/domain/repositories/app_info_repository.dart';
import 'package:flutterbase/domain/repositories/diagnostic_report_repository.dart';
import 'package:flutterbase/domain/repositories/quality_mode_repository.dart';
import 'package:flutterbase/domain/value_objects/diagnostic_reason.dart';
import 'package:flutterbase/domain/value_objects/random_uuid.dart';
import 'package:flutterbase/shared/app_config.dart';

/// Puts together a diagnostic report — the latest log entries, the build and
/// the phone — and sends it to the paired web app (docs/adr/0020-*).
///
/// Does nothing unless the person agreed to the quality improvement mode.
/// Never throws: a failure is logged as a warning (an error would set off
/// another automatic report) and answered as [DiagnosticSendOutcome.failed].
final class SendDiagnosticReportUseCase {
  SendDiagnosticReportUseCase(
    this._mode,
    this._reports,
    this._appInfo,
    this._device,
    this._logger, {
    DateTime Function()? now,
    Random? random,
  }) : _now = now ?? DateTime.now,
       _random = random ?? Random.secure();

  /// How many of the latest log entries go with a report.
  static const int maxLogEntries = 500;

  /// The longest comment the server takes.
  static const int maxCommentLength = 2000;

  final QualityModeRepository _mode;
  final DiagnosticReportRepository _reports;
  final AppInfoRepository _appInfo;
  final DeviceProfileSource _device;
  final AppLogger _logger;
  final DateTime Function() _now;
  final Random _random;

  Future<DiagnosticSendOutcome> execute(
    DiagnosticReason reason, {
    String? comment,
  }) async {
    final mode = _mode.load();
    final installationId = mode.installationId;
    if (!mode.isOn || installationId == null) {
      return DiagnosticSendOutcome.off;
    }
    try {
      final entries = _logger.entries;
      final logs = entries.length > maxLogEntries
          ? entries.sublist(entries.length - maxLogEntries)
          : entries;
      final trimmed = comment?.trim();
      final report = DiagnosticReport(
        reportId: randomUuidV4(_random),
        reason: reason,
        occurredAt: _now().toUtc(),
        appName: AppConfig.appName,
        app: await _appInfo.getAppInfo(),
        device: await _device.read(),
        installationId: installationId,
        logs: logs,
        comment: trimmed == null || trimmed.isEmpty
            ? null
            : trimmed.length > maxCommentLength
            ? trimmed.substring(0, maxCommentLength)
            : trimmed,
      );
      final result = await _reports.submit(report);
      _logger.info(
        '[Quality] report ${report.reportId} (${reason.wireName}, '
        '${logs.length} log entries): ${result.name}',
      );
      return switch (result) {
        DiagnosticSubmitResult.sent => DiagnosticSendOutcome.sent,
        DiagnosticSubmitResult.queued => DiagnosticSendOutcome.queued,
        DiagnosticSubmitResult.rejected => DiagnosticSendOutcome.failed,
      };
    } on Exception catch (e) {
      _logger.warning('[Quality] sending a report failed', error: e);
      return DiagnosticSendOutcome.failed;
    }
  }
}

/// What became of [SendDiagnosticReportUseCase.execute].
enum DiagnosticSendOutcome {
  /// The server has it.
  sent,

  /// It waits on the phone and goes when the server can be reached.
  queued,

  /// The server refused it or could not be asked; nothing waits.
  failed,

  /// The quality improvement mode is off; nothing was made.
  off,
}
