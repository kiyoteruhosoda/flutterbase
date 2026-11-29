import 'dart:async';

import 'package:flutterbase/application/ports/app_logger.dart';
import 'package:flutterbase/application/usecases/quality/send_diagnostic_report_usecase.dart';
import 'package:flutterbase/domain/entities/log_entry.dart';
import 'package:flutterbase/domain/value_objects/diagnostic_reason.dart';

/// Sends a report on its own when something goes wrong, while the quality
/// improvement mode is on (docs/adr/0020-*).
///
/// Every error the app logs is a candidate; an uncaught one — recorded
/// through [recordUncaught] — counts as a crash. Reports are spaced out so a
/// failure that repeats in a loop sends one report, not hundreds: at most one
/// per [crashInterval] for crashes, one per [errorInterval] for errors, and
/// [maxPerRun] in all until the app is started again.
///
/// One instance lives as long as the app (it holds the spacing).
final class AutoDiagnosticReporter {
  AutoDiagnosticReporter(
    this._send,
    this._logger, {
    DateTime Function()? now,
    this.crashInterval = const Duration(minutes: 1),
    this.errorInterval = const Duration(minutes: 10),
    this.maxPerRun = 20,
  }) : _now = now ?? DateTime.now;

  /// Marks the log line of an error nothing caught.
  static const String uncaughtTag = '[Uncaught]';

  /// Log lines of the mode itself never set off a report.
  static const String ownTag = '[Quality]';

  final SendDiagnosticReportUseCase _send;
  final AppLogger _logger;
  final DateTime Function() _now;
  final Duration crashInterval;
  final Duration errorInterval;
  final int maxPerRun;

  StreamSubscription<LogEntry>? _subscription;
  final Map<DiagnosticReason, DateTime> _lastSent = {};
  int _sentThisRun = 0;

  /// Starts listening to the logger's errors. Calling it again does nothing.
  void start() {
    _subscription ??= _logger.errors.listen(
      (entry) => unawaited(onError(entry)),
    );
  }

  /// Stops listening.
  Future<void> stop() async {
    await _subscription?.cancel();
    _subscription = null;
  }

  /// Logs an error nothing caught; [start]'s listener turns it into a crash
  /// report. Hook it to `FlutterError.onError` and
  /// `PlatformDispatcher.onError`.
  void recordUncaught(Object error, StackTrace? stackTrace) {
    _logger.error('$uncaughtTag $error', error: error, stackTrace: stackTrace);
  }

  /// Sends a report for [entry] unless one went too recently. Answers what
  /// became of it, or null when it was held back.
  Future<DiagnosticSendOutcome?> onError(LogEntry entry) async {
    if (entry.message.startsWith(ownTag)) return null;
    final reason = entry.message.startsWith(uncaughtTag)
        ? DiagnosticReason.crash
        : DiagnosticReason.error;
    final now = _now();
    final last = _lastSent[reason];
    final interval = reason == DiagnosticReason.crash
        ? crashInterval
        : errorInterval;
    if (_sentThisRun >= maxPerRun) return null;
    if (last != null && now.difference(last) < interval) return null;
    _lastSent[reason] = now;
    final outcome = await _send.execute(reason);
    if (outcome == DiagnosticSendOutcome.off) {
      // Nothing went: an error right after the person turns the mode on
      // must not be held back by one that happened while it was off.
      if (last == null) {
        _lastSent.remove(reason);
      } else {
        _lastSent[reason] = last;
      }
    } else {
      _sentThisRun++;
    }
    return outcome;
  }
}
