import 'package:flutterbase/domain/entities/diagnostic_report.dart';

/// Sends diagnostic reports to the paired web app.
///
/// A report that cannot be sent right now (no network, the server is down,
/// the sign-in ran out) waits on the phone and goes with the next [submit] or
/// [flushPending]. Only a few wait; the oldest are dropped first.
abstract interface class DiagnosticReportRepository {
  /// Sends [report], or keeps it to send later.
  Future<DiagnosticSubmitResult> submit(DiagnosticReport report);

  /// Sends the reports that are waiting. Answers how many went.
  Future<int> flushPending();

  /// Drops every waiting report (the person turned the mode off).
  Future<void> discardPending();
}

/// What became of [DiagnosticReportRepository.submit].
enum DiagnosticSubmitResult {
  /// The server has it.
  sent,

  /// It waits on the phone and goes later.
  queued,

  /// The server refused it, or does not take diagnostics at all; dropped.
  rejected,
}
