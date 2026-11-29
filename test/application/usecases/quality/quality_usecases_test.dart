import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutterbase/application/usecases/quality/auto_diagnostic_reporter.dart';
import 'package:flutterbase/application/usecases/quality/disable_quality_mode_usecase.dart';
import 'package:flutterbase/application/usecases/quality/enable_quality_mode_usecase.dart';
import 'package:flutterbase/application/usecases/quality/flush_diagnostic_reports_usecase.dart';
import 'package:flutterbase/application/usecases/quality/get_quality_mode_usecase.dart';
import 'package:flutterbase/application/usecases/quality/send_diagnostic_report_usecase.dart';
import 'package:flutterbase/domain/entities/log_entry.dart';
import 'package:flutterbase/domain/repositories/diagnostic_report_repository.dart';
import 'package:flutterbase/domain/value_objects/diagnostic_reason.dart';
import 'package:flutterbase/domain/value_objects/log_level.dart';
import 'package:flutterbase/domain/value_objects/quality_mode.dart';
import 'package:flutterbase/shared/app_config.dart';

import '../../../support/fakes.dart';
import '../../../support/recording_app_logger.dart';

void main() {
  late FakeQualityModeRepository modes;
  late FakeDiagnosticReportRepository reports;
  late RecordingAppLogger logger;
  final now = DateTime.utc(2026, 11, 29, 3);

  setUp(() {
    modes = FakeQualityModeRepository();
    reports = FakeDiagnosticReportRepository();
    logger = RecordingAppLogger();
  });

  SendDiagnosticReportUseCase send() => SendDiagnosticReportUseCase(
    modes,
    reports,
    FakeAppInfoRepository(),
    FakeDeviceProfileSource(),
    logger,
    now: () => now,
    random: Random(3),
  );

  group('GetQualityModeUseCase', () {
    test('answers the stored consent', () {
      modes.mode = testQualityModeOn;
      expect(GetQualityModeUseCase(modes).execute(), same(testQualityModeOn));
    });
  });

  group('EnableQualityModeUseCase', () {
    test('stores the current consent with a new installation id', () async {
      final mode = await EnableQualityModeUseCase(
        modes,
        logger,
        now: () => now,
        random: Random(1),
      ).execute();
      expect(mode.isOn, isTrue);
      expect(mode.consentVersion, QualityMode.currentConsentVersion);
      expect(mode.consentedAt, now);
      expect(modes.saved.single, same(mode));
      expect(logger.messagesAt(LogLevel.info).single, contains('mode on'));
    });

    test('each consent gets another installation id', () async {
      final usecase = EnableQualityModeUseCase(
        modes,
        logger,
        random: Random(1),
      );
      final first = await usecase.execute();
      final second = await usecase.execute();
      expect(first.installationId, isNot(second.installationId));
    });
  });

  group('DisableQualityModeUseCase', () {
    test('stores "off" and drops the waiting reports', () async {
      modes.mode = testQualityModeOn;
      await DisableQualityModeUseCase(modes, reports, logger).execute();
      expect(modes.mode.isOn, isFalse);
      expect(reports.discardCalls, 1);
    });
  });

  group('SendDiagnosticReportUseCase', () {
    test('makes nothing while the mode is off', () async {
      expect(
        await send().execute(DiagnosticReason.manual),
        DiagnosticSendOutcome.off,
      );
      expect(reports.submitted, isEmpty);
    });

    test('sends the log, the build and the phone', () async {
      modes.mode = testQualityModeOn;
      logger
        ..info('first')
        ..error('boom', error: StateError('x'));
      final outcome = await send().execute(
        DiagnosticReason.manual,
        comment: '  tapped save  ',
      );
      expect(outcome, DiagnosticSendOutcome.sent);
      final report = reports.submitted.single;
      expect(report.reason, DiagnosticReason.manual);
      expect(report.comment, 'tapped save');
      expect(report.occurredAt, now);
      expect(report.appName, AppConfig.appName);
      expect(report.app, same(testAppInfo));
      expect(report.device, same(testDeviceProfile));
      expect(report.installationId, testQualityModeOn.installationId);
      expect(report.logs.map((e) => e.message), <String>['first', 'boom']);
      expect(report.reportId, hasLength(36));
    });

    test('an empty comment is sent as none', () async {
      modes.mode = testQualityModeOn;
      await send().execute(DiagnosticReason.manual, comment: '   ');
      expect(reports.submitted.single.comment, isNull);
    });

    test('a long comment is cut to what the server takes', () async {
      modes.mode = testQualityModeOn;
      await send().execute(DiagnosticReason.manual, comment: 'a' * 3000);
      expect(
        reports.submitted.single.comment,
        hasLength(SendDiagnosticReportUseCase.maxCommentLength),
      );
    });

    test('only the latest entries go', () async {
      modes.mode = testQualityModeOn;
      for (var i = 0; i < SendDiagnosticReportUseCase.maxLogEntries + 5; i++) {
        logger.debug('line $i');
      }
      await send().execute(DiagnosticReason.error);
      final logs = reports.submitted.single.logs;
      expect(logs, hasLength(SendDiagnosticReportUseCase.maxLogEntries));
      expect(logs.first.message, 'line 5');
    });

    test('maps what the repository did', () async {
      modes.mode = testQualityModeOn;
      reports.result = DiagnosticSubmitResult.queued;
      expect(
        await send().execute(DiagnosticReason.manual),
        DiagnosticSendOutcome.queued,
      );
      reports.result = DiagnosticSubmitResult.rejected;
      expect(
        await send().execute(DiagnosticReason.manual),
        DiagnosticSendOutcome.failed,
      );
    });

    test('a failure is a warning, never an error', () async {
      modes.mode = testQualityModeOn;
      reports.failure = Exception('disk full');
      expect(
        await send().execute(DiagnosticReason.manual),
        DiagnosticSendOutcome.failed,
      );
      expect(logger.messagesAt(LogLevel.error), isEmpty);
      expect(logger.messagesAt(LogLevel.warning).single, contains('failed'));
    });
  });

  group('FlushDiagnosticReportsUseCase', () {
    test('does nothing while the mode is off', () async {
      expect(
        await FlushDiagnosticReportsUseCase(modes, reports, logger).execute(),
        0,
      );
      expect(reports.flushCalls, 0);
    });

    test('sends what waited', () async {
      modes.mode = testQualityModeOn;
      reports.pendingSent = 2;
      expect(
        await FlushDiagnosticReportsUseCase(modes, reports, logger).execute(),
        2,
      );
    });

    test('a failure is logged and answered as none sent', () async {
      modes.mode = testQualityModeOn;
      reports.failure = Exception('offline');
      expect(
        await FlushDiagnosticReportsUseCase(modes, reports, logger).execute(),
        0,
      );
      expect(logger.messagesAt(LogLevel.warning), hasLength(1));
    });
  });

  group('AutoDiagnosticReporter', () {
    late DateTime clock;
    late AutoDiagnosticReporter reporter;

    LogEntry entry(String message) => LogEntry(
      timestamp: DateTime.utc(2026),
      level: LogLevel.error,
      message: message,
    );

    setUp(() {
      clock = now;
      modes.mode = testQualityModeOn;
      reporter = AutoDiagnosticReporter(
        send(),
        logger,
        now: () => clock,
        maxPerRun: 3,
      );
    });

    test('an uncaught error is a crash report', () async {
      reporter.start();
      addTearDown(reporter.stop);
      reporter.recordUncaught(StateError('bad'), StackTrace.current);
      await pumpEventQueue();
      expect(reports.submitted.single.reason, DiagnosticReason.crash);
      expect(
        logger.messagesAt(LogLevel.error).single,
        startsWith(AutoDiagnosticReporter.uncaughtTag),
      );
    });

    test('a logged error is an error report', () async {
      reporter.start();
      addTearDown(reporter.stop);
      logger.error('save failed');
      await pumpEventQueue();
      expect(reports.submitted.single.reason, DiagnosticReason.error);
    });

    test('errors are spaced out', () async {
      expect(await reporter.onError(entry('a')), DiagnosticSendOutcome.sent);
      expect(await reporter.onError(entry('b')), isNull);
      clock = clock.add(reporter.errorInterval);
      expect(await reporter.onError(entry('c')), DiagnosticSendOutcome.sent);
    });

    test('crashes have their own spacing', () async {
      await reporter.onError(entry('a'));
      expect(
        await reporter.onError(
          entry('${AutoDiagnosticReporter.uncaughtTag} x'),
        ),
        DiagnosticSendOutcome.sent,
      );
    });

    test('stops after the cap until the next start', () async {
      for (var i = 0; i < 3; i++) {
        clock = clock.add(const Duration(hours: 1));
        await reporter.onError(entry('e$i'));
      }
      clock = clock.add(const Duration(hours: 1));
      expect(await reporter.onError(entry('again')), isNull);
      expect(reports.submitted, hasLength(3));
    });

    test("the mode's own lines never set off a report", () async {
      expect(
        await reporter.onError(entry('${AutoDiagnosticReporter.ownTag} x')),
        isNull,
      );
    });

    test('while off, nothing goes and nothing is held back', () async {
      modes.mode = const QualityMode.off();
      expect(await reporter.onError(entry('a')), DiagnosticSendOutcome.off);
      modes.mode = testQualityModeOn;
      expect(await reporter.onError(entry('b')), DiagnosticSendOutcome.sent);
    });

    test('start twice listens once', () async {
      reporter
        ..start()
        ..start();
      addTearDown(reporter.stop);
      logger.error('once');
      await pumpEventQueue();
      expect(reports.submitted, hasLength(1));
    });
  });
}
