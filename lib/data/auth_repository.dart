import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import '../api/json_utils.dart';
import '../services/google_auth_service.dart';
import 'app_sync.dart';

/// Akun yang sedang login. Di mode remote, field berasal dari `AuthUser`
/// backend NestJS; di mode fixture (unit/widget test lama) diisi data lokal.
class AppUser {
  AppUser({
    required this.name,
    required this.email,
    required this.password,
    this.setupDone = false,
    this.id = '',
    this.role = 'kepala',
    this.familyId = '',
    this.familyName = '',
    this.spaceId = '',
    this.spaceOwnerName = '',
    this.ownFamilyId = '',
    this.ownSpaceId = '',
    this.allowance = 0,
    this.isOwner = true,
    this.isInFamily = false,
    Map<String, bool>? permissions,
  }) : permissions = permissions ?? const {};

  final String name;
  final String email;

  /// Hanya dipakai mode fixture; backend tidak pernah mengirim password.
  final String password;

  /// false = akun baru (diarahkan ke Pengaturan Awal), true = akun lama (ke Beranda).
  bool setupDone;

  final String id;
  String role;
  String familyId;
  String familyName;

  /// Email Kepala Keluarga pemilik ruang aktif.
  String spaceId;
  String spaceOwnerName;
  String ownFamilyId;

  /// Email ruang pribadi akun ini (dirinya sendiri).
  String ownSpaceId;
  int allowance;
  bool isOwner;
  bool isInFamily;
  final Map<String, bool> permissions;

  AppUser copyWith({
    String? name,
    String? password,
    bool? setupDone,
    String? role,
    String? familyId,
    String? familyName,
    String? spaceId,
    String? spaceOwnerName,
    String? ownFamilyId,
    String? ownSpaceId,
    int? allowance,
    bool? isOwner,
    bool? isInFamily,
    Map<String, bool>? permissions,
  }) {
    return AppUser(
      id: id,
      name: name ?? this.name,
      email: email,
      password: password ?? this.password,
      setupDone: setupDone ?? this.setupDone,
      role: role ?? this.role,
      familyId: familyId ?? this.familyId,
      familyName: familyName ?? this.familyName,
      spaceId: spaceId ?? this.spaceId,
      spaceOwnerName: spaceOwnerName ?? this.spaceOwnerName,
      ownFamilyId: ownFamilyId ?? this.ownFamilyId,
      ownSpaceId: ownSpaceId ?? this.ownSpaceId,
      allowance: allowance ?? this.allowance,
      isOwner: isOwner ?? this.isOwner,
      isInFamily: isInFamily ?? this.isInFamily,
      permissions: permissions ?? this.permissions,
    );
  }

  factory AppUser.fromJson(Map<String, dynamic> json) {
    final permissions = <String, bool>{};
    final rawPermissions = json['permissions'];
    if (rawPermissions is Map) {
      rawPermissions.forEach((key, value) {
        permissions[key.toString()] = value == true;
      });
    }
    return AppUser(
      id: asString(json['id']),
      name: asString(json['name']),
      email: asString(json['email']),
      password: '',
      setupDone: json['setupDone'] == true,
      role: asString(json['role'], fallback: 'kepala'),
      familyId: asString(json['familyId']),
      familyName: asString(json['familyName']),
      spaceId: asString(json['spaceId']),
      spaceOwnerName: asString(json['spaceOwnerName']),
      ownFamilyId: asString(json['ownFamilyId']),
      ownSpaceId: asString(json['ownSpaceId']),
      allowance: asInt(json['allowance']),
      isOwner: json['isOwner'] == true,
      isInFamily: json['isInFamily'] == true,
      permissions: permissions,
    );
  }
}

/// Menyimpan sesi aktif dan memberi tahu pendengar (mis. Beranda/Pengaturan)
/// saat pengguna masuk, keluar, atau memperbarui profil.
class AuthRepository extends ChangeNotifier {
  AuthRepository._() {
    _seedFixture();
  }

  static final AuthRepository instance = AuthRepository._();

  final List<AppUser> _users = [];
  final Map<String, String> _names = {};
  AppUser? currentUser;

  GoogleAuthService _googleAuthService = GoogleSignInAuthService();

  GoogleAuthService get googleAuthService => _googleAuthService;

  /// Menyuntikkan layanan Google Sign-In (mis. fake pada test).
  void configureGoogleAuth(GoogleAuthService service) {
    _googleAuthService = service;
  }

  static const _fixtureFamilyId = 'fixture-family-ilyas';

  void _seedFixture() {
    _users
      ..clear()
      ..addAll([
        AppUser(
          id: 'fixture-ilyas',
          name: 'Ilyas',
          email: 'ilyas@example.com',
          password: 'Keluarga123',
          setupDone: true,
          role: 'kepala',
          familyId: _fixtureFamilyId,
          familyName: 'Keluarga Ilyas',
          spaceId: 'ilyas@example.com',
          spaceOwnerName: 'Ilyas',
          ownFamilyId: _fixtureFamilyId,
          ownSpaceId: 'ilyas@example.com',
          allowance: 0,
          isOwner: true,
          isInFamily: false,
        ),
        AppUser(
          id: 'fixture-siti',
          name: 'Siti Santoso',
          email: 'siti.santoso@example.com',
          password: 'Keluarga123',
          setupDone: true,
          role: 'pasangan',
          familyId: _fixtureFamilyId,
          familyName: 'Keluarga Ilyas',
          spaceId: 'ilyas@example.com',
          spaceOwnerName: 'Ilyas',
          ownFamilyId: 'fixture-family-siti',
          ownSpaceId: 'siti.santoso@example.com',
          allowance: 0,
          isOwner: false,
          isInFamily: true,
        ),
        AppUser(
          id: 'fixture-andi',
          name: 'Andi Santoso',
          email: 'gusti@gmail.com',
          password: 'Keluarga123',
          setupDone: true,
          role: 'anak',
          familyId: _fixtureFamilyId,
          familyName: 'Keluarga Ilyas',
          spaceId: 'ilyas@example.com',
          spaceOwnerName: 'Ilyas',
          ownFamilyId: 'fixture-family-andi',
          ownSpaceId: 'gusti@gmail.com',
          allowance: 1000000,
          isOwner: false,
          isInFamily: true,
        ),
      ]);
    _names
      ..clear()
      ..['ilyas@example.com'] = 'Ilyas'
      ..['siti.santoso@example.com'] = 'Siti Santoso'
      ..['gusti@gmail.com'] = 'Andi Santoso';
    currentUser = null;
  }

  /// Mengembalikan data awal mode fixture. Dipakai oleh unit/widget test lama.
  void reset() {
    _seedFixture();
    ApiClient.instance.setTokenSync(null);
    ApiClient.instance.fixtureMode = true;
    notifyListeners();
  }

  /// Mengganti objek pengguna di daftar fixture sekaligus sesi aktif.
  void _replaceUser(AppUser old, AppUser updated) {
    final index = _users.indexOf(old);
    if (index >= 0) _users[index] = updated;
    currentUser = updated;
  }

  /// Menyimpan nama tampilan untuk email tertentu (dari keluarga/anggota).
  void rememberName(String email, String name) {
    final key = _normalize(email);
    if (key.isEmpty || name.trim().isEmpty) return;
    _names[key] = name.trim();
  }

  /// Nama tampilan akun (email jika tidak ditemukan).
  String nameOf(String email) {
    final key = _normalize(email);
    if (_names.containsKey(key)) return _names[key]!;
    for (final user in _users) {
      if (user.email == key) return user.name;
    }
    return email;
  }

  String _normalize(String email) => email.trim().toLowerCase();

  /// Pengecekan lokal (mode fixture). Di mode remote, duplikasi dideteksi
  /// dari respons 409 backend saat [register] dipanggil.
  bool emailExists(String email) {
    if (ApiClient.instance.isRemote) return false;
    final key = _normalize(email);
    return _users.any((user) => user.email == key);
  }

  String _familyNameFor(String name) {
    final first = name.trim().split(RegExp(r'\s+')).first;
    return first.isEmpty ? 'Keluarga Saya' : 'Keluarga $first';
  }

  /// Membuat akun baru. Panggil [emailExists] lebih dulu (mode fixture).
  Future<AppUser> register({
    required String name,
    required String email,
    required String password,
  }) {
    if (!ApiClient.instance.isRemote) {
      final key = _normalize(email);
      final cleanName = name.trim();
      final user = AppUser(
        id: 'fixture-user-${DateTime.now().microsecondsSinceEpoch}',
        name: cleanName,
        email: key,
        password: password,
        setupDone: false,
        role: 'kepala',
        familyId: 'fixture-family-$key',
        familyName: _familyNameFor(cleanName),
        spaceId: key,
        spaceOwnerName: cleanName,
        ownFamilyId: 'fixture-family-$key',
        ownSpaceId: key,
        isOwner: true,
        isInFamily: false,
      );
      _users.add(user);
      _names[key] = cleanName;
      return Future.value(user);
    }
    return _registerRemote(name: name, email: email, password: password);
  }

  Future<AppUser> _registerRemote({
    required String name,
    required String email,
    required String password,
  }) async {
    final data = asMap(
      await ApiClient.instance.post(
        '/auth/register',
        body: {
          'name': name.trim(),
          'email': _normalize(email),
          'password': password,
        },
        auth: false,
      ),
    );
    final user = AppUser.fromJson(asMap(data['user']));
    rememberName(user.email, user.name);
    return user;
  }

  /// Mengembalikan akun jika cocok, atau null jika email/password salah.
  Future<AppUser?> login(String email, String password) {
    if (!ApiClient.instance.isRemote) {
      final key = _normalize(email);
      for (final user in _users) {
        if (user.email == key && user.password == password) {
          currentUser = user;
          notifyListeners();
          return Future.value(user);
        }
      }
      return Future.value(null);
    }
    return _loginRemote(email, password);
  }

  Future<AppUser?> _loginRemote(String email, String password) async {
    final data = asMap(
      await ApiClient.instance.post(
        '/auth/login',
        body: {'email': _normalize(email), 'password': password},
        auth: false,
      ),
    );
    return _establishRemoteSession(
      token: asString(data['accessToken']),
      userMap: asMap(data['user']),
    );
  }

  /// Shared oleh login email dan Google: simpan token, isi user, hydrate.
  Future<AppUser?> _establishRemoteSession({
    required String token,
    required Map<String, dynamic> userMap,
  }) async {
    if (token.isEmpty || userMap.isEmpty) {
      throw const ApiException('Respons login dari server tidak valid.');
    }
    await ApiClient.instance.setToken(token);
    final user = AppUser.fromJson(userMap);
    currentUser = user;
    rememberName(user.email, user.name);
    AppSync.clearAll();
    try {
      await AppSync.hydrateFromServer();
    } catch (_) {
      await clearSession();
      rethrow;
    }
    notifyListeners();
    return currentUser;
  }

  /// Login dengan Google. Mengembalikan `null` jika pengguna membatalkan dialog.
  Future<AppUser?> loginWithGoogle() async {
    final idToken = await _googleAuthService.signIn();
    if (idToken == null) return null;
    final data = asMap(
      await ApiClient.instance.post(
        '/auth/google',
        body: {'idToken': idToken},
        auth: false,
      ),
    );
    return _establishRemoteSession(
      token: asString(data['accessToken']),
      userMap: asMap(data['user']),
    );
  }

  /// Memulihkan sesi dari token tersimpan saat aplikasi dibuka.
  Future<AppUser?> restoreSession() async {
    if (ApiClient.instance.fixtureMode) return currentUser;
    if (ApiClient.instance.token == null || ApiClient.instance.token!.isEmpty) {
      return null;
    }
    try {
      final data = await ApiClient.instance.get('/auth/me');
      final user = AppUser.fromJson(asMap(data));
      if (user.email.isEmpty) throw const ApiException('Sesi tidak valid.');
      currentUser = user;
      rememberName(user.email, user.name);
      AppSync.clearAll();
      await AppSync.hydrateFromServer();
      notifyListeners();
      return currentUser;
    } catch (_) {
      await clearSession();
      return null;
    }
  }

  /// Mengambil ulang profil, peran, ruang aktif, dan jatah dari backend.
  Future<AppUser?> refreshMe() async {
    if (!ApiClient.instance.isRemote) return currentUser;
    final data = await ApiClient.instance.get('/auth/me');
    final user = AppUser.fromJson(asMap(data));
    currentUser = user;
    rememberName(user.email, user.name);
    notifyListeners();
    return user;
  }

  /// Memperbarui data pengguna dari respons backend (mis. setelah gabung).
  void adoptUser(Map<String, dynamic> json) {
    final user = AppUser.fromJson(json);
    currentUser = user;
    rememberName(user.email, user.name);
    notifyListeners();
  }

  /// Sinkronisasi data keanggotaan di mode fixture.
  void applyFixtureMembership(
    String email, {
    required String role,
    required String ownerEmail,
    String? familyId,
    String? familyName,
    String? ownerName,
    int? allowance,
    bool? setupDone,
    required bool inFamily,
  }) {
    for (final user in _users) {
      if (user.email != _normalize(email)) continue;
      user.role = role;
      user.spaceId = ownerEmail;
      user.spaceOwnerName = ownerName ?? nameOf(ownerEmail);
      user.isInFamily = inFamily;
      user.isOwner = role == 'kepala' && ownerEmail == user.email;
      if (familyId != null) user.familyId = familyId;
      if (familyName != null) user.familyName = familyName;
      if (allowance != null) user.allowance = allowance;
      if (setupDone != null) user.setupDone = setupDone;
      if (identical(currentUser, user)) {
        // Objek yang sama sudah termutasi.
        break;
      }
    }
    notifyListeners();
  }

  Future<void> updateProfile(String name) async {
    final cleanName = name.trim();
    if (!ApiClient.instance.isRemote) {
      final old = currentUser;
      if (old != null) {
        final updated = old.copyWith(name: cleanName);
        _replaceUser(old, updated);
        rememberName(old.email, cleanName);
        notifyListeners();
      }
      return;
    }
    final data = await ApiClient.instance.patch(
      '/auth/me',
      body: {'name': cleanName},
    );
    adoptUser(asMap(data));
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    if (!ApiClient.instance.isRemote) {
      final user = currentUser;
      if (user == null) {
        throw const ApiException('Sesi tidak valid.', statusCode: 401);
      }
      if (user.password != currentPassword) {
        throw const ApiException('Password saat ini salah', statusCode: 401);
      }
      if (currentPassword == newPassword) {
        throw const ApiException(
          'Password baru tidak boleh sama dengan password saat ini',
          statusCode: 409,
        );
      }
      _replaceUser(user, user.copyWith(password: newPassword));
      notifyListeners();
      return;
    }
    await ApiClient.instance.post(
      '/auth/change-password',
      body: {'currentPassword': currentPassword, 'newPassword': newPassword},
      // 401 di sini berarti password saat ini salah, bukan sesi kedaluwarsa:
      // jangan paksa pengguna keluar.
      sessionGuard: false,
    );
  }

  /// Menghapus sesi lokal tanpa memanggil backend (mis. setelah 401).
  Future<void> clearSession() async {
    currentUser = null;
    await ApiClient.instance.setToken(null);
    AppSync.clearAll();
    notifyListeners();
  }

  /// Logout eksplisit: bersihkan sesi lokal, keluar dari Google, dan beri tahu
  /// backend secara best-effort tanpa menahan navigasi.
  Future<void> logout() async {
    final api = ApiClient.instance;
    if (api.isRemote && (api.token?.isNotEmpty ?? false)) {
      // Backend stateless; jangan blokir logout jika jaringan bermasalah.
      unawaited(api.post('/auth/logout').then<void>((_) {}).catchError((_) {}));
    }
    currentUser = null;
    await api.setToken(null);
    AppSync.clearAll();
    try {
      await _googleAuthService.signOut();
    } catch (_) {
      // Logout lokal tetap berhasil walau SDK Google gagal.
    }
    notifyListeners();
  }
}
