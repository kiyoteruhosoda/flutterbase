import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutterbase/domain/entities/diagnostic_report.dart';
import 'package:flutterbase/domain/entities/log_entry.dart';
import 'package:flutterbase/domain/repositories/diagnostic_report_repository.dart';
import 'package:flutterbase/domain/value_objects/diagnostic_reason.dart';
import 'package:flutterbase/domain/value_objects/log_level.dart';
import 'package:flutterbase/infrastructure/api/web_api_client.dart';
import 'package:flutterbase/infrastructure/diagnostics/diagnostic_report_json.dart';
import 'package:flutterbase/infrastructure/diagnostics/platform_device_profile_source.dart';
import 'package:flutterbase/infrastructure/diagnostics/web_api_diagnostic_report_repository.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../support/fakes.dart';

DiagnosticReport _report({
  String id = '00000000-0000-4000-8000-00000000000a',
  DateTime? at,
  List<LogEntry>? logs,
}) => DiagnosticReport(
  reportId: id,
  reason: DiagnosticReason.crash,
  occurredAt: at ?? DateTime.utc(2026, 11, 29, 1, 2, 3),
  appName: 'FlutterBase',
  app: testAppInfo,
  device: testDeviceProfile,
  installationId: 'install-1',
  comment: 'did a thing',
  logs:
      logs ??
      <LogEntry>[
        LogEntry(
          timestamp: DateTime.utc(2026, 11, 29, 1, 2),
          level: LogLevel.error,
          message: 'boom',
          error: StateError('bad'),
          stackTrace: StackTrace.fromString('#0 main (file.dart:1)'),
        ),
      ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DiagnosticReportJson', () {
    test('writes the server contract', () {
      final json = DiagnosticReportJson.encode(_report());
      expect(json['report_id'], '00000000-0000-4000-8000-00000000000a');
      expect(json['reason'], 'crash');
      expect(json['comment'], 'did a thing');
      expect(json['occurred_at'], '2026-11-29T01:02:03.000Z');
      expect(json['installation_id'], 'install-1');
      expect(json['app'], <String, Object?>{
        'name': 'FlutterBase',
        'version': testAppInfo.version,
        'build_number': testAppInfo.buildNumber,
        'git_commit': testAppInfo.gitCommitFull,
        'build_date': testAppInfo.buildDate,
        'flutter_version': testAppInfo.flutterVersion,
        'dart_version': testAppInfo.dartVersion,
        'is_debug': testAppInfo.isDebug,
      });
      expect(json['device'], <String, Object?>{
        'platform': 'android',
        'os_version': 'Android 16 (SDK 36)',
        'model': 'Google Pixel 9',
        'locale': 'ja-JP',
        'time_zone': 'Asia/Tokyo',
      });
      expect(json['logs'], <Object?>[
        <String, Object?>{
          'timestamp': '2026-11-29T01:02:00.000Z',
          'level': 'error',
          'message': 'boom',
          'error': 'Bad state: bad',
          'stack_trace': '#0 main (file.dart:1)',
        },
      ]);
    });

    test('cuts long texts', () {
      final json = DiagnosticReportJson.encode(
        _report(
          logs: [
            LogEntry(
              timestamp: DateTime.utc(2026),
              level: LogLevel.info,
              message: 'm' * 5000,
            ),
          ],
        ),
      );
      final entry =
          (json['logs']! as List<Object?>).single! as Map<String, Object?>;
      expect(
        entry['message'],
        hasLength(DiagnosticReportJson.maxMessageLength),
      );
      expect(entry['error'], isNull);
      expect(entry['stack_trace'], isNull);
    });

    test('drops the oldest entries until the body fits', () {
      final logs = List<LogEntry>.generate(
        400,
        (i) => LogEntry(
          timestamp: DateTime.utc(2026),
          level: LogLevel.info,
          message: '$i ${'x' * 3990}',
        ),
      );
      final json = DiagnosticReportJson.encode(_report(logs: logs));
      final kept = json['logs']! as List<Object?>;
      expect(kept.length, lessThan(400));
      expect(
        utf8.encode(jsonEncode(json)).length,
        lessThanOrEqualTo(DiagnosticReportJson.maxBodyBytes),
      );
      final newest = kept.last! as Map<String, Object?>;
      expect(newest['message'], startsWith('399 '));
    });
  });

  group('WebApiDiagnosticReportRepository', () {
    late Directory dir;
    late List<http.Request> requests;
    late List<int> statuses;

    WebApiDiagnosticReportRepository repository() =>
        WebApiDiagnosticReportRepository(
          WebApiClient(
            FakeAuthSession(),
            Uri.parse('https://web.example.com'),
            httpClient: MockClient((request) async {
              requests.add(request);
              final status = statuses.isEmpty ? 204 : statuses.removeAt(0);
              if (status < 0) throw http.ClientException('offline');
              return http.Response('', status);
            }),
          ),
          () async => dir,
        );

    List<String> waiting() =>
        dir.listSync().map((f) => f.path.split('/').last).toList()..sort();

    setUp(() {
      dir = Directory.systemTemp.createTempSync('diag_outbox_');
      addTearDown(() => dir.deleteSync(recursive: true));
      requests = <http.Request>[];
      statuses = <int>[];
    });

    test('sends the report and keeps nothing', () async {
      final result = await repository().submit(_report());
      expect(result, DiagnosticSubmitResult.sent);
      expect(requests.single.method, 'POST');
      expect(requests.single.url.path, '/api/app/diagnostics');
      final body = jsonDecode(requests.single.body) as Map<String, Object?>;
      expect(body['report_id'], '00000000-0000-4000-8000-00000000000a');
      expect(waiting(), isEmpty);
    });

    test('keeps the report while the server cannot be reached', () async {
      statuses = [-1];
      final repo = repository();
      expect(await repo.submit(_report()), DiagnosticSubmitResult.queued);
      expect(waiting(), hasLength(1));
      expect(await repo.flushPending(), 1);
      expect(waiting(), isEmpty);
    });

    test('keeps it on 5xx and 401, drops it on 422', () async {
      final repo = repository();
      statuses = [500];
      expect(await repo.submit(_report()), DiagnosticSubmitResult.queued);
      statuses = [401, 401];
      expect(await repo.flushPending(), 0);
      expect(waiting(), hasLength(1));
      statuses = [422];
      expect(await repo.flushPending(), 0);
      expect(waiting(), isEmpty);
    });

    test('a 404 drops every waiting report', () async {
      final repo = repository();
      statuses = [-1, -1];
      await repo.submit(_report(id: 'a', at: DateTime.utc(2026, 1, 1)));
      await repo.submit(_report(id: 'b', at: DateTime.utc(2026, 1, 2)));
      expect(waiting(), hasLength(2));
      statuses = [404];
      expect(await repo.flushPending(), 0);
      expect(waiting(), isEmpty);
    });

    test('sends the oldest first and keeps at most maxPending', () async {
      final repo = repository();
      statuses = List<int>.filled(20, -1, growable: true);
      for (
        var i = 0;
        i < WebApiDiagnosticReportRepository.maxPending + 2;
        i++
      ) {
        await repo.submit(_report(id: 'r$i', at: DateTime.utc(2026, 1, 1 + i)));
      }
      expect(waiting(), hasLength(WebApiDiagnosticReportRepository.maxPending));
      expect(waiting().first, endsWith('_r2.json'));
      statuses = [];
      requests.clear();
      await repo.flushPending();
      final ids = requests
          .map((r) => (jsonDecode(r.body) as Map<String, Object?>)['report_id'])
          .toList();
      expect(ids.first, 'r2');
      expect(ids.last, 'r11');
    });

    test('an unreadable file is dropped', () async {
      File('${dir.path}/0_bad.json').writeAsStringSync('{not json');
      expect(await repository().flushPending(), 0);
      expect(waiting(), isEmpty);
      expect(requests, isEmpty);
    });

    test('discardPending drops everything', () async {
      final repo = repository();
      statuses = [-1];
      await repo.submit(_report());
      await repo.discardPending();
      expect(waiting(), isEmpty);
    });
  });

  group('PlatformDeviceProfileSource', () {
    const channel = MethodChannel('nolumia/device_info');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test("reads Android's answer", () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'profile');
        return <String, Object?>{
          'model': 'Google Pixel 9',
          'osVersion': 'Android 16 (SDK 36)',
          'locale': 'ja-JP',
          'timeZone': 'Asia/Tokyo',
        };
      });
      final profile = await const PlatformDeviceProfileSource().read();
      expect(profile.model, 'Google Pixel 9');
      expect(profile.osVersion, 'Android 16 (SDK 36)');
      expect(profile.locale, 'ja-JP');
      expect(profile.timeZone, 'Asia/Tokyo');
      expect(profile.platform, Platform.operatingSystem);
    });

    test("falls back to Dart's view without the channel", () async {
      final profile = await const PlatformDeviceProfileSource().read();
      expect(profile.model, 'unknown');
      expect(profile.osVersion, isNotEmpty);
      expect(profile.timeZone, matches(RegExp(r'\([+-]\d\d:\d\d\)$')));
    });
  });
}
