import 'package:google_sign_in/google_sign_in.dart';

/// Hasil autentikasi Google. [idToken] disimpan untuk backend NestJS nanti;
/// saat ini belum dipakai.
class GoogleAuthResult {
  const GoogleAuthResult({
    required this.name,
    required this.email,
    required this.idToken,
  });

  final String name;
  final String email;
  final String? idToken;
}

/// Pembungkus [GoogleSignIn] (API v7). Client ID hanya datang dari
/// `--dart-define=GOOGLE_SERVER_CLIENT_ID=...`, tidak pernah disimpan di kode.
class GoogleAuthService {
  GoogleAuthService._();

  static final GoogleAuthService instance = GoogleAuthService._();

  static const _serverClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
  );

  bool _initialized = false;

  Future<void> _ensureInitialized() async {
    if (_initialized) return;
    await GoogleSignIn.instance.initialize(
      serverClientId: _serverClientId.isEmpty ? null : _serverClientId,
    );
    _initialized = true;
  }

  /// Mengembalikan data akun Google, atau null jika pengguna membatalkan.
  /// Kesalahan lain dilempar agar pemanggil bisa menampilkan pesan gagal.
  Future<GoogleAuthResult?> signIn() async {
    await _ensureInitialized();
    try {
      final account = await GoogleSignIn.instance.authenticate();
      return GoogleAuthResult(
        name: account.displayName ?? '',
        email: account.email,
        idToken: account.authentication.idToken,
      );
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
  }

  Future<void> signOut() async {
    if (!_initialized) return;
    await GoogleSignIn.instance.signOut();
  }
}
