import 'dart:convert';

import 'package:flutterbase/domain/entities/diagnostic_report.dart';
import 'package:flutterbase/domain/entities/log_entry.dart';

/// The body of `POST /api/app/diagnostics` (docs/adr/0020-*).
///
/// Long texts are cut to what the server keeps, and the oldest log entries
/// are dropped until the body fits [maxBodyBytes] (the server takes 1 MiB).
abstract final class DiagnosticReportJson {
  static const int maxMessageLength = 4000;
  static const int maxErrorLength = 4000;
  static const int maxStackTraceLength = 16000;
  static const int maxBodyBytes = 900 * 1024;

  /// [report] as the JSON object the server takes.
  static Map<String, Object?> encode(DiagnosticReport report) {
    var logs = report.logs;
    while (true) {
      final body = _body(report, logs);
      if (logs.isEmpty ||
          utf8.encode(jsonEncode(body)).length <= maxBodyBytes) {
        return body;
      }
      logs = logs.sublist((logs.length + 1) ~/ 2); // keep the newer half
    }
  }

  static Map<String, Object?> _body(
    DiagnosticReport report,
    List<LogEntry> logs,
  ) => <String, Object?>{
    'report_id': report.reportId,
    'reason': report.reason.wireName,
    'comment': report.comment,
    'occurred_at': report.occurredAt.toUtc().toIso8601String(),
    'app': <String, Object?>{
      'name': report.appName,
      'version': report.app.version,
      'build_number': report.app.buildNumber,
      'git_commit': report.app.gitCommitFull,
      'build_date': report.app.buildDate,
      'flutter_version': report.app.flutterVersion,
      'dart_version': report.app.dartVersion,
      'is_debug': report.app.isDebug,
    },
    'device': <String, Object?>{
      'platform': report.device.platform,
      'os_version': report.device.osVersion,
      'model': report.device.model,
      'locale': report.device.locale,
      'time_zone': report.device.timeZone,
    },
    'installation_id': report.installationId,
    'logs': [for (final entry in logs) _entry(entry)],
  };

  static Map<String, Object?> _entry(LogEntry entry) => <String, Object?>{
    'timestamp': entry.timestamp.toUtc().toIso8601String(),
    'level': entry.level.name,
    'message': _cut(entry.message, maxMessageLength),
    'error': entry.error == null
        ? null
        : _cut(entry.error.toString(), maxErrorLength),
    'stack_trace': entry.stackTrace == null
        ? null
        : _cut(entry.stackTrace.toString(), maxStackTraceLength),
  };

  static String _cut(String text, int max) =>
      text.length <= max ? text : text.substring(0, max);
}
