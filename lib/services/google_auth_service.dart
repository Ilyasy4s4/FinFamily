import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Error yang berasal dari proses login Google di sisi perangkat.
class GoogleAuthException implements Exception {
  const GoogleAuthException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Kontrak tipis untuk Google Sign-In agar UI/data layer mudah diuji tanpa
/// bergantung pada plugin native.
abstract interface class GoogleAuthService {
  /// True jika platform didukung dan `GOOGLE_WEB_CLIENT_ID` tersedia.
  bool get isConfigured;

  /// Mengembalikan `idToken`, atau `null` jika pengguna membatalkan dialog.
  Future<String?> signIn();

  /// Keluar dari sesi Google agar pemilih akun muncul lagi. Best-effort.
  Future<void> signOut();
}

/// Implementasi produksi memakai `google_sign_in` 7.x (`Credential Manager`).
class GoogleSignInAuthService implements GoogleAuthService {
  GoogleSignInAuthService({String? webClientId, this.isSupportedOverride})
    : _webClientId =
          webClientId ?? const String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');

  final String _webClientId;
  final bool? isSupportedOverride;
  Future<void>? _initialization;

  bool get _platformSupported =>
      isSupportedOverride ??
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  @override
  bool get isConfigured => _platformSupported && _webClientId.trim().isNotEmpty;

  Future<void> _ensureInitialized() async {
    final existing = _initialization;
    if (existing != null) return existing;
    final future = GoogleSignIn.instance.initialize(
      serverClientId: _webClientId,
    );
    _initialization = future;
    try {
      await future;
    } catch (_) {
      // Izinkan percobaan ulang pada login berikutnya.
      _initialization = null;
      rethrow;
    }
  }

  @override
  Future<String?> signIn() async {
    if (!isConfigured) {
      throw const GoogleAuthException(
        'Login Google belum dikonfigurasi di perangkat ini.',
      );
    }
    try {
      await _ensureInitialized();
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw const GoogleAuthException(
          'Akun Google tidak mengembalikan token yang dibutuhkan. Coba lagi.',
        );
      }
      return idToken;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      debugPrint('Google Sign-In gagal: ${e.code} ${e.description ?? ''}');
      throw GoogleAuthException(_messageFor(e));
    } on GoogleAuthException {
      rethrow;
    } catch (e) {
      debugPrint('Google Sign-In error tak terduga: $e');
      throw const GoogleAuthException('Login Google gagal. Silakan coba lagi.');
    }
  }

  String _messageFor(GoogleSignInException e) {
    switch (e.code) {
      case GoogleSignInExceptionCode.clientConfigurationError:
      case GoogleSignInExceptionCode.providerConfigurationError:
        return 'Login Google belum dikonfigurasi dengan benar di perangkat ini.';
      case GoogleSignInExceptionCode.uiUnavailable:
        return 'Dialog login Google tidak dapat ditampilkan. Coba lagi.';
      case GoogleSignInExceptionCode.interrupted:
        return 'Proses login Google terputus. Silakan coba lagi.';
      case GoogleSignInExceptionCode.canceled:
        return '';
      default:
        return 'Login Google gagal. Silakan coba lagi.';
    }
  }

  @override
  Future<void> signOut() async {
    if (!isConfigured) return;
    try {
      await _ensureInitialized();
      await GoogleSignIn.instance.signOut();
    } catch (e) {
      // Logout lokal FinFamily tetap harus berhasil walau sign out SDK gagal.
      debugPrint('Google Sign-Out gagal: $e');
    }
  }
}
