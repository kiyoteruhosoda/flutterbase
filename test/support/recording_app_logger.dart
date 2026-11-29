import 'dart:async';

import 'package:flutterbase/application/ports/app_logger.dart';
import 'package:flutterbase/domain/entities/log_entry.dart';
import 'package:flutterbase/domain/value_objects/log_level.dart';

/// In-memory [AppLogger] test double.
///
/// Records every call so tests can assert on outbound port interactions
/// without touching the file system.
final class RecordingAppLogger implements AppLogger {
  final List<LogEntry> _entries = <LogEntry>[];
  final StreamController<LogEntry> _errors =
      StreamController<LogEntry>.broadcast(sync: true);

  /// What [exportLogs] answers: a file saved to Download by default.
  LogExportResult exportResult = const LogExportSaved(
    fileName: 'flutterbase-log_20240101_000000.log',
    folder: 'Download',
  );

  /// Number of times [exportLogs] was called.
  int exportCalls = 0;

  /// What [shareLogs] answers.
  bool shareSucceeds = true;

  /// Number of times [shareLogs] was called.
  int shareCalls = 0;

  /// Number of times [clearBuffer] was called.
  int clearBufferCalls = 0;

  /// Levels passed to [setMinLevel], in call order.
  final List<LogLevel> setMinLevelCalls = <LogLevel>[];

  LogLevel _minLevel = LogLevel.verbose;

  /// Messages recorded at [level], in call order.
  List<String> messagesAt(LogLevel level) =>
      _entries.where((e) => e.level == level).map((e) => e.message).toList();

  void _record(
    LogLevel level,
    String message,
    Object? error,
    StackTrace? stackTrace,
  ) {
    final entry = LogEntry(
      // Fixed instant: tests must not depend on wall-clock time.
      timestamp: DateTime.utc(2024),
      level: level,
      message: message,
      error: error,
      stackTrace: stackTrace,
    );
    _entries.add(entry);
    if (level == LogLevel.error) _errors.add(entry);
  }

  @override
  Stream<LogEntry> get errors => _errors.stream;

  @override
  void verbose(String message, {Object? error, StackTrace? stackTrace}) =>
      _record(LogLevel.verbose, message, error, stackTrace);

  @override
  void debug(String message, {Object? error, StackTrace? stackTrace}) =>
      _record(LogLevel.debug, message, error, stackTrace);

  @override
  void info(String message, {Object? error, StackTrace? stackTrace}) =>
      _record(LogLevel.info, message, error, stackTrace);

  @override
  void warning(String message, {Object? error, StackTrace? stackTrace}) =>
      _record(LogLevel.warning, message, error, stackTrace);

  @override
  void error(String message, {Object? error, StackTrace? stackTrace}) =>
      _record(LogLevel.error, message, error, stackTrace);

  @override
  List<LogEntry> get entries => List.unmodifiable(_entries);

  @override
  List<LogEntry> entriesForLevel(LogLevel? level) =>
      level == null ? entries : entries.where((e) => e.level == level).toList();

  @override
  LogLevel get minLevel => _minLevel;

  @override
  void setMinLevel(LogLevel level) {
    setMinLevelCalls.add(level);
    _minLevel = level;
  }

  /// Drops every recorded entry without counting as a [clearBuffer] call.
  ///
  /// Wiring a test scope builds the app-wide providers, and each of those
  /// logs its initial state — so a test that cares about buffer contents
  /// starts by resetting, not by calling the method it is about to assert on.
  void reset() {
    _entries.clear();
    setMinLevelCalls.clear();
    clearBufferCalls = 0;
  }

  @override
  void clearBuffer() {
    clearBufferCalls++;
    _entries.clear();
  }

  @override
  Future<LogExportResult> exportLogs() async {
    exportCalls++;
    return exportResult;
  }

  @override
  Future<bool> shareLogs() async {
    shareCalls++;
    return shareSucceeds;
  }

  @override
  Future<List<String>> logFilePaths() async => const <String>[];
}
