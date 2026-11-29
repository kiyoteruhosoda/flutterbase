import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutterbase/application/usecases/quality/disable_quality_mode_usecase.dart';
import 'package:flutterbase/application/usecases/quality/enable_quality_mode_usecase.dart';
import 'package:flutterbase/application/usecases/quality/get_quality_mode_usecase.dart';
import 'package:flutterbase/application/usecases/quality/send_diagnostic_report_usecase.dart';
import 'package:flutterbase/domain/value_objects/diagnostic_reason.dart';
import 'package:flutterbase/domain/value_objects/quality_mode.dart';
import 'package:flutterbase/presentation/providers/app_providers.dart';

// ─── Seams ─────────────────────────────────────────────────────────────────
//
// Null unless the build carries the sign-in: the reports go to the paired web
// app (docs/adr/0020-quality-improvement-mode.md). The debug page shows no
// quality improvement mode while they are null.

final Provider<GetQualityModeUseCase?> getQualityModeUseCaseProvider =
    Provider<GetQualityModeUseCase?>((ref) => null);

final Provider<EnableQualityModeUseCase?> enableQualityModeUseCaseProvider =
    Provider<EnableQualityModeUseCase?>((ref) => null);

final Provider<DisableQualityModeUseCase?> disableQualityModeUseCaseProvider =
    Provider<DisableQualityModeUseCase?>((ref) => null);

final Provider<SendDiagnosticReportUseCase?>
sendDiagnosticReportUseCaseProvider = Provider<SendDiagnosticReportUseCase?>(
  (ref) => null,
);

/// Whether this build can offer the quality improvement mode at all.
final Provider<bool> qualityModeAvailableProvider = Provider<bool>(
  (ref) =>
      ref.watch(getQualityModeUseCaseProvider) != null &&
      ref.watch(enableQualityModeUseCaseProvider) != null &&
      ref.watch(disableQualityModeUseCaseProvider) != null &&
      ref.watch(sendDiagnosticReportUseCaseProvider) != null,
);

// ─── State ─────────────────────────────────────────────────────────────────

/// The person's answer to the consent; [QualityMode.off] when unavailable.
final NotifierProvider<QualityModeNotifier, QualityMode> qualityModeProvider =
    NotifierProvider<QualityModeNotifier, QualityMode>(QualityModeNotifier.new);

/// Loads the stored consent, and turns the mode on (after the consent dialog)
/// or off.
class QualityModeNotifier extends Notifier<QualityMode> {
  @override
  QualityMode build() =>
      ref.read(getQualityModeUseCaseProvider)?.execute() ??
      const QualityMode.off();

  /// Records the consent and turns the mode on.
  Future<void> enable() async {
    final usecase = ref.read(enableQualityModeUseCaseProvider);
    if (usecase == null) return;
    state = await usecase.execute();
  }

  /// Turns the mode off and drops the reports still waiting.
  Future<void> disable() async {
    final usecase = ref.read(disableQualityModeUseCaseProvider);
    if (usecase == null) return;
    await usecase.execute();
    state = const QualityMode.off();
  }

  /// Sends a report now, with what the person wrote.
  Future<DiagnosticSendOutcome> sendNow(String? comment) async {
    final usecase = ref.read(sendDiagnosticReportUseCaseProvider);
    if (usecase == null) return DiagnosticSendOutcome.off;
    ref.read(appLoggerProvider).info('[Quality] send now requested');
    return usecase.execute(DiagnosticReason.manual, comment: comment);
  }
}
