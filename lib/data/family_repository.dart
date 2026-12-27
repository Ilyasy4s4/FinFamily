import 'dart:math';

import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import '../api/json_utils.dart';

enum FamilyRole { kepala, pasangan, anak }

extension FamilyRoleX on FamilyRole {
  String get label => switch (this) {
    FamilyRole.kepala => 'Kepala Keluarga',
    FamilyRole.pasangan => 'Pasangan',
    FamilyRole.anak => 'Anak',
  };
}

enum JoinResult { ok, invalid, expired, alreadyMember }

class Membership {
  Membership({required this.ownerEmail, required this.role});

  /// Pemilik ruang keluarga (Kepala Keluarga).
  final String ownerEmail;
  FamilyRole role;
}

/// Anggota keluarga dari backend (`/families/me/members`).
class FamilyMember {
  const FamilyMember({
    required this.id,
    required this.userId,
    required this.name,
    required this.email,
    required this.role,
    required this.allowance,
    required this.isOwner,
    required this.isMe,
    required this.joinedAt,
  });

  factory FamilyMember.fromJson(Map<String, dynamic> json) => FamilyMember(
    id: asString(json['id']),
    userId: asString(json['userId']),
    name: asString(json['name']),
    email: asString(json['email']).trim().toLowerCase(),
    role: enumByName(FamilyRole.values, json['role'], FamilyRole.anak),
    allowance: asInt(json['allowance']),
    isOwner: json['isOwner'] == true,
    isMe: json['isMe'] == true,
    joinedAt: parseDateTime(json['joinedAt']),
  );

  /// ID keanggotaan (dipakai untuk ubah peran, atur jatah, dan keluarkan).
  final String id;
  final String userId;
  final String name;
  final String email;
  final FamilyRole role;
  final int allowance;
  final bool isOwner;
  final bool isMe;
  final DateTime joinedAt;
}

class Invite {
  Invite({
    this.id = '',
    required this.code,
    required this.ownerEmail,
    required this.role,
    required this.createdAt,
    DateTime? expiresAt,
    this.status = 'active',
  }) : expiresAt = expiresAt ?? createdAt.add(const Duration(days: 7));

  factory Invite.fromJson(Map<String, dynamic> json, {String ownerEmail = ''}) {
    final createdAt = parseDateTime(json['createdAt']);
    final expiresAt = DateTime.tryParse(asString(json['expiresAt']));
    return Invite(
      id: asString(json['id']),
      code: asString(json['code']),
      ownerEmail: ownerEmail,
      role: enumByName(FamilyRole.values, json['role'], FamilyRole.pasangan),
      createdAt: createdAt,
      expiresAt: expiresAt?.toLocal(),
      status: asString(json['status'], fallback: 'active'),
    );
  }

  final String id;
  final String code;
  final String ownerEmail;
  final FamilyRole role;
  final DateTime createdAt;
  final DateTime expiresAt;

  /// `active` | `used` | `expired` (dari backend; lokal selalu `active`).
  final String status;

  String get statusLabel => switch (status) {
    'used' => 'Sudah dipakai',
    'expired' => 'Kedaluwarsa',
    _ => 'Aktif',
  };
}

/// Hasil pratinjau kode undangan dari `GET /invites/:code`.
class InvitePreview {
  const InvitePreview({
    required this.valid,
    this.reason,
    this.message,
    required this.code,
    this.role,
    this.roleLabel,
    this.familyId,
    this.familyName,
    this.ownerName,
    this.ownerEmail,
    this.expiresAt,
  });

  factory InvitePreview.fromJson(Map<String, dynamic> json) {
    final roleName = json['role'];
    return InvitePreview(
      valid: json['valid'] == true,
      reason: json['reason'] is String ? json['reason'] as String : null,
      message: json['message'] is String ? json['message'] as String : null,
      code: asString(json['code']),
      role: roleName is String
          ? enumByName(FamilyRole.values, roleName, FamilyRole.pasangan)
          : null,
      roleLabel: json['roleLabel'] is String ? json['roleLabel'] as String : null,
      familyId: json['familyId'] is String ? json['familyId'] as String : null,
      familyName: json['familyName'] is String ? json['familyName'] as String : null,
      ownerName: json['ownerName'] is String ? json['ownerName'] as String : null,
      ownerEmail: json['ownerEmail'] is String ? json['ownerEmail'] as String : null,
      expiresAt: DateTime.tryParse(asString(json['expiresAt']))?.toLocal(),
    );
  }

  final bool valid;
  final String? reason;
  final String? message;
  final String code;
  final FamilyRole? role;
  final String? roleLabel;
  final String? familyId;
  final String? familyName;
  final String? ownerName;
  final String? ownerEmail;
  final DateTime? expiresAt;

  /// Label peran siap tampil.
  String get roleLabelText => roleLabel ?? role?.label ?? 'Anggota';
}

/// Hasil bergabung ke keluarga lewat `POST /invites/:code/join`.
class JoinOutcome {
  const JoinOutcome({
    required this.user,
    required this.role,
    required this.roleLabel,
    required this.familyName,
  });

  final Map<String, dynamic> user;
  final FamilyRole role;
  final String roleLabel;
  final String familyName;
}

String _randomCode() {
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final random = Random();
  return 'SMART-${List.generate(5, (_) => chars[random.nextInt(chars.length)]).join()}';
}

/// Keluarga: anggota, peran, jatah Anak, dan kode undangan.
///
/// Mode remote (backend NestJS) memuat data dari `/families/me` dan memanggil
/// endpoint `/families/*` serta `/invites/*`. Mode fixture (unit/widget test)
/// memakai data di memori.
class FamilyRepository extends ChangeNotifier {
  FamilyRepository._() {
    reset();
  }

  static final FamilyRepository instance = FamilyRepository._();

  static const ilyas = 'ilyas@example.com';
  static const siti = 'siti.santoso@example.com';
  static const andi = 'gusti@gmail.com';

  /// Pembuat kode; bisa diganti di test supaya kode bisa ditebak.
  String Function() codeGenerator = _randomCode;

  final Map<String, Membership> _memberships = {};
  final Map<String, int> _jatah = {};
  final List<Invite> _invites = [];
  final Map<String, List<FamilyMember>> _membersBySpace = {};
  final Map<String, String> _familyNames = {};

  /// Email anggota -> ID keanggotaan (untuk endpoint kelola anggota).
  final Map<String, String> _memberIds = {};

  bool get _remote => ApiClient.instance.isRemote;

  /// Data awal: keluarga Ilyas dengan Siti (Pasangan) dan Andi (Anak, jatah Rp1.000.000).
  void reset() {
    _memberships
      ..clear()
      ..[siti] = Membership(ownerEmail: ilyas, role: FamilyRole.pasangan)
      ..[andi] = Membership(ownerEmail: ilyas, role: FamilyRole.anak);
    _jatah
      ..clear()
      ..[andi] = 1000000;
    _invites.clear();
    _membersBySpace.clear();
    _familyNames.clear();
    _memberIds.clear();
    codeGenerator = _randomCode;
    notifyListeners();
  }

  /// Kosongkan cache keluarga (dipakai saat logout / ganti ruang di mode remote).
  void clearCache() {
    _memberships.clear();
    _jatah.clear();
    _invites.clear();
    _membersBySpace.clear();
    _familyNames.clear();
    _memberIds.clear();
    notifyListeners();
  }

  FamilyRole roleOf(String email) =>
      _memberships[email]?.role ?? FamilyRole.kepala;

  /// Pemilik ruang tempat akun ini bekerja (dirinya sendiri jika belum bergabung).
  String spaceOf(String email) => _memberships[email]?.ownerEmail ?? email;

  bool isMember(String email) => _memberships.containsKey(email);

  bool _hasMembers(String owner) =>
      _memberships.values.any((m) => m.ownerEmail == owner);

  /// Kepala Keluarga lebih dulu, lalu anggota sesuai urutan bergabung.
  List<String> membersOf(String owner) => [
    owner,
    for (final entry in _memberships.entries)
      if (entry.value.ownerEmail == owner) entry.key,
  ];

  /// Daftar anggota lengkap (dengan nama & ID) untuk ruang [owner].
  List<FamilyMember> membersOfSpace(String owner) =>
      List.unmodifiable(_membersBySpace[owner] ?? const <FamilyMember>[]);

  /// Nama keluarga aktif untuk ruang [owner] (jika pernah dimuat).
  String? familyNameOf(String owner) => _familyNames[owner];

  int activeInviteCount(String owner) =>
      _invites.where((invite) => invite.ownerEmail == owner).length;

  Invite createInvite(String owner, FamilyRole role, {DateTime? now}) {
    final invite = Invite(
      code: codeGenerator(),
      ownerEmail: owner,
      role: role,
      createdAt: now ?? DateTime.now(),
    );
    _invites.add(invite);
    notifyListeners();
    return invite;
  }

  /// Mencari undangan tanpa memakainya, untuk menampilkan preview
  /// sebelum pengguna menekan tombol gabung.
  Invite? findInvite(String code) {
    final normalized = code.trim().toUpperCase();
    for (final invite in _invites) {
      if (invite.code.toUpperCase() == normalized) return invite;
    }
    return null;
  }

  /// Memakai kode undangan (INV_004, INV_014, GAB_021). Kode hanya berlaku sekali.
  JoinResult join(String email, String code, {DateTime? now}) {
    final normalized = code.trim().toUpperCase();
    final index = _invites.indexWhere(
      (invite) => invite.code.toUpperCase() == normalized,
    );
    if (index == -1) return JoinResult.invalid;

    final invite = _invites[index];
    if (invite.ownerEmail == email) return JoinResult.invalid;
    if (isMember(email) || _hasMembers(email)) return JoinResult.alreadyMember;
    if ((now ?? DateTime.now()).isAfter(invite.expiresAt)) {
      _invites.removeAt(index);
      notifyListeners();
      return JoinResult.expired;
    }

    _memberships[email] = Membership(
      ownerEmail: invite.ownerEmail,
      role: invite.role,
    );
    _invites.removeAt(index);
    notifyListeners();
    return JoinResult.ok;
  }

  void removeMember(String owner, String email) {
    if (_memberships[email]?.ownerEmail != owner) return;
    _memberships.remove(email);
    _jatah.remove(email);
    notifyListeners();
  }

  void changeRole(String owner, String email, FamilyRole role) {
    final membership = _memberships[email];
    if (membership == null || membership.ownerEmail != owner) return;
    membership.role = role;
    if (role != FamilyRole.anak) _jatah.remove(email);
    notifyListeners();
  }

  int jatahOf(String email) => _jatah[email] ?? 0;

  void setJatah(String email, int amount) {
    _jatah[email] = amount;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Integrasi backend (mode remote)
  // ---------------------------------------------------------------------------

  /// Terapkan respons `GET /families/me` (atau `PATCH /families/me`) ke cache.
  List<FamilyMember> applyFamilyDetail(Map<String, dynamic> json) {
    final ownerMap = asMap(json['owner']);
    final spaceIdRaw = asString(json['spaceId']).trim().isNotEmpty
        ? asString(json['spaceId'])
        : asString(ownerMap['email']);
    final spaceId = spaceIdRaw.trim().toLowerCase();
    final familyName = asString(json['name']);

    final members = <FamilyMember>[
      for (final raw in asList(json['members']))
        FamilyMember.fromJson(asMap(raw)),
    ];

    if (spaceId.isNotEmpty && familyName.isNotEmpty) {
      _familyNames[spaceId] = familyName;
    }

    // Mode remote hanya punya satu ruang aktif: ganti cache keanggotaan.
    _memberships.clear();
    _jatah.clear();
    _memberIds.clear();
    final key = spaceId.isNotEmpty ? spaceId : (members.isEmpty ? '' : members.first.email);
    if (key.isNotEmpty) _membersBySpace[key] = List.unmodifiable(members);

    for (final member in members) {
      if (member.email.isEmpty) continue;
      final owner = spaceId.isNotEmpty ? spaceId : member.email;
      if (member.isOwner) continue; // Kepala Keluarga selalu tampil pertama
      _memberships[member.email] = Membership(ownerEmail: owner, role: member.role);
      _jatah[member.email] = member.role == FamilyRole.anak ? member.allowance : 0;
      if (member.id.isNotEmpty) _memberIds[member.email] = member.id;
    }
    notifyListeners();
    return members;
  }

  /// Cadangan bila `/families/me` tidak tersedia (mis. mock test lama):
  /// bentuk daftar anggota dari data pengguna yang sedang login.
  void applyFallback({
    required String email,
    required String spaceId,
    required String role,
    required int allowance,
    required String familyName,
  }) {
    final me = email.trim().toLowerCase();
    final owner = spaceId.trim().isEmpty ? me : spaceId.trim().toLowerCase();
    _memberships.clear();
    _jatah.clear();
    _memberIds.clear();
    _membersBySpace.clear();
    if (familyName.isNotEmpty) _familyNames[owner] = familyName;
    if (owner != me) {
      final myRole = enumByName(FamilyRole.values, role, FamilyRole.pasangan);
      _memberships[me] = Membership(ownerEmail: owner, role: myRole);
      _jatah[me] = myRole == FamilyRole.anak ? allowance : 0;
    }
    notifyListeners();
  }

  /// Muat ulang keluarga aktif dari backend.
  Future<List<FamilyMember>> reloadFromServer() async {
    final data = asMap(await ApiClient.instance.get('/families/me'));
    return applyFamilyDetail(data);
  }

  Future<String?> _memberIdFor(String email) async {
    final key = email.trim().toLowerCase();
    var id = _memberIds[key];
    if (id != null && id.isNotEmpty) return id;
    await reloadFromServer();
    id = _memberIds[key];
    return (id != null && id.isNotEmpty) ? id : null;
  }

  /// Buat undangan: remote `POST /families/invites`, fixture lokal.
  Future<Invite> createInviteFor(String owner, FamilyRole role) async {
    if (!_remote) return createInvite(owner, role);
    final data = asMap(
      await ApiClient.instance.post(
        '/families/invites',
        body: {'role': role.name},
      ),
    );
    final invite = Invite.fromJson(data, ownerEmail: owner);
    _invites.add(invite);
    notifyListeners();
    return invite;
  }

  /// Daftar undangan keluarga aktif (terbaru dulu).
  Future<List<Invite>> loadInvitesFor(String owner) async {
    if (!_remote) {
      return _invites
          .where((invite) => invite.ownerEmail == owner)
          .toList()
          .reversed
          .toList();
    }
    final raw = await ApiClient.instance.get('/families/invites');
    final list = [
      for (final item in asList(raw))
        Invite.fromJson(asMap(item), ownerEmail: owner),
    ];
    _invites
      ..removeWhere((invite) => invite.ownerEmail == owner)
      ..addAll(list);
    notifyListeners();
    return list;
  }

  /// Cabut undangan yang belum dipakai.
  Future<void> revokeInviteFor(String inviteId) async {
    if (!_remote) {
      _invites.removeWhere(
        (invite) => invite.id == inviteId || invite.code == inviteId,
      );
      notifyListeners();
      return;
    }
    await ApiClient.instance.delete('/families/invites/$inviteId');
    _invites.removeWhere((invite) => invite.id == inviteId);
    notifyListeners();
  }

  /// Ubah peran anggota (remote: `PATCH /families/me/members/:id/role`).
  Future<void> changeRoleFor(String owner, String email, FamilyRole role) async {
    if (!_remote) {
      changeRole(owner, email, role);
      return;
    }
    final id = await _memberIdFor(email);
    if (id == null) {
      throw const ApiException('Anggota keluarga tidak ditemukan', statusCode: 404);
    }
    await ApiClient.instance.patch(
      '/families/me/members/$id/role',
      body: {'role': role.name},
    );
    await reloadFromServer();
  }

  /// Atur jatah bulanan Anak (remote: `PATCH /families/me/members/:id/allowance`).
  Future<void> setAllowanceFor(String owner, String email, int amount) async {
    if (!_remote) {
      setJatah(email, amount);
      return;
    }
    final key = email.trim().toLowerCase();
    final id = await _memberIdFor(key);
    if (id == null) {
      throw const ApiException('Anggota keluarga tidak ditemukan', statusCode: 404);
    }
    final data = asMap(
      await ApiClient.instance.patch(
        '/families/me/members/$id/allowance',
        body: {'allowance': amount},
      ),
    );
    _jatah[key] = asInt(data['allowance'], fallback: amount);
    final cached = _membersBySpace[owner];
    if (cached != null) {
      _membersBySpace[owner] = [
        for (final member in cached)
          if (member.email == key)
            FamilyMember(
              id: member.id,
              userId: member.userId,
              name: member.name,
              email: member.email,
              role: member.role,
              allowance: asInt(data['allowance'], fallback: amount),
              isOwner: member.isOwner,
              isMe: member.isMe,
              joinedAt: member.joinedAt,
            )
          else
            member,
      ];
    }
    notifyListeners();
  }

  /// Keluarkan anggota dari keluarga (remote: `DELETE /families/me/members/:id`).
  Future<void> removeMemberFrom(String owner, String email) async {
    if (!_remote) {
      removeMember(owner, email);
      return;
    }
    final id = await _memberIdFor(email);
    if (id == null) {
      throw const ApiException('Anggota keluarga tidak ditemukan', statusCode: 404);
    }
    await ApiClient.instance.delete('/families/me/members/$id');
    await reloadFromServer();
  }

  /// Pratinjau kode undangan (remote: `GET /invites/:code`).
  Future<InvitePreview> previewInviteCode(String code) async {
    final data = asMap(
      await ApiClient.instance.get('/invites/${Uri.encodeComponent(code.trim())}'),
    );
    return InvitePreview.fromJson(data);
  }

  /// Gabung keluarga lewat kode (remote: `POST /invites/:code/join`).
  Future<JoinOutcome> joinByCode(String code) async {
    final data = asMap(
      await ApiClient.instance.post(
        '/invites/${Uri.encodeComponent(code.trim())}/join',
      ),
    );
    return JoinOutcome(
      user: asMap(data['user']),
      role: enumByName(FamilyRole.values, data['role'], FamilyRole.pasangan),
      roleLabel: asString(data['roleLabel']),
      familyName: asString(data['familyName']),
    );
  }

  /// Keluar dari keluarga orang lain (remote: `POST /families/leave`).
  /// Mengembalikan data AuthUser terbaru, atau `null` di mode fixture.
  Future<Map<String, dynamic>?> leaveCurrentFamily() async {
    if (!_remote) {
      return null;
    }
    return asMap(await ApiClient.instance.post('/families/leave'));
  }

  /// Ganti nama keluarga aktif (remote: `PATCH /families/me`).
  Future<void> renameFamily(String name) async {
    if (!_remote) return;
    final data = asMap(
      await ApiClient.instance.patch(
        '/families/me',
        body: {'name': name.trim()},
      ),
    );
    applyFamilyDetail(data);
  }
}
