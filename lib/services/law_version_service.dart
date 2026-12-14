import '../data/repository.dart';
import '../models/law_version.dart';

/// Thrown when a rule version is part of a saved month and therefore locked.
class LawVersionInUseException implements Exception {
  const LawVersionInUseException();

  static const String message =
      'این نسخه در محاسبات ذخیره‌شده استفاده شده و قابل حذف نیست.';

  @override
  String toString() => message;
}

/// Result of saving an edit, so the UI can explain what happened.
class LawVersionEditResult {
  const LawVersionEditResult({
    required this.version,
    required this.createdNewVersion,
  });

  final LawVersion version;

  /// True when a new row was inserted because the old row is referenced by a
  /// saved month.
  final bool createdNewVersion;
}

/// Enforces the snapshot rule for rule versions.
///
/// * A version used by any saved `monthly_calcs` row is never changed and
///   never deleted.
/// * Editing such a version inserts a new row and leaves the old one intact.
/// * A version that no saved month uses can be edited in place or deleted.
class LawVersionService {
  LawVersionService(this.repository);

  final Repository repository;

  Future<bool> isReferenced(int id) => repository.isLawVersionReferenced(id);

  /// Deletes [id]. Throws [LawVersionInUseException] when a saved month uses
  /// the version.
  Future<void> delete(int id) async {
    if (await repository.isLawVersionReferenced(id)) {
      throw const LawVersionInUseException();
    }
    await repository.deleteLawVersion(id);
  }

  /// Saves [edited].
  ///
  /// A version with no id is inserted. A version that no saved month uses is
  /// updated in place (same id, fresh `updated_at`). A version that is used by
  /// a saved month is copied into a new row.
  Future<LawVersionEditResult> save(LawVersion edited, {DateTime? now}) async {
    final DateTime stamp = now ?? DateTime.now();
    final int? id = edited.id;

    if (id == null) {
      final int newId = await repository.insertLawVersion(
        edited.copyWith(updatedAt: stamp),
      );
      return LawVersionEditResult(
        version: edited.copyWith(id: newId, updatedAt: stamp),
        createdNewVersion: true,
      );
    }

    if (await repository.isLawVersionReferenced(id)) {
      final int newId = await repository.insertLawVersion(
        edited.copyWith(id: null, updatedAt: stamp),
      );
      return LawVersionEditResult(
        version: edited.copyWith(id: newId, updatedAt: stamp),
        createdNewVersion: true,
      );
    }

    final LawVersion updated = edited.copyWith(updatedAt: stamp);
    await repository.updateLawVersion(updated);
    return LawVersionEditResult(version: updated, createdNewVersion: false);
  }
}
