import 'package:flutterbase/domain/entities/app_info.dart';
import 'package:flutterbase/domain/entities/device_profile.dart';
import 'package:flutterbase/domain/entities/log_entry.dart';
import 'package:flutterbase/domain/value_objects/diagnostic_reason.dart';

/// One bundle of diagnostics sent to the paired web app with the person's
/// consent (docs/adr/0020-quality-improvement-mode.md).
final class DiagnosticReport {
  const DiagnosticReport({
    required this.reportId,
    required this.reason,
    required this.occurredAt,
    required this.appName,
    required this.app,
    required this.device,
    required this.installationId,
    required this.logs,
    this.comment,
  });

  /// A UUID made on the phone. Sending the same report twice stores it once.
  final String reportId;

  final DiagnosticReason reason;

  /// When the report was made (UTC).
  final DateTime occurredAt;

  final String appName;
  final AppInfo app;
  final DeviceProfile device;

  /// [QualityMode.installationId] at the time of the report.
  final String installationId;

  /// The latest log entries, oldest first.
  final List<LogEntry> logs;

  /// What the person was doing, in their words; only for
  /// [DiagnosticReason.manual].
  final String? comment;
}
