// Coverage surface.
//
// `flutter test --coverage` only instruments libraries that the test run
// actually loads, so a file nobody imports is absent from `lcov.info`
// entirely — not reported as 0%. That silently inflates the project total
// and lets whole screens ship untested while CI stays green.
//
// Importing every library here puts all of `lib/` into the report, so the
// "Total" floor in `tool/check_coverage.dart` means what it says. The test
// below keeps this list honest: add a file under `lib/` without importing it
// here and the test fails with the exact line to add.

// ignore_for_file: unused_import

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutterbase/app/bootstrap/app_router.dart';
import 'package:flutterbase/app/bootstrap/app_widget.dart';
import 'package:flutterbase/app/di/provider_overrides.dart';
import 'package:flutterbase/app/di/service_locator.dart';
import 'package:flutterbase/application/ports/app_logger.dart';
import 'package:flutterbase/application/ports/auth_session.dart';
import 'package:flutterbase/application/ports/device_profile_source.dart';
import 'package:flutterbase/application/ports/external_link_launcher.dart';
import 'package:flutterbase/application/ports/notification_channels.dart';
import 'package:flutterbase/application/ports/push_messaging.dart';
import 'package:flutterbase/application/ports/service_status.dart';
import 'package:flutterbase/application/ports/store_update_gateway.dart';
import 'package:flutterbase/application/usecases/app_info/get_app_info_usecase.dart';
import 'package:flutterbase/application/usecases/app_update/check_for_update_usecase.dart';
import 'package:flutterbase/application/usecases/app_update/dismiss_update_usecase.dart';
import 'package:flutterbase/application/usecases/app_update/open_update_download_usecase.dart';
import 'package:flutterbase/application/usecases/auth/get_current_account_usecase.dart';
import 'package:flutterbase/application/usecases/auth/sign_in_usecase.dart';
import 'package:flutterbase/application/usecases/auth/sign_out_usecase.dart';
import 'package:flutterbase/application/usecases/bookmark/add_bookmark_usecase.dart';
import 'package:flutterbase/application/usecases/bookmark/get_bookmark_usecase.dart';
import 'package:flutterbase/application/usecases/bookmark/list_bookmarks_usecase.dart';
import 'package:flutterbase/application/usecases/bookmark/open_bookmark_usecase.dart';
import 'package:flutterbase/application/usecases/bookmark/remove_bookmark_usecase.dart';
import 'package:flutterbase/application/usecases/debug/get_debug_settings_usecase.dart';
import 'package:flutterbase/application/usecases/debug/set_debug_mode_usecase.dart';
import 'package:flutterbase/application/usecases/debug/set_log_level_usecase.dart';
import 'package:flutterbase/application/usecases/language/get_language_preference_usecase.dart';
import 'package:flutterbase/application/usecases/language/set_language_preference_usecase.dart';
import 'package:flutterbase/application/usecases/notices/dismiss_notice_usecase.dart';
import 'package:flutterbase/application/usecases/notices/list_notices_usecase.dart';
import 'package:flutterbase/application/usecases/notices/mark_all_notices_read_usecase.dart';
import 'package:flutterbase/application/usecases/notices/mark_notice_read_usecase.dart';
import 'package:flutterbase/application/usecases/notices/open_notice_link_usecase.dart';
import 'package:flutterbase/application/usecases/push/open_push_tap_usecase.dart';
import 'package:flutterbase/application/usecases/push/prepare_notification_channels_usecase.dart';
import 'package:flutterbase/application/usecases/push/register_for_push_usecase.dart';
import 'package:flutterbase/application/usecases/push/unregister_from_push_usecase.dart';
import 'package:flutterbase/application/usecases/quality/auto_diagnostic_reporter.dart';
import 'package:flutterbase/application/usecases/quality/disable_quality_mode_usecase.dart';
import 'package:flutterbase/application/usecases/quality/enable_quality_mode_usecase.dart';
import 'package:flutterbase/application/usecases/quality/flush_diagnostic_reports_usecase.dart';
import 'package:flutterbase/application/usecases/quality/get_quality_mode_usecase.dart';
import 'package:flutterbase/application/usecases/quality/send_diagnostic_report_usecase.dart';
import 'package:flutterbase/application/usecases/service_status/check_service_usecase.dart';
import 'package:flutterbase/application/usecases/service_status/watch_service_outages_usecase.dart';
import 'package:flutterbase/application/usecases/store_update/check_store_update_usecase.dart';
import 'package:flutterbase/application/usecases/store_update/download_store_update_usecase.dart';
import 'package:flutterbase/application/usecases/store_update/install_store_update_usecase.dart';
import 'package:flutterbase/application/usecases/theme/get_theme_preference_usecase.dart';
import 'package:flutterbase/application/usecases/theme/set_theme_preference_usecase.dart';
import 'package:flutterbase/domain/entities/account.dart';
import 'package:flutterbase/domain/entities/app_info.dart';
import 'package:flutterbase/domain/entities/app_notice.dart';
import 'package:flutterbase/domain/entities/app_release.dart';
import 'package:flutterbase/domain/entities/bookmark.dart';
import 'package:flutterbase/domain/entities/device_profile.dart';
import 'package:flutterbase/domain/entities/diagnostic_report.dart';
import 'package:flutterbase/domain/entities/log_entry.dart';
import 'package:flutterbase/domain/entities/service_outage.dart';
import 'package:flutterbase/domain/errors/app_error.dart';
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
import 'package:flutterbase/domain/value_objects/app_language.dart';
import 'package:flutterbase/domain/value_objects/app_theme_mode.dart';
import 'package:flutterbase/domain/value_objects/bookmark_id.dart';
import 'package:flutterbase/domain/value_objects/diagnostic_reason.dart';
import 'package:flutterbase/domain/value_objects/log_level.dart';
import 'package:flutterbase/domain/value_objects/push_settings.dart';
import 'package:flutterbase/domain/value_objects/quality_mode.dart';
import 'package:flutterbase/domain/value_objects/random_uuid.dart';
import 'package:flutterbase/domain/value_objects/sign_in_settings.dart';
import 'package:flutterbase/infrastructure/api/web_api_client.dart';
import 'package:flutterbase/infrastructure/auth/dpop/device_key.dart';
import 'package:flutterbase/infrastructure/auth/dpop/dpop_proof_signer.dart';
import 'package:flutterbase/infrastructure/auth/dpop/server_clock.dart';
import 'package:flutterbase/infrastructure/auth/oidc_auth_session.dart';
import 'package:flutterbase/infrastructure/auth/oidc_client.dart';
import 'package:flutterbase/infrastructure/auth/secret_store.dart';
import 'package:flutterbase/infrastructure/database/app_database.dart';
import 'package:flutterbase/infrastructure/diagnostics/diagnostic_report_json.dart';
import 'package:flutterbase/infrastructure/diagnostics/platform_device_profile_source.dart';
import 'package:flutterbase/infrastructure/diagnostics/web_api_diagnostic_report_repository.dart';
import 'package:flutterbase/infrastructure/infrastructure_module.dart';
import 'package:flutterbase/infrastructure/links/url_launcher_external_link_launcher.dart';
import 'package:flutterbase/infrastructure/logging/persistent_app_logger.dart';
import 'package:flutterbase/infrastructure/notifications/local_notification_channels.dart';
import 'package:flutterbase/infrastructure/push/fid_registrations.dart';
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
import 'package:flutterbase/main.dart';
import 'package:flutterbase/presentation/formatting/local_time.dart';
import 'package:flutterbase/presentation/l10n/app_localizations.dart';
import 'package:flutterbase/presentation/l10n/app_localizations_en.dart';
import 'package:flutterbase/presentation/l10n/app_localizations_ja.dart';
import 'package:flutterbase/presentation/licenses/app_license_registry.dart';
import 'package:flutterbase/presentation/navigation/app_routes.dart';
import 'package:flutterbase/presentation/notifications/notification_channel_catalog.dart';
import 'package:flutterbase/presentation/pages/bookmarks/bookmark_detail_page.dart';
import 'package:flutterbase/presentation/pages/bookmarks/bookmark_form_dialog.dart';
import 'package:flutterbase/presentation/pages/bookmarks/bookmarks_page.dart';
import 'package:flutterbase/presentation/pages/main_page.dart';
import 'package:flutterbase/presentation/pages/system/about_page.dart';
import 'package:flutterbase/presentation/pages/system/account_page.dart';
import 'package:flutterbase/presentation/pages/system/debug_page.dart';
import 'package:flutterbase/presentation/pages/system/deep_link_page.dart';
import 'package:flutterbase/presentation/pages/system/logs_page.dart';
import 'package:flutterbase/presentation/pages/system/not_found_page.dart';
import 'package:flutterbase/presentation/providers/app_info_providers.dart';
import 'package:flutterbase/presentation/providers/app_providers.dart';
import 'package:flutterbase/presentation/providers/app_update_providers.dart';
import 'package:flutterbase/presentation/providers/auth_providers.dart';
import 'package:flutterbase/presentation/providers/bookmark_providers.dart';
import 'package:flutterbase/presentation/providers/debug_providers.dart';
import 'package:flutterbase/presentation/providers/language_providers.dart';
import 'package:flutterbase/presentation/providers/notice_providers.dart';
import 'package:flutterbase/presentation/providers/push_providers.dart';
import 'package:flutterbase/presentation/providers/quality_providers.dart';
import 'package:flutterbase/presentation/providers/service_status_providers.dart';
import 'package:flutterbase/presentation/providers/store_update_providers.dart';
import 'package:flutterbase/presentation/providers/theme_providers.dart';
import 'package:flutterbase/presentation/theme/app_colors.dart';
import 'package:flutterbase/presentation/theme/app_radius.dart';
import 'package:flutterbase/presentation/theme/app_spacing.dart';
import 'package:flutterbase/presentation/theme/app_text_styles.dart';
import 'package:flutterbase/presentation/theme/app_theme.dart';
import 'package:flutterbase/presentation/theme/theme.dart';
import 'package:flutterbase/presentation/widgets/maintenance/maintenance_view.dart';
import 'package:flutterbase/presentation/widgets/maintenance/service_outage_gate.dart';
import 'package:flutterbase/presentation/widgets/notices/notice_banner.dart';
import 'package:flutterbase/presentation/widgets/notices/notice_bell_button.dart';
import 'package:flutterbase/presentation/widgets/notices/notice_list_sheet.dart';
import 'package:flutterbase/presentation/widgets/notices/store_update_banner.dart';
import 'package:flutterbase/presentation/widgets/system/quality_mode_section.dart';
import 'package:flutterbase/presentation/widgets/ui/app_card.dart';
import 'package:flutterbase/presentation/widgets/ui/app_drawer.dart';
import 'package:flutterbase/presentation/widgets/ui/app_footer.dart';
import 'package:flutterbase/presentation/widgets/ui/app_header.dart';
import 'package:flutterbase/presentation/widgets/ui/app_identity_icon.dart';
import 'package:flutterbase/presentation/widgets/ui/app_license_launcher.dart';
import 'package:flutterbase/presentation/widgets/ui/app_primary_button.dart';
import 'package:flutterbase/presentation/widgets/ui/app_state_views.dart';
import 'package:flutterbase/presentation/widgets/ui/app_text_field.dart';
import 'package:flutterbase/presentation/widgets/ui/widgets.dart';
import 'package:flutterbase/shared/app_config.dart';
import 'package:flutterbase/shared/build_info.dart';

void main() {
  test('every library under lib/ is imported by this file', () {
    // The package name comes from pubspec.yaml, not from a literal here, so
    // `scripts/rename_app.sh` (which rewrites `package:<old>/` text) has
    // nothing to change in these lines — a name of another length would
    // otherwise re-wrap them and fail `dart format`.
    final package = RegExp(
      r'^name:\s*(\S+)',
      multiLine: true,
    ).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1)!;
    final onDisk = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .map((f) => f.path.replaceAll(r'\', '/'))
        .where((p) => p.endsWith('.dart'))
        .map((p) => "import 'package:$package/${p.substring('lib/'.length)}';")
        .toSet();

    final declared = File('test/coverage_surface_test.dart')
        .readAsLinesSync()
        .where((l) => l.startsWith("import 'package:$package/"))
        .toSet();

    expect(
      onDisk.difference(declared),
      isEmpty,
      reason:
          'Add the missing import(s) to test/coverage_surface_test.dart so '
          'the new library is included in the coverage total.',
    );
    expect(
      declared.difference(onDisk),
      isEmpty,
      reason:
          'Remove the stale import(s) from test/coverage_surface_test.dart — '
          'those libraries no longer exist.',
    );
  });
}
