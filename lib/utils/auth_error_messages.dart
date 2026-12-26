import '../api/api_client.dart';
import '../services/google_auth_service.dart';

/// Memetakan error login/registrasi (email maupun Google) ke pesan Indonesia.
String authErrorMessage(Object error) {
  if (error is ApiException) {
    if (error.statusCode == 409) {
      return 'Email ini sudah terdaftar dengan password. Silakan masuk dengan email dan password.';
    }
    final message = error.message.trim();
    if (error.statusCode == 401) {
      return message.isNotEmpty
          ? message
          : 'Login Google gagal diverifikasi. Silakan coba lagi.';
    }
    if (error.statusCode == null &&
        (message.startsWith('Tidak dapat terhubung') ||
            message.startsWith('Permintaan ke server terlalu lama'))) {
      return 'Tidak dapat terhubung ke server. Periksa koneksi internet lalu coba lagi.';
    }
    if (message.isNotEmpty) return message;
    return 'Tidak dapat terhubung ke server. Periksa koneksi internet lalu coba lagi.';
  }
  if (error is GoogleAuthException) return error.message;
  return 'Terjadi kesalahan. Silakan coba lagi.';
}
