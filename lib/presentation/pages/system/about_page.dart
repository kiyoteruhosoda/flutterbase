import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutterbase/domain/entities/app_info.dart';
import 'package:flutterbase/domain/errors/app_error.dart';
import 'package:flutterbase/presentation/l10n/app_localizations.dart';
import 'package:flutterbase/presentation/providers/app_info_providers.dart';
import 'package:flutterbase/presentation/providers/debug_providers.dart';
import 'package:flutterbase/presentation/theme/theme.dart';
import 'package:flutterbase/presentation/widgets/ui/widgets.dart';
import 'package:flutterbase/shared/app_config.dart';

/// About / version information page.
class AboutPage extends ConsumerStatefulWidget {
  const AboutPage({super.key});

  @override
  ConsumerState<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends ConsumerState<AboutPage> {
  static const int _debugUnlockTapCount = 7;

  /// Local to the screen — nothing outside it cares how far a user has got
  /// through the unlock gesture, so it stays out of Riverpod.
  int _versionTapCount = 0;

  Future<void> _onVersionTapped() async {
    if (ref.read(debugModeProvider)) {
      _versionTapCount = 0;
      return;
    }
    _versionTapCount++;
    if (_versionTapCount < _debugUnlockTapCount) return;
    _versionTapCount = 0;
    await ref.read(debugModeProvider.notifier).setEnabled(true);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppLocalizations.of(context).aboutDebugUnlocked)),
    );
  }

  /// The rows of the info card, in the order they are shown.
  static List<(String, String)> _rows(AppLocalizations l10n, AppInfo info) => [
    (l10n.aboutVersion, info.version),
    (l10n.aboutBuildNumber, info.buildNumber),
    (l10n.aboutGitCommit, info.gitCommit),
    (l10n.aboutFlutterVersion, info.flutterVersion),
    (l10n.aboutDartVersion, info.dartVersion),
    (l10n.aboutPlatform, l10n.aboutPlatformValue),
  ];

  /// Everything on the screen as plain text, for pasting into a report.
  static String _allRows(AppLocalizations l10n, AppInfo info) {
    final buffer = StringBuffer()..writeln(AppConfig.appName);
    for (final (label, value) in _rows(l10n, info)) {
      buffer.writeln('$label: $value');
    }
    return buffer.toString();
  }

  void _copy(String text) {
    unawaited(Clipboard.setData(ClipboardData(text: text)));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).aboutCopied)),
      );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppMainHeader(
        title: l10n.aboutTitle,
        actions: [
          if (ref.watch(appInfoProvider) case AsyncData<AppInfo>(:final value))
            IconButton(
              icon: const Icon(Icons.copy_all_outlined),
              tooltip: l10n.aboutCopyAll,
              onPressed: () => _copy(_allRows(l10n, value)),
            ),
        ],
      ),
      body: switch (ref.watch(appInfoProvider)) {
        AsyncLoading<AppInfo>() => const AppLoadingView(),
        AsyncError<AppInfo>(:final error) => AppErrorView(
          message: error is AppError ? error.message : l10n.commonError,
          onRetry: () => ref.invalidate(appInfoProvider),
        ),
        AsyncData<AppInfo>(value: final info) => _buildContent(
          context,
          colorScheme,
          info,
        ),
      },
    );
  }

  Widget _buildContent(
    BuildContext context,
    ColorScheme colorScheme,
    AppInfo info,
  ) {
    final l10n = AppLocalizations.of(context);
    final rows = _rows(l10n, info);
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.pageMargin),
      children: [
        const SizedBox(height: AppSpacing.xl),
        const Center(child: AppIdentityIcon()),
        const SizedBox(height: AppSpacing.xl),
        // The name and the description are selectable so a person can copy
        // them; the rows below copy on a long press.
        Center(
          child: SelectableText(
            AppConfig.appName,
            style: Theme.of(context).textTheme.headlineSmall,
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Center(
          child: SelectableText(
            AppConfig.appDescription,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: colorScheme.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),
        AppCard(
          child: Column(
            children: [
              for (final (index, (label, value)) in rows.indexed) ...[
                if (index > 0) const Divider(height: AppSpacing.xl),
                _InfoRow(
                  label: label,
                  value: value,
                  // Only the version row hides the debug unlock gesture.
                  onTap: index == 0 ? _onVersionTapped : null,
                  onLongPress: () => _copy(value),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          l10n.aboutCopyHint,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: colorScheme.onSurfaceVariant),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

/// One label/value line of the info card.
///
/// A long press copies the value. Selectable text is not used here: it reads
/// quick taps as double and triple taps, which would swallow the version
/// row's seven-tap gesture.
class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.label,
    required this.value,
    required this.onLongPress,
    this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onLongPress;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Flexible(
            child: Text(
              value,
              style: textTheme.bodyMedium,
              textAlign: TextAlign.end,
            ),
          ),
        ],
      ),
    );
  }
}
