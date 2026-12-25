import 'package:flutter_test/flutter_test.dart';

import 'package:finfamily/services/google_auth_service.dart';

void main() {
  group('GoogleSignInAuthService konfigurasi', () {
    test('tidak dikonfigurasi jika client ID kosong', () {
      final service = GoogleSignInAuthService(
        webClientId: '',
        isSupportedOverride: true,
      );
      expect(service.isConfigured, isFalse);
    });

    test('tidak dikonfigurasi di platform yang tidak didukung', () {
      final service = GoogleSignInAuthService(
        webClientId: 'web-client-id',
        isSupportedOverride: false,
      );
      expect(service.isConfigured, isFalse);
    });

    test('dikonfigurasi jika client ID ada dan platform didukung', () {
      final service = GoogleSignInAuthService(
        webClientId: 'web-client-id',
        isSupportedOverride: true,
      );
      expect(service.isConfigured, isTrue);
    });

    test('signIn gagal jelas jika belum dikonfigurasi', () async {
      final service = GoogleSignInAuthService(
        webClientId: '',
        isSupportedOverride: true,
      );

      await expectLater(
        service.signIn(),
        throwsA(
          isA<GoogleAuthException>().having(
            (e) => e.message,
            'message',
            contains('belum dikonfigurasi'),
          ),
        ),
      );
    });

    test('signOut no-op jika belum dikonfigurasi', () async {
      final service = GoogleSignInAuthService(
        webClientId: '',
        isSupportedOverride: true,
      );

      await expectLater(service.signOut(), completes);
    });
  });
}
