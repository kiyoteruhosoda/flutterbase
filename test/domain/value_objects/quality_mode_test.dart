import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutterbase/domain/value_objects/diagnostic_reason.dart';
import 'package:flutterbase/domain/value_objects/quality_mode.dart';
import 'package:flutterbase/domain/value_objects/random_uuid.dart';

void main() {
  group('QualityMode', () {
    test('off is not on', () {
      expect(const QualityMode.off().isOn, isFalse);
    });

    test('the current consent with an installation id is on', () {
      expect(
        QualityMode(
          consentVersion: QualityMode.currentConsentVersion,
          consentedAt: DateTime.utc(2026),
          installationId: 'id',
        ).isOn,
        isTrue,
      );
    });

    test('an older consent reads as off until the person agrees again', () {
      expect(
        QualityMode(
          consentVersion: QualityMode.currentConsentVersion - 1,
          consentedAt: DateTime.utc(2026),
          installationId: 'id',
        ).isOn,
        isFalse,
      );
    });

    test('a consent without an installation id is off', () {
      expect(
        const QualityMode(
          consentVersion: QualityMode.currentConsentVersion,
          consentedAt: null,
          installationId: null,
        ).isOn,
        isFalse,
      );
    });
  });

  group('DiagnosticReason', () {
    test('wire names match the server contract', () {
      expect(DiagnosticReason.values.map((r) => r.wireName), <String>[
        'manual',
        'crash',
        'error',
      ]);
    });
  });

  group('randomUuidV4', () {
    test('is a version 4, RFC 4122 variant UUID', () {
      final id = randomUuidV4(Random(7));
      expect(
        id,
        matches(
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-'
            r'[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
          ),
        ),
      );
    });

    test('differs from call to call', () {
      final random = Random(7);
      expect(randomUuidV4(random), isNot(randomUuidV4(random)));
    });
  });
}
