import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutterbase/application/usecases/quality/send_diagnostic_report_usecase.dart';
import 'package:flutterbase/presentation/l10n/app_localizations.dart';
import 'package:flutterbase/presentation/providers/quality_providers.dart';
import 'package:flutterbase/presentation/theme/theme.dart';
import 'package:flutterbase/presentation/widgets/ui/widgets.dart';

/// The debug page's quality improvement mode: a switch that asks for consent
/// before it turns on, and "send now" while it is on
/// (docs/adr/0020-quality-improvement-mode.md).
class QualityModeSection extends ConsumerWidget {
  const QualityModeSection({super.key, required this.host});

  /// Where the reports go, named in the consent text.
  final String host;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final on = ref.watch(qualityModeProvider).isOn;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSectionHeader(title: l10n.qualitySection),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          padding: EdgeInsets.zero,
          child: SwitchListTile(
            value: on,
            onChanged: (value) => unawaited(_toggle(context, ref, value)),
            secondary: Icon(
              Icons.health_and_safety_outlined,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            title: Text(
              l10n.qualityToggle,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            subtitle: Text(
              on ? l10n.qualityToggleOn : l10n.qualityToggleOff,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.componentPadding,
              vertical: AppSpacing.xs,
            ),
          ),
        ),
        if (on) ...[
          const SizedBox(height: AppSpacing.sm),
          AppListCard(
            title: l10n.qualitySendNow,
            leading: const Icon(Icons.send_outlined),
            onTap: () => unawaited(_sendNow(context, ref)),
          ),
        ],
      ],
    );
  }

  Future<void> _toggle(BuildContext context, WidgetRef ref, bool value) async {
    final l10n = AppLocalizations.of(context);
    final notifier = ref.read(qualityModeProvider.notifier);
    if (!value) {
      await notifier.disable();
      if (context.mounted) _showSnackBar(context, l10n.qualityTurnedOff);
      return;
    }
    final agreed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.qualityConsentTitle),
        content: SingleChildScrollView(
          child: Text(l10n.qualityConsentBody(host)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.debugCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.qualityConsentAgree),
          ),
        ],
      ),
    );
    if (agreed != true) return;
    await notifier.enable();
    if (context.mounted) _showSnackBar(context, l10n.qualityTurnedOn);
  }

  Future<void> _sendNow(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final comment = await showDialog<String>(
      context: context,
      builder: (context) => const _SendNowDialog(),
    );
    if (comment == null) return; // backed out
    final outcome = await ref
        .read(qualityModeProvider.notifier)
        .sendNow(comment);
    if (!context.mounted) return;
    _showSnackBar(context, switch (outcome) {
      DiagnosticSendOutcome.sent => l10n.qualitySent,
      DiagnosticSendOutcome.queued => l10n.qualityQueued,
      DiagnosticSendOutcome.failed ||
      DiagnosticSendOutcome.off => l10n.qualitySendFailed,
    });
  }

  static void _showSnackBar(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

/// Asks what the person was doing; answers the text (maybe empty) on "send",
/// null on "cancel".
class _SendNowDialog extends StatefulWidget {
  const _SendNowDialog();

  @override
  State<_SendNowDialog> createState() => _SendNowDialogState();
}

class _SendNowDialogState extends State<_SendNowDialog> {
  final TextEditingController _comment = TextEditingController();

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.qualitySendNowTitle),
      content: TextField(
        controller: _comment,
        maxLines: 4,
        maxLength: SendDiagnosticReportUseCase.maxCommentLength,
        decoration: InputDecoration(hintText: l10n.qualitySendNowHint),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.debugCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_comment.text),
          child: Text(l10n.qualitySend),
        ),
      ],
    );
  }
}
