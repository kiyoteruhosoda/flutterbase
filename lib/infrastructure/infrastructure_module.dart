import 'dart:io';

import 'package:flutterbase/application/ports/app_logger.dart';
import 'package:flutterbase/application/ports/auth_session.dart';
import 'package:flutterbase/application/ports/device_profile_source.dart';
import 'package:flutterbase/application/ports/external_link_launcher.dart';
import 'package:flutterbase/application/ports/notification_channels.dart';
import 'package:flutterbase/application/ports/push_messaging.dart';
import 'package:flutterbase/application/ports/service_status.dart';
import 'package:flutterbase/application/ports/store_update_gateway.dart';
import 'package:flutterbase/domain/repositories/app_info_repository.dart';
import 'package:flutterbase/domain/repositories/app_notice_repository.dart';
import 'package:flutterbase/domain/repositories/app_release_repository.dart';
import 'package:flutterbase/domain/repositories/bookmark_repository.dart';
import 'package:flutterbase/domain/repositories/debug_settings_repository.dart';
import 'package:flutterbase/domain/repositories/device_registration_repository.dart';
import 'package:flutterbase/domain/repositories/diagnostic_report_repository.dart';
import 'package:flutterbase/domain/repositories/dismissed_update_repository.dart';
import 'package:flutterbase/domain/repositories/language_preference_repository.dart';
import 'package:flutterbase/domain/repositories/quality_mode_repository.dart';
import 'package:flutterbase/domain/repositories/theme_preference_repository.dart';
import 'package:flutterbase/domain/value_objects/push_settings.dart';
import 'package:flutterbase/domain/value_objects/sign_in_settings.dart';
import 'package:flutterbase/infrastructure/api/web_api_client.dart';
import 'package:flutterbase/infrastructure/auth/dpop/device_key.dart';
import 'package:flutterbase/infrastructure/auth/dpop/dpop_proof_signer.dart';
import 'package:flutterbase/infrastructure/auth/dpop/server_clock.dart';
import 'package:flutterbase/infrastructure/auth/oidc_auth_session.dart';
import 'package:flutterbase/infrastructure/auth/oidc_client.dart';
import 'package:flutterbase/infrastructure/auth/secret_store.dart';
import 'package:flutterbase/infrastructure/database/app_database.dart';
import 'package:flutterbase/infrastructure/diagnostics/platform_device_profile_source.dart';
import 'package:flutterbase/infrastructure/diagnostics/web_api_diagnostic_report_repository.dart';
import 'package:flutterbase/infrastructure/links/url_launcher_external_link_launcher.dart';
import 'package:flutterbase/infrastructure/logging/persistent_app_logger.dart';
import 'package:flutterbase/infrastructure/notifications/local_notification_channels.dart';
import 'package:flutterbase/infrastructure/push/firebase_push_messaging.dart';
import 'package:flutterbase/infrastructure/repositories/package_info_app_info_repository.dart';
import 'package:flutterbase/infrastructure/repositories/shared_preferences_debug_settings_repository.dart';
import 'package:flutterbase/infrastructure/repositories/shared_preferences_dismissed_update_repository.dart';
import 'package:flutterbase/infrastructure/repositories/shared_preferences_language_preference_repository.dart';
import 'package:flutterbase/infrastructure/repositories/shared_preferences_quality_mode_repository.dart';
import 'package:flutterbase/infrastructure/repositories/shared_preferences_theme_preference_repository.dart';
import 'package:flutterbase/infrastructure/repositories/sqflite_bookmark_repository.dart';
import 'package:flutterbase/infrastructure/repositories/web_api_app_notice_repository.dart';
import 'package:flutterbase/infrastructure/repositories/web_api_app_release_repository.dart';
import 'package:flutterbase/infrastructure/repositories/web_api_device_registration_repository.dart';
import 'package:flutterbase/infrastructure/store/play_store_update_gateway.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Everything Infrastructure offers the rest of the app, exposed only as
/// Domain interfaces and Application ports.
///
/// [create] owns the whole adapter set-up sequence — opening the key-value
/// store, restoring the saved log level, opening the first log file, opening
/// the SQLite database — so that the composition root never has to name a
/// storage technology. That is what keeps `SharedPreferences`, `Database`,
/// `dart:io`, and friends confined to this layer, which
/// `tool/check_architecture.dart` verifies.
final class InfrastructureModule {
  const InfrastructureModule._({
    required this.appLogger,
    required this.debugSettings,
    required this.themePreference,
    required this.languagePreference,
    required this.appInfo,
    required this.bookmarks,
    required this.externalLinks,
    required this.dismissedUpdates,
    required this.storeUpdates,
    required this.notificationChannels,
    required this.qualityMode,
    required this.deviceProfile,
    required this.web,
  });

  /// Opens every adapter and returns them wired and ready.
  ///
  /// Ordering matters: the debug-settings store has to be readable before the
  /// logger starts, so the very first log line is already filtered at the
  /// level the user chose. The database opens after the logger so that a
  /// migration failure is recorded rather than swallowed.
  ///
  /// [signIn] is the optional sign-in: when it is off (the template's default)
  /// no auth or web-API adapter is built at all and [web] is null.
  ///
  /// [push] is the optional Firebase project for notifications. Firebase is
  /// started only when it is on *and* the sign-in is on (a device is
  /// registered as the signed-in person); a failure to start is logged and the
  /// app goes on without notifications (docs/adr/0010-*).
  static Future<InfrastructureModule> create({
    SignInSettings signIn = const SignInSettings.disabled(),
    PushSettings push = const PushSettings.disabled(),
  }) async {
    final preferences = await SharedPreferences.getInstance();

    final debugSettings = SharedPreferencesDebugSettingsRepository(preferences);

    final logger = PersistentAppLogger();
    await logger.init(savedLevel: debugSettings.getMinLogLevel());

    final database = await AppDatabase.open();
    logger.info(
      '[Infrastructure] SQLite ready — ${AppDatabase.fileName} '
      'v${AppDatabase.schemaVersion}',
    );

    return InfrastructureModule._(
      appLogger: logger,
      debugSettings: debugSettings,
      themePreference: SharedPreferencesThemePreferenceRepository(preferences),
      languagePreference: SharedPreferencesLanguagePreferenceRepository(
        preferences,
      ),
      appInfo: const PackageInfoAppInfoRepository(),
      bookmarks: SqfliteBookmarkRepository(database),
      externalLinks: const UrlLauncherExternalLinkLauncher(),
      dismissedUpdates: SharedPreferencesDismissedUpdateRepository(preferences),
      storeUpdates: PlayStoreUpdateGateway(logger),
      notificationChannels: LocalNotificationChannels(),
      qualityMode: SharedPreferencesQualityModeRepository(preferences),
      deviceProfile: const PlatformDeviceProfileSource(),
      web: webModuleFor(
        signIn,
        pushMessaging: signIn.isEnabled ? await _startPush(push, logger) : null,
      ),
    );
  }

  /// The sign-in adapter for [settings], or null when the sign-in is off.
  ///
  /// [dpop] binds the tokens to this phone's key
  /// (docs/adr/0015-dpop-device-key.md); the Keystore's when not given.
  static AuthSession? authSessionFor(
    SignInSettings settings, {
    DpopProofSigner? dpop,
  }) {
    if (!settings.isEnabled) return null;
    final signer = dpop ?? keystoreDpopSigner();
    return OidcAuthSession(
      WebAuthOidcClient(settings, dpop: signer),
      const FlutterSecureStorageSecretStore(),
      dpop: signer,
    );
  }

  /// The app's DPoP signer over its own Android Keystore key.
  static DpopProofSigner keystoreDpopSigner() =>
      DpopProofSigner(const KeystoreDeviceKey(), ServerClock());

  /// The sign-in and the paired web app's API behind it, or null when the
  /// sign-in is off. [pushMessaging] is FCM, when it was started.
  static WebModule? webModuleFor(
    SignInSettings settings, {
    PushMessaging? pushMessaging,
  }) {
    final dpop = keystoreDpopSigner();
    final session = authSessionFor(settings, dpop: dpop);
    if (session == null) return null;
    final api = WebApiClient(session, settings.webBaseUrl, clock: dpop.clock);
    return WebModule._(
      authSession: session,
      appReleases: WebApiAppReleaseRepository(api),
      notices: WebApiAppNoticeRepository(api),
      deviceRegistrations: WebApiDeviceRegistrationRepository(api),
      diagnosticReports: WebApiDiagnosticReportRepository(
        api,
        _diagnosticsOutbox,
      ),
      serviceStatus: api,
      pushMessaging: pushMessaging,
    );
  }

  /// Where diagnostic reports wait until the paired web app has them
  /// (docs/adr/0020-*): the app's own storage, out of the person's reach.
  static Future<Directory> _diagnosticsOutbox() async {
    final base = await getApplicationSupportDirectory();
    return Directory('${base.path}/diagnostics_outbox');
  }

  /// Starts Firebase for [settings], or answers null when it is off or fails.
  static Future<PushMessaging?> _startPush(
    PushSettings settings,
    AppLogger logger,
  ) async {
    if (!settings.isEnabled) return null;
    try {
      final messaging = await FirebasePushMessaging.start(settings);
      logger.info('[Infrastructure] FCM ready — $settings');
      return messaging;
    } on Exception catch (e) {
      logger.error('[Infrastructure] FCM did not start', error: e);
      return null;
    }
  }

  final AppLogger appLogger;
  final DebugSettingsRepository debugSettings;
  final ThemePreferenceRepository themePreference;
  final LanguagePreferenceRepository languagePreference;
  final AppInfoRepository appInfo;
  final BookmarkRepository bookmarks;
  final ExternalLinkLauncher externalLinks;
  final DismissedUpdateRepository dismissedUpdates;

  /// Google Play's in-app updates (docs/adr/0012-*). Always present: a copy
  /// Play did not install simply hears "nothing" from it.
  final StoreUpdateGateway storeUpdates;

  /// The device's notification channels and their groups
  /// (docs/adr/0014-*). Always present; the template creates its channels
  /// only when FCM is on (see the service locator).
  final NotificationChannels notificationChannels;

  /// The person's answer to the quality improvement mode's consent
  /// (docs/adr/0020-*). Always present; reports need [web] as well.
  final QualityModeRepository qualityMode;

  /// What a diagnostic report says about this phone.
  final DeviceProfileSource deviceProfile;

  /// Null unless the build carries the sign-in settings.
  final WebModule? web;

  /// Null unless the build carries the sign-in settings.
  AuthSession? get authSession => web?.authSession;
}

/// What exists only with the optional sign-in: the session, and the paired
/// web app's API called with its access token
/// (docs/adr/0009-update-notice-and-server-notices.md).
final class WebModule {
  const WebModule._({
    required this.authSession,
    required this.appReleases,
    required this.notices,
    required this.deviceRegistrations,
    required this.diagnosticReports,
    required this.serviceStatus,
    required this.pushMessaging,
  });

  final AuthSession authSession;
  final AppReleaseRepository appReleases;
  final AppNoticeRepository notices;
  final DeviceRegistrationRepository deviceRegistrations;

  /// The quality improvement mode's reports (docs/adr/0020-*).
  final DiagnosticReportRepository diagnosticReports;

  /// The edge's `503` on the calls above, and the recheck behind the
  /// maintenance screen (docs/adr/0011-in-app-maintenance-screen.md).
  final ServiceStatus serviceStatus;

  /// FCM on this device; null unless the build carries the Firebase settings
  /// and Firebase started (docs/adr/0010-notifications-through-fcm.md).
  final PushMessaging? pushMessaging;
}
