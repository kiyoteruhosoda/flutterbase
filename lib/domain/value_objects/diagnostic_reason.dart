/// Why a diagnostic report was sent (docs/adr/0020-quality-improvement-mode.md).
enum DiagnosticReason {
  /// The person pressed "send now" on the debug page.
  manual('manual'),

  /// An error nothing caught reached the Flutter or the platform dispatcher.
  crash('crash'),

  /// The app logged an error.
  error('error');

  const DiagnosticReason(this.wireName);

  /// The value the paired web app's `POST /api/app/diagnostics` takes.
  final String wireName;
}
