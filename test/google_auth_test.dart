import 'package:finfamily/data/auth_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => AuthRepository.instance.reset());

  group('signInWithGoogle', () {
    test('email baru membuat akun tanpa password dan setup belum selesai', () {
      final user = AuthRepository.instance.signInWithGoogle(
        name: 'Budi Santoso',
        email: 'Budi.Santoso@gmail.com',
      );

      expect(user, isNotNull);
      expect(user!.email, 'budi.santoso@gmail.com');
      expect(user.name, 'Budi Santoso');
      expect(user.password, isNull);
      expect(user.isGoogle, isTrue);
      expect(user.setupDone, isFalse);
      expect(AuthRepository.instance.currentUser, same(user));
    });

    test('nama kosong memakai email sebagai nama', () {
      final user = AuthRepository.instance.signInWithGoogle(
        name: '   ',
        email: 'kosong@gmail.com',
      );

      expect(user!.name, 'kosong@gmail.com');
    });

    test('email yang sudah terdaftar dengan password ditolak', () {
      final user = AuthRepository.instance.signInWithGoogle(
        name: 'Ilyas',
        email: 'ilyas@gmail.com',
      );

      expect(user, isNull);
      expect(AuthRepository.instance.currentUser, isNull);
      expect(AuthRepository.instance.emailExists('ilyas@gmail.com'), isTrue);
    });

    test('email Google yang sama ditolak saat masuk kedua kali', () {
      AuthRepository.instance.signInWithGoogle(
        name: 'Budi',
        email: 'budi@gmail.com',
      );
      AuthRepository.instance.logout();

      final second = AuthRepository.instance.signInWithGoogle(
        name: 'Budi',
        email: 'budi@gmail.com',
      );

      expect(second, isNull);
      expect(AuthRepository.instance.currentUser, isNull);
    });

    test('login password menolak akun Google tanpa password', () {
      AuthRepository.instance.signInWithGoogle(
        name: 'Budi',
        email: 'budi@gmail.com',
      );
      AuthRepository.instance.logout();

      final user = AuthRepository.instance.login('budi@gmail.com', '');

      expect(user, isNull);
      expect(AuthRepository.instance.currentUser, isNull);
    });

    test('akun seed tetap masuk dengan password', () {
      final user = AuthRepository.instance.login(
        'ilyas@gmail.com',
        'Keluarga123',
      );

      expect(user, isNotNull);
      expect(user!.isGoogle, isFalse);
      expect(user.password, 'Keluarga123');
    });
  });
}
