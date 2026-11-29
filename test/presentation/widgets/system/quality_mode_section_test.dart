import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutterbase/domain/repositories/diagnostic_report_repository.dart';
import 'package:flutterbase/domain/value_objects/diagnostic_reason.dart';
import 'package:flutterbase/presentation/l10n/app_localizations_en.dart';
import 'package:flutterbase/presentation/pages/system/debug_page.dart';
import 'package:flutterbase/presentation/providers/quality_providers.dart';
import 'package:flutterbase/presentation/widgets/system/quality_mode_section.dart';

import '../../../support/fakes.dart';
import '../../../support/test_harness.dart';

const l10n = AppLocalizationsEn();

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  TestScope signedInScope({FakeQualityModeRepository? modes}) =>
      TestScope(authSession: FakeAuthSession(), qualityModeRepository: modes);

  testWidgets('the debug page has no quality mode without the sign-in', (
    tester,
  ) async {
    await pumpInScope(tester, const DebugPage());
    expect(find.byType(QualityModeSection), findsNothing);
  });

  testWidgets('the debug page shows it with the sign-in, off at first', (
    tester,
  ) async {
    await pumpInScope(tester, const DebugPage(), scope: signedInScope());
    expect(find.byType(QualityModeSection), findsOneWidget);
    expect(find.text(l10n.qualityToggleOff), findsOneWidget);
    expect(find.text(l10n.qualitySendNow), findsNothing);
  });

  testWidgets('turning it on asks for consent first; cancel keeps it off', (
    tester,
  ) async {
    final scope = signedInScope();
    await pumpInScope(tester, const DebugPage(), scope: scope);
    await _tap(tester, find.byType(Switch));
    expect(find.text(l10n.qualityConsentTitle), findsOneWidget);
    expect(
      find.text(l10n.qualityConsentBody(TestScope.enabledSignIn.linkHost)),
      findsOneWidget,
    );
    await _tap(tester, find.text(l10n.debugCancel));
    expect(scope.qualityModeRepository.saved, isEmpty);
    expect(scope.container.read(qualityModeProvider).isOn, isFalse);
  });

  testWidgets('agreeing turns it on and offers "send now"', (tester) async {
    final scope = signedInScope();
    await pumpInScope(tester, const DebugPage(), scope: scope);
    await _tap(tester, find.byType(Switch));
    await _tap(tester, find.text(l10n.qualityConsentAgree));
    expect(scope.qualityModeRepository.mode.isOn, isTrue);
    expect(find.text(l10n.qualityTurnedOn), findsOneWidget);
    expect(find.text(l10n.qualityToggleOn), findsOneWidget);
    expect(find.text(l10n.qualitySendNow), findsOneWidget);
  });

  testWidgets('turning it off drops the waiting reports', (tester) async {
    final scope = signedInScope(
      modes: FakeQualityModeRepository(mode: testQualityModeOn),
    );
    await pumpInScope(tester, const DebugPage(), scope: scope);
    await _tap(tester, find.byType(Switch));
    expect(scope.qualityModeRepository.mode.isOn, isFalse);
    expect(scope.diagnosticReports.discardCalls, 1);
    expect(find.text(l10n.qualityTurnedOff), findsOneWidget);
  });

  testWidgets('"send now" sends with the comment', (tester) async {
    final scope = signedInScope(
      modes: FakeQualityModeRepository(mode: testQualityModeOn),
    );
    await pumpInScope(tester, const DebugPage(), scope: scope);
    await _tap(tester, find.text(l10n.qualitySendNow));
    await tester.enterText(find.byType(TextField), 'list froze');
    await _tap(tester, find.text(l10n.qualitySend));
    final report = scope.diagnosticReports.submitted.single;
    expect(report.reason, DiagnosticReason.manual);
    expect(report.comment, 'list froze');
    expect(find.text(l10n.qualitySent), findsOneWidget);
  });

  testWidgets('"send now" cancelled sends nothing', (tester) async {
    final scope = signedInScope(
      modes: FakeQualityModeRepository(mode: testQualityModeOn),
    );
    await pumpInScope(tester, const DebugPage(), scope: scope);
    await _tap(tester, find.text(l10n.qualitySendNow));
    await _tap(tester, find.text(l10n.debugCancel));
    expect(scope.diagnosticReports.submitted, isEmpty);
  });

  testWidgets('says when the report waits or failed', (tester) async {
    final scope = signedInScope(
      modes: FakeQualityModeRepository(mode: testQualityModeOn),
    );
    scope.diagnosticReports.result = DiagnosticSubmitResult.queued;
    await pumpInScope(tester, const DebugPage(), scope: scope);
    await _tap(tester, find.text(l10n.qualitySendNow));
    await _tap(tester, find.text(l10n.qualitySend));
    expect(find.text(l10n.qualityQueued), findsOneWidget);

    scope.diagnosticReports.result = DiagnosticSubmitResult.rejected;
    await _tap(tester, find.text(l10n.qualitySendNow));
    await _tap(tester, find.text(l10n.qualitySend));
    expect(find.text(l10n.qualitySendFailed), findsOneWidget);
  });
}
