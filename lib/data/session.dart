import 'auth_repository.dart';
import 'family_repository.dart';

/// Akun yang sedang login dan ruang tempat ia bekerja.
/// Data keuangan disimpan per ruang ([spaceId] = email Kepala Keluarga).
abstract final class Session {
  static String get email => AuthRepository.instance.currentUser?.email ?? '';

  static String get spaceId {
    final user = AuthRepository.instance.currentUser;
    if (user != null && user.spaceId.isNotEmpty) return user.spaceId;
    return FamilyRepository.instance.spaceOf(email);
  }

  static FamilyRole get role {
    final roleName = AuthRepository.instance.currentUser?.role;
    if (roleName != null) {
      for (final value in FamilyRole.values) {
        if (value.name == roleName) return value;
      }
    }
    return FamilyRepository.instance.roleOf(email);
  }
}
