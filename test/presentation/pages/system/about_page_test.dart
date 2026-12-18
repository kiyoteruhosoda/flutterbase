import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutterbase/presentation/l10n/app_localizations_en.dart';
import 'package:flutterbase/presentation/l10n/app_localizations_ja.dart';
import 'package:flutterbase/presentation/pages/system/about_page.dart';
import 'package:flutterbase/presentation/widgets/ui/widgets.dart';

import '../../../support/fakes.dart';
import '../../../support/test_harness.dart';

const l10n = AppLocalizationsEn();
const ja = AppLocalizationsJa();

void main() {
  group('AboutPage — loaded', () {
    testWidgets('shows the app identity', (tester) async {
      await pumpInScope(tester, const AboutPage());
      expect(find.text(l10n.appName), findsOneWidget);
      expect(find.text(l10n.appDescription), findsOneWidget);
      expect(find.text(l10n.aboutTitle), findsOneWidget);
    });

    testWidgets('the name and description follow the language', (tester) async {
      await pumpInScope(tester, const AboutPage(), locale: const Locale('ja'));
      expect(find.text(ja.appName), findsOneWidget);
      expect(find.text(ja.appDescription), findsOneWidget);
      expect(find.text(l10n.appName), findsNothing);
    });

    testWidgets('shows the launcher icon, not a stock glyph', (tester) async {
      await pumpInScope(tester, const AboutPage());
      final image = tester.widget<Image>(
        find.descendant(
          of: find.byType(AppIdentityIcon),
          matching: find.byType(Image),
        ),
      );
      expect((image.image as AssetImage).assetName, AppIdentityIcon.asset);
      expect(find.byIcon(Icons.web_asset), findsNothing);
    });

    testWidgets('shows every build metadata row', (tester) async {
      await pumpInScope(tester, const AboutPage());
      expect(find.text(testAppInfo.version), findsOneWidget);
      expect(find.text(testAppInfo.buildNumber), findsOneWidget);
      expect(find.text(testAppInfo.gitCommit), findsOneWidget);
      expect(find.text(testAppInfo.flutterVersion), findsOneWidget);
      expect(find.text(testAppInfo.dartVersion), findsOneWidget);
      expect(find.text(l10n.aboutPlatformValue), findsOneWidget);
    });

    testWidgets('asks the repository for app info exactly once', (
      tester,
    ) async {
      final scope = await pumpInScope(tester, const AboutPage());
      expect(scope.appInfoRepository.callCount, 1);
    });
  });

  group('AboutPage — copying', () {
    /// Records what the page puts on the clipboard.
    List<String> recordClipboard(WidgetTester tester) {
      final copied = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add((call.arguments as Map)['text'] as String);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      return copied;
    }

    testWidgets('the app name and description can be selected', (tester) async {
      await pumpInScope(tester, const AboutPage());
      for (final text in [l10n.appName, l10n.appDescription]) {
        expect(
          find.byWidgetPredicate((w) => w is SelectableText && w.data == text),
          findsOneWidget,
          reason: '"$text" should be selectable',
        );
      }
    });

    testWidgets('a long press on a row copies its value', (tester) async {
      final copied = recordClipboard(tester);
      await pumpInScope(tester, const AboutPage());

      await tester.longPress(find.text(testAppInfo.gitCommit));
      await tester.pump();

      expect(copied, [testAppInfo.gitCommit]);
      expect(find.text(l10n.aboutCopied), findsOneWidget);
    });

    testWidgets('a long press on the version row copies, not unlocks', (
      tester,
    ) async {
      final copied = recordClipboard(tester);
      final scope = TestScope(
        debugSettingsRepository: FakeDebugSettingsRepository(debugMode: false),
      );
      await pumpInScope(tester, const AboutPage(), scope: scope);

      await tester.longPress(find.text(testAppInfo.version));
      await tester.pump();

      expect(copied, [testAppInfo.version]);
      expect(scope.debugSettingsRepository.savedDebugModes, isEmpty);
    });

    testWidgets('copy all puts the name and every row on the clipboard', (
      tester,
    ) async {
      final copied = recordClipboard(tester);
      await pumpInScope(tester, const AboutPage());

      await tester.tap(find.byTooltip(l10n.aboutCopyAll));
      await tester.pump();

      expect(copied, hasLength(1));
      final text = copied.single;
      expect(text, startsWith(l10n.appName));
      for (final line in [
        '${l10n.aboutVersion}: ${testAppInfo.version}',
        '${l10n.aboutBuildNumber}: ${testAppInfo.buildNumber}',
        '${l10n.aboutGitCommit}: ${testAppInfo.gitCommit}',
        '${l10n.aboutFlutterVersion}: ${testAppInfo.flutterVersion}',
        '${l10n.aboutDartVersion}: ${testAppInfo.dartVersion}',
        '${l10n.aboutPlatform}: ${l10n.aboutPlatformValue}',
      ]) {
        expect(text, contains(line));
      }
    });

    testWidgets('copy all is not offered before the info has loaded', (
      tester,
    ) async {
      final scope = TestScope(
        appInfoRepository: FakeAppInfoRepository(failure: 'no platform'),
      );
      await pumpInScope(tester, const AboutPage(), scope: scope);
      expect(find.byTooltip(l10n.aboutCopyAll), findsNothing);
    });
  });

  group('AboutPage — failure', () {
    testWidgets('shows the error view when app info cannot be read', (
      tester,
    ) async {
      final scope = TestScope(
        appInfoRepository: FakeAppInfoRepository(failure: 'no platform'),
      );
      await pumpInScope(tester, const AboutPage(), scope: scope);
      expect(find.byType(AppErrorView), findsOneWidget);
      expect(find.text(l10n.commonError), findsOneWidget);
    });

    testWidgets('retry re-runs the use case', (tester) async {
      final scope = TestScope(
        appInfoRepository: FakeAppInfoRepository(failure: 'no platform'),
      );
      await pumpInScope(tester, const AboutPage(), scope: scope);
      expect(scope.appInfoRepository.callCount, 1);

      await tester.tap(find.text(l10n.commonRetry));
      await tester.pumpAndSettle();

      expect(scope.appInfoRepository.callCount, 2);
    });
  });

  group('AboutPage — debug unlock', () {
    /// Taps the version row [times] times.
    Future<void> tapVersion(WidgetTester tester, int times) async {
      for (var i = 0; i < times; i++) {
        await tester.tap(find.text(testAppInfo.version));
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    testWidgets('seven taps turn debug mode on when it is off', (tester) async {
      final scope = TestScope(
        debugSettingsRepository: FakeDebugSettingsRepository(debugMode: false),
      );
      await pumpInScope(tester, const AboutPage(), scope: scope);

      await tapVersion(tester, 7);

      expect(scope.debugSettingsRepository.savedDebugModes, equals([true]));
      expect(find.text(l10n.aboutDebugUnlocked), findsOneWidget);
    });

    testWidgets('six taps are not enough', (tester) async {
      final scope = TestScope(
        debugSettingsRepository: FakeDebugSettingsRepository(debugMode: false),
      );
      await pumpInScope(tester, const AboutPage(), scope: scope);

      await tapVersion(tester, 6);

      expect(scope.debugSettingsRepository.savedDebugModes, isEmpty);
      expect(find.text(l10n.aboutDebugUnlocked), findsNothing);
    });

    testWidgets('tapping does nothing while debug mode is already on', (
      tester,
    ) async {
      final scope = await pumpInScope(tester, const AboutPage());
      await tapVersion(tester, 10);
      expect(scope.debugSettingsRepository.savedDebugModes, isEmpty);
      expect(find.text(l10n.aboutDebugUnlocked), findsNothing);
    });
  });
}
