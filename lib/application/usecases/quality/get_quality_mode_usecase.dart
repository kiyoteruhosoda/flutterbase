import 'package:flutterbase/domain/repositories/quality_mode_repository.dart';
import 'package:flutterbase/domain/value_objects/quality_mode.dart';

/// The person's current answer to the quality improvement mode's consent.
final class GetQualityModeUseCase {
  const GetQualityModeUseCase(this._repository);

  final QualityModeRepository _repository;

  QualityMode execute() => _repository.load();
}
