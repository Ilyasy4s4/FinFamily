import 'package:flutter_test/flutter_test.dart';

import 'package:finfamily/api/api_client.dart';
import 'package:finfamily/services/google_auth_service.dart';
import 'package:finfamily/utils/auth_error_messages.dart';

void main() {
  test('409 Conflict memberi pesan email sudah terdaftar dengan password', () {
    expect(
      authErrorMessage(
        const ApiException('Email sudah terdaftar', statusCode: 409),
      ),
      'Email ini sudah terdaftar dengan password. Silakan masuk dengan email dan password.',
    );
  });

  test('401 memakai pesan jelas dari backend', () {
    expect(
      authErrorMessage(
        const ApiException('Token Google tidak valid', statusCode: 401),
      ),
      'Token Google tidak valid',
    );
  });

  test('401 tanpa pesan memberi fallback verifikasi', () {
    expect(
      authErrorMessage(const ApiException('', statusCode: 401)),
      contains('verifikasi'),
    );
  });

  test('gangguan koneksi memberi pesan koneksi internet', () {
    expect(
      authErrorMessage(
        const ApiException(
          'Tidak dapat terhubung ke server FinFamily. Pastikan backend berjalan dan alamat API benar.',
        ),
      ),
      'Tidak dapat terhubung ke server. Periksa koneksi internet lalu coba lagi.',
    );
  });

  test('GoogleAuthException memakai pesannya', () {
    expect(
      authErrorMessage(
        const GoogleAuthException('Login Google belum dikonfigurasi.'),
      ),
      'Login Google belum dikonfigurasi.',
    );
  });

  test('error tak dikenal memberi pesan umum', () {
    expect(
      authErrorMessage(Exception('boom')),
      'Terjadi kesalahan. Silakan coba lagi.',
    );
  });
}
