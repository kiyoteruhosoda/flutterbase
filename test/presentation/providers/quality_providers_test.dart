import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutterbase/application/usecases/quality/send_diagnostic_report_usecase.dart';
import 'package:flutterbase/presentation/providers/app_providers.dart';
import 'package:flutterbase/presentation/providers/quality_providers.dart';

import '../../support/recording_app_logger.dart';

void main() {
  group('without the sign-in', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer(
        overrides: [appLoggerProvider.overrideWithValue(RecordingAppLogger())],
      );
      addTearDown(container.dispose);
    });

    test('the mode is unavailable and off', () {
      expect(container.read(qualityModeAvailableProvider), isFalse);
      expect(container.read(qualityModeProvider).isOn, isFalse);
    });

    test('enable, disable and send now do nothing', () async {
      final notifier = container.read(qualityModeProvider.notifier);
      await notifier.enable();
      expect(container.read(qualityModeProvider).isOn, isFalse);
      await notifier.disable();
      expect(await notifier.sendNow('x'), DiagnosticSendOutcome.off);
    });
  });
}
