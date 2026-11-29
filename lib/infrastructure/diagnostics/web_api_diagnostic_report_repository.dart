import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutterbase/domain/entities/diagnostic_report.dart';
import 'package:flutterbase/domain/errors/app_error.dart';
import 'package:flutterbase/domain/repositories/diagnostic_report_repository.dart';
import 'package:flutterbase/infrastructure/api/web_api_client.dart';
import 'package:flutterbase/infrastructure/diagnostics/diagnostic_report_json.dart';

/// Sends diagnostic reports to the paired web app's
/// `POST /api/app/diagnostics`, through a small outbox on the phone
/// (docs/adr/0020-quality-improvement-mode.md).
///
/// Every report is written to [outboxDirectory] first and deleted once the
/// server has it, so a report made offline — or by a crash just before the
/// app died — goes with the next start. At most [maxPending] wait; the
/// oldest are dropped first.
///
/// A report the server refuses (4xx other than 401 / 408 / 429) is dropped:
/// sending it again would be refused again. A `404` means the paired web app
/// does not take diagnostics at all, so every waiting report is dropped.
final class WebApiDiagnosticReportRepository
    implements DiagnosticReportRepository {
  WebApiDiagnosticReportRepository(this._api, this._outboxDirectory);

  static const String path = '/api/app/diagnostics';
  static const int maxPending = 10;

  final WebApiClient _api;
  final Future<Directory> Function() _outboxDirectory;

  /// Flushes one at a time: a start-up flush and a crash report must not
  /// send the same file twice.
  Future<void> _running = Future<void>.value();

  @override
  Future<DiagnosticSubmitResult> submit(DiagnosticReport report) async {
    final dir = await _directory();
    final file = File('${dir.path}/${_fileName(report)}');
    await file.writeAsString(jsonEncode(DiagnosticReportJson.encode(report)));
    await _prune(dir);
    final outcomes = await _serialised(_flush);
    return outcomes[file.path] ??
        (file.existsSync()
            ? DiagnosticSubmitResult.queued
            : DiagnosticSubmitResult.rejected); // pruned at once
  }

  @override
  Future<int> flushPending() async {
    final outcomes = await _serialised(_flush);
    return outcomes.values
        .where((o) => o == DiagnosticSubmitResult.sent)
        .length;
  }

  @override
  Future<void> discardPending() => _serialised(() async {
    for (final file in await _pending()) {
      await _delete(file);
    }
    return const <String, DiagnosticSubmitResult>{};
  });

  Future<Map<String, DiagnosticSubmitResult>> _serialised(
    Future<Map<String, DiagnosticSubmitResult>> Function() work,
  ) {
    final result = _running.then((_) => work());
    _running = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  /// Sends the waiting files oldest first, until one cannot go for now.
  Future<Map<String, DiagnosticSubmitResult>> _flush() async {
    final outcomes = <String, DiagnosticSubmitResult>{};
    final files = await _pending();
    for (final file in files) {
      final Map<String, Object?> body;
      try {
        body = jsonDecode(await file.readAsString()) as Map<String, Object?>;
      } on Object {
        await _delete(file); // unreadable: it can never go
        outcomes[file.path] = DiagnosticSubmitResult.rejected;
        continue;
      }
      try {
        await _api.postJson(path, body);
        await _delete(file);
        outcomes[file.path] = DiagnosticSubmitResult.sent;
      } on InfrastructureError catch (e) {
        final status = e.statusCode;
        if (status == 404) {
          for (final rest in files.skipWhile((f) => f.path != file.path)) {
            await _delete(rest);
            outcomes[rest.path] = DiagnosticSubmitResult.rejected;
          }
          break;
        }
        if (status != null && _refused(status)) {
          await _delete(file);
          outcomes[file.path] = DiagnosticSubmitResult.rejected;
          continue;
        }
        break; // no answer, 5xx, 401…: try again later
      } on AppError {
        break; // sign-in needed or maintenance: try again later
      }
    }
    return outcomes;
  }

  static bool _refused(int status) =>
      status >= 400 &&
      status < 500 &&
      status != 401 &&
      status != 408 &&
      status != 429;

  Future<List<File>> _pending() async {
    final dir = await _directory();
    return dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.json'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
  }

  Future<void> _prune(Directory dir) async {
    final files = await _pending();
    while (files.length > maxPending) {
      await _delete(files.removeAt(0));
    }
  }

  Future<Directory> _directory() async {
    final dir = await _outboxDirectory();
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  static Future<void> _delete(File file) async {
    try {
      if (file.existsSync()) await file.delete();
    } on FileSystemException {
      // Already gone, or the next flush tries again.
    }
  }

  /// Sorts by time, so the oldest is sent (and pruned) first.
  static String _fileName(DiagnosticReport report) {
    final micros = report.occurredAt.toUtc().microsecondsSinceEpoch;
    return '${micros.toString().padLeft(20, '0')}_${report.reportId}.json';
  }
}
