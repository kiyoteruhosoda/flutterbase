import 'package:flutterbase/domain/value_objects/quality_mode.dart';

/// Keeps the person's answer to the quality improvement mode's consent.
abstract interface class QualityModeRepository {
  QualityMode load();

  Future<void> save(QualityMode mode);
}
