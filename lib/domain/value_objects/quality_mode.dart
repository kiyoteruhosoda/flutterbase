/// Whether the person agreed to send diagnostics to the paired web app, and
/// to which version of the consent text
/// (docs/adr/0020-quality-improvement-mode.md).
///
/// The mode is on only for the consent the app shows today: when what is sent
/// changes, [currentConsentVersion] goes up and the mode reads as off until
/// the person agrees again.
final class QualityMode {
  const QualityMode({
    required this.consentVersion,
    required this.consentedAt,
    required this.installationId,
  });

  /// Never agreed, or agreed and turned it off again.
  const QualityMode.off()
    : consentVersion = null,
      consentedAt = null,
      installationId = null;

  /// The version of the consent text the debug page shows. Raise it whenever
  /// the report carries something new.
  static const int currentConsentVersion = 1;

  /// The consent text the person agreed to; null when they have not.
  final int? consentVersion;

  /// When they agreed (UTC); null when they have not.
  final DateTime? consentedAt;

  /// A random id made at consent and dropped when the mode is turned off, so
  /// the reports from one phone can be told apart without naming the phone.
  final String? installationId;

  /// Whether reports may be sent.
  bool get isOn =>
      consentVersion == currentConsentVersion && installationId != null;
}
