import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutterbase/app/bootstrap/app_widget.dart';
import 'package:flutterbase/app/di/provider_overrides.dart';
import 'package:flutterbase/app/di/service_locator.dart';
import 'package:flutterbase/application/ports/app_logger.dart';
import 'package:flutterbase/application/usecases/quality/auto_diagnostic_reporter.dart';
import 'package:flutterbase/application/usecases/quality/flush_diagnostic_reports_usecase.dart';
import 'package:flutterbase/presentation/licenses/app_license_registry.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Make the status bar transparent
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(statusBarColor: Colors.transparent),
  );

  // Lock to portrait (comment out if not needed)
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  // Initialise dependency injection
  await setupServiceLocator();

  // Errors nothing caught go to the log — and, with the quality improvement
  // mode on, to the paired web app as a crash report (docs/adr/0020-*).
  _recordUncaughtErrors();
  if (sl.isRegistered<FlushDiagnosticReportsUseCase>()) {
    unawaited(sl<FlushDiagnosticReportsUseCase>().execute());
  }

  // Register our own licences with LicenseRegistry
  AppLicenseRegistrar.register();

  // ProviderScope is the Riverpod root. Through overrides, the composition root
  // injects the implementations into the Presentation providers
  // (lib/app/di/provider_overrides.dart).
  runApp(
    ProviderScope(
      overrides: buildProviderOverrides(),
      child: const AppWidget(),
    ),
  );
}

/// Sends the errors no code caught to the log, where the quality improvement
/// mode picks them up as crashes. Flutter still prints them in a debug build.
void _recordUncaughtErrors() {
  void record(Object error, StackTrace? stack) {
    if (sl.isRegistered<AutoDiagnosticReporter>()) {
      sl<AutoDiagnosticReporter>().recordUncaught(error, stack);
    } else {
      sl<AppLogger>().error(
        '${AutoDiagnosticReporter.uncaughtTag} $error',
        error: error,
        stackTrace: stack,
      );
    }
  }

  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    record(details.exception, details.stack);
    previous?.call(details);
  };
  WidgetsBinding.instance.platformDispatcher.onError = (error, stack) {
    record(error, stack);
    return true;
  };
}
