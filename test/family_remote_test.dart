import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:finfamily/api/api_client.dart';
import 'package:finfamily/data/app_sync.dart';
import 'package:finfamily/data/auth_repository.dart';
import 'package:finfamily/data/family_repository.dart';

const _ilyas = 'ilyas@example.com';
const _siti = 'siti.santoso@example.com';
const _andi = 'gusti@gmail.com';

Map<String, dynamic> _envelope(dynamic data, {int statusCode = 200, String? message}) => {
  'success': statusCode >= 200 && statusCode < 300,
  'message': message ?? (statusCode >= 200 && statusCode < 300 ? 'OK' : 'Error'),
  'statusCode': statusCode,
  'data': data,
};

http.Response _json(dynamic body, {int statusCode = 200}) => http.Response(
  jsonEncode(body),
  statusCode,
  headers: const {'content-type': 'application/json'},
);

Map<String, dynamic> _member({
  required String id,
  required String userId,
  required String name,
  required String email,
  required String role,
  int allowance = 0,
  bool isOwner = false,
  bool isMe = false,
}) => {
  'id': id,
  'userId': userId,
  'name': name,
  'email': email,
  'role': role,
  'roleLabel': switch (role) {
    'kepala' => 'Kepala Keluarga',
    'pasangan' => 'Pasangan',
    _ => 'Anak',
  },
  'allowance': role == 'anak' ? allowance : 0,
  'joinedAt': '2026-01-01T00:00:00.000Z',
  'isOwner': isOwner,
  'isMe': isMe,
};

Map<String, dynamic> _detail({
  String name = 'Keluarga Ilyas',
  String andiRole = 'anak',
  int andiAllowance = 1000000,
  bool includeAndi = true,
  bool includeSiti = true,
}) => {
  'id': 'family-1',
  'spaceId': _ilyas,
  'name': name,
  'owner': {'id': 'u-ilyas', 'name': 'Ilyas', 'email': _ilyas},
  'myRole': 'pasangan',
  'myRoleLabel': 'Pasangan',
  'myAllowance': 0,
  'memberCount': 2 + (includeSiti ? 1 : 0) + (includeAndi ? 1 : 0),
  'members': [
    _member(
      id: 'm-ilyas',
      userId: 'u-ilyas',
      name: 'Ilyas',
      email: _ilyas,
      role: 'kepala',
      isOwner: true,
    ),
    if (includeSiti)
      _member(
        id: 'm-siti',
        userId: 'u-siti',
        name: 'Siti Santoso',
        email: _siti,
        role: 'pasangan',
        isMe: true,
      ),
    if (includeAndi)
      _member(
        id: 'm-andi',
        userId: 'u-andi',
        name: 'Andi Santoso',
        email: _andi,
        role: andiRole,
        allowance: andiAllowance,
      ),
  ],
  'createdAt': '2026-01-01T00:00:00.000Z',
};

Map<String, dynamic> _userJson({
  String email = _siti,
  String role = 'pasangan',
  String spaceId = _ilyas,
  bool isInFamily = true,
}) => {
  'id': 'user-1',
  'name': 'Siti Santoso',
  'email': email,
  'setupDone': true,
  'role': role,
  'familyId': 'family-1',
  'familyName': 'Keluarga Ilyas',
  'spaceId': spaceId,
  'spaceOwnerName': 'Ilyas',
  'ownFamilyId': 'family-own',
  'ownSpaceId': email,
  'allowance': 0,
  'isOwner': false,
  'isInFamily': isInFamily,
  'permissions': const <String, bool>{},
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<http.Request> requests;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AuthRepository.instance.reset();
    FamilyRepository.instance.reset();
    requests = <http.Request>[];
  });

  tearDown(() {
    ApiClient.instance.configure(fixtureModeOverride: true);
    ApiClient.instance.setTokenSync(null);
    FamilyRepository.instance.clearCache();
    FamilyRepository.instance.reset();
    AuthRepository.instance.reset();
  });

  void useRemote(MockClient client) {
    ApiClient.instance.setTokenSync('test-token');
    ApiClient.instance.configure(
      client: client,
      baseUrlOverride: 'http://test.local/api/v1',
      fixtureModeOverride: false,
    );
  }

  test('reloadFromServer memuat anggota, peran, jatah, dan nama keluarga', () async {
    useRemote(MockClient((request) async {
      requests.add(request);
      if (request.method == 'GET' && request.url.path == '/api/v1/families/me') {
        return _json(_envelope(_detail()));
      }
      return _json(_envelope(null, statusCode: 404), statusCode: 404);
    }));

    final members = await FamilyRepository.instance.reloadFromServer();

    expect(members, hasLength(3));
    final repo = FamilyRepository.instance;
    expect(repo.membersOf(_ilyas), [_ilyas, _siti, _andi]);
    expect(repo.roleOf(_siti), FamilyRole.pasangan);
    expect(repo.roleOf(_andi), FamilyRole.anak);
    expect(repo.jatahOf(_andi), 1000000);
    expect(repo.jatahOf(_siti), 0);
    expect(repo.spaceOf(_siti), _ilyas);
    expect(repo.isMember(_ilyas), isFalse); // Kepala tidak masuk daftar anggota
    expect(repo.familyNameOf(_ilyas), 'Keluarga Ilyas');
    expect(repo.membersOfSpace(_ilyas).map((m) => m.email), [_ilyas, _siti, _andi]);
  });

  test('renameFamily memanggil PATCH /families/me dan memperbarui cache', () async {
    var name = 'Keluarga Ilyas';
    useRemote(MockClient((request) async {
      requests.add(request);
      if (request.method == 'GET' && request.url.path == '/api/v1/families/me') {
        return _json(_envelope(_detail(name: name)));
      }
      if (request.method == 'PATCH' && request.url.path == '/api/v1/families/me') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        name = body['name'] as String;
        return _json(_envelope(_detail(name: name)));
      }
      return _json(_envelope(null, statusCode: 404), statusCode: 404);
    }));

    await FamilyRepository.instance.reloadFromServer();
    await FamilyRepository.instance.renameFamily('Keluarga Baru');

    final patch = requests.firstWhere((r) => r.method == 'PATCH');
    expect(patch.url.path, '/api/v1/families/me');
    expect(jsonDecode(patch.body), {'name': 'Keluarga Baru'});
    expect(FamilyRepository.instance.familyNameOf(_ilyas), 'Keluarga Baru');
  });

  test('createInviteFor, loadInvitesFor, dan revokeInviteFor memakai endpoint undangan', () async {
    useRemote(MockClient((request) async {
      requests.add(request);
      if (request.method == 'POST' && request.url.path == '/api/v1/families/invites') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        return _json(_envelope({
          'id': 'inv-1',
          'code': 'SMART-7K2P9',
          'role': body['role'],
          'roleLabel': body['role'] == 'anak' ? 'Anak' : 'Pasangan',
          'status': 'active',
          'createdAt': '2026-12-20T00:00:00.000Z',
          'expiresAt': '2026-12-27T00:00:00.000Z',
        }));
      }
      if (request.method == 'GET' && request.url.path == '/api/v1/families/invites') {
        return _json(_envelope([
          {
            'id': 'inv-1',
            'code': 'SMART-7K2P9',
            'role': 'anak',
            'roleLabel': 'Anak',
            'status': 'active',
            'createdAt': '2026-12-20T00:00:00.000Z',
            'expiresAt': '2026-12-27T00:00:00.000Z',
          },
          {
            'id': 'inv-0',
            'code': 'SMART-OLD22',
            'role': 'pasangan',
            'roleLabel': 'Pasangan',
            'status': 'used',
            'createdAt': '2026-12-01T00:00:00.000Z',
            'expiresAt': '2026-12-08T00:00:00.000Z',
          },
        ]));
      }
      if (request.method == 'DELETE' && request.url.path == '/api/v1/families/invites/inv-1') {
        return _json(_envelope(null));
      }
      return _json(_envelope(null, statusCode: 404), statusCode: 404);
    }));

    final repo = FamilyRepository.instance;
    final created = await repo.createInviteFor(_ilyas, FamilyRole.anak);
    expect(created.id, 'inv-1');
    expect(created.code, 'SMART-7K2P9');
    expect(created.role, FamilyRole.anak);
    expect(created.status, 'active');
    expect(created.expiresAt, DateTime.parse('2026-12-27T00:00:00.000Z').toLocal());
    final post = requests.firstWhere((r) => r.method == 'POST');
    expect(jsonDecode(post.body), {'role': 'anak'});

    final loaded = await repo.loadInvitesFor(_ilyas);
    expect(loaded.map((i) => i.code), ['SMART-7K2P9', 'SMART-OLD22']);
    expect(loaded.first.statusLabel, 'Aktif');
    expect(loaded.last.statusLabel, 'Sudah dipakai');

    await repo.revokeInviteFor('inv-1');
    final delete = requests.firstWhere((r) => r.method == 'DELETE');
    expect(delete.url.path, '/api/v1/families/invites/inv-1');
    expect(repo.activeInviteCount(_ilyas), 1);
  });

  test('changeRoleFor, setAllowanceFor, dan removeMemberFrom memakai ID keanggotaan', () async {
    var detail = _detail();
    useRemote(MockClient((request) async {
      requests.add(request);
      if (request.method == 'GET' && request.url.path == '/api/v1/families/me') {
        return _json(_envelope(detail));
      }
      if (request.method == 'PATCH' &&
          request.url.path == '/api/v1/families/me/members/m-andi/role') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        detail = _detail(andiRole: body['role'] as String, andiAllowance: 0);
        return _json(_envelope(_member(
          id: 'm-andi',
          userId: 'u-andi',
          name: 'Andi Santoso',
          email: _andi,
          role: body['role'] as String,
        )));
      }
      if (request.method == 'PATCH' &&
          request.url.path == '/api/v1/families/me/members/m-andi/allowance') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        detail = _detail(andiAllowance: body['allowance'] as int);
        return _json(_envelope(_member(
          id: 'm-andi',
          userId: 'u-andi',
          name: 'Andi Santoso',
          email: _andi,
          role: 'anak',
          allowance: body['allowance'] as int,
        )));
      }
      if (request.method == 'DELETE' &&
          request.url.path == '/api/v1/families/me/members/m-andi') {
        detail = _detail(includeAndi: false);
        return _json(_envelope(null));
      }
      return _json(_envelope(null, statusCode: 404), statusCode: 404);
    }));

    final repo = FamilyRepository.instance;
    await repo.reloadFromServer();

    await repo.setAllowanceFor(_ilyas, _andi, 1500000);
    expect(repo.jatahOf(_andi), 1500000);
    expect(
      repo.membersOfSpace(_ilyas).firstWhere((m) => m.email == _andi).allowance,
      1500000,
    );
    final allowanceCall = requests.firstWhere(
      (r) => r.url.path.endsWith('/allowance'),
    );
    expect(jsonDecode(allowanceCall.body), {'allowance': 1500000});

    await repo.changeRoleFor(_ilyas, _andi, FamilyRole.pasangan);
    expect(repo.roleOf(_andi), FamilyRole.pasangan);
    expect(repo.jatahOf(_andi), 0);
    final roleCall = requests.firstWhere((r) => r.url.path.endsWith('/role'));
    expect(jsonDecode(roleCall.body), {'role': 'pasangan'});

    await repo.removeMemberFrom(_ilyas, _andi);
    expect(repo.isMember(_andi), isFalse);
    expect(repo.membersOf(_ilyas), [_ilyas, _siti]);
  });

  test('previewInviteCode dan joinByCode mem-parse respons backend', () async {
    useRemote(MockClient((request) async {
      requests.add(request);
      if (request.method == 'GET' &&
          request.url.path == '/api/v1/invites/SMART-7K2P9') {
        return _json(_envelope({
          'valid': true,
          'reason': null,
          'message': null,
          'code': 'SMART-7K2P9',
          'role': 'anak',
          'roleLabel': 'Anak',
          'familyId': 'family-1',
          'familyName': 'Keluarga Ilyas',
          'ownerName': 'Ilyas',
          'ownerEmail': _ilyas,
          'expiresAt': '2026-12-27T00:00:00.000Z',
        }));
      }
      if (request.method == 'GET' && request.url.path == '/api/v1/invites/SMART-BAD') {
        return _json(_envelope({
          'valid': false,
          'reason': 'invalid',
          'message': 'Kode undangan tidak valid',
          'code': 'SMART-BAD',
          'role': null,
          'roleLabel': null,
          'familyId': null,
          'familyName': null,
          'ownerName': null,
          'ownerEmail': null,
          'expiresAt': null,
        }));
      }
      if (request.method == 'POST' &&
          request.url.path == '/api/v1/invites/SMART-7K2P9/join') {
        return _json(_envelope({
          'joined': true,
          'role': 'anak',
          'roleLabel': 'Anak',
          'familyId': 'family-1',
          'familyName': 'Keluarga Ilyas',
          'ownerName': 'Ilyas',
          'ownerEmail': _ilyas,
          'user': _userJson(email: 'dewi@example.com', role: 'anak'),
        }));
      }
      return _json(_envelope(null, statusCode: 404), statusCode: 404);
    }));

    final repo = FamilyRepository.instance;
    final preview = await repo.previewInviteCode('SMART-7K2P9');
    expect(preview.valid, isTrue);
    expect(preview.role, FamilyRole.anak);
    expect(preview.familyName, 'Keluarga Ilyas');
    expect(preview.ownerName, 'Ilyas');
    expect(preview.roleLabelText, 'Anak');

    final invalid = await repo.previewInviteCode('SMART-BAD');
    expect(invalid.valid, isFalse);
    expect(invalid.reason, 'invalid');
    expect(invalid.message, 'Kode undangan tidak valid');

    final outcome = await repo.joinByCode('SMART-7K2P9');
    expect(outcome.role, FamilyRole.anak);
    expect(outcome.roleLabel, 'Anak');
    expect(outcome.familyName, 'Keluarga Ilyas');
    expect(outcome.user['email'], 'dewi@example.com');
    expect(outcome.user['role'], 'anak');
  });

  test('leaveCurrentFamily memanggil POST /families/leave', () async {
    useRemote(MockClient((request) async {
      requests.add(request);
      if (request.method == 'POST' && request.url.path == '/api/v1/families/leave') {
        return _json(_envelope(_userJson(
          role: 'kepala',
          spaceId: _siti,
          isInFamily: false,
        )));
      }
      return _json(_envelope(null, statusCode: 404), statusCode: 404);
    }));

    final updated = await FamilyRepository.instance.leaveCurrentFamily();
    expect(updated, isNotNull);
    expect(updated!['role'], 'kepala');
    expect(updated['spaceId'], _siti);
    expect(updated['isInFamily'], isFalse);
    expect(requests.single.url.path, '/api/v1/families/leave');
  });

  test('AppSync.hydrateFromServer memuat /families/me dan nama anggota', () async {
    useRemote(MockClient((request) async {
      requests.add(request);
      switch ('${request.method} ${request.url.path}') {
        case 'GET /api/v1/families/me':
          return _json(_envelope(_detail()));
        case 'GET /api/v1/finance/setup':
          return _json(_envelope(<String, dynamic>{}));
        case 'GET /api/v1/transactions':
          return _json(_envelope({'items': <dynamic>[], 'total': 0}));
        case 'GET /api/v1/plans':
        case 'GET /api/v1/incomes':
          return _json(_envelope({'items': <dynamic>[]}));
      }
      return _json(_envelope(null, statusCode: 404), statusCode: 404);
    }));
    AuthRepository.instance.adoptUser(_userJson());
    FamilyRepository.instance.clearCache();

    await AppSync.hydrateFromServer();

    final repo = FamilyRepository.instance;
    expect(repo.membersOf(_ilyas), [_ilyas, _siti, _andi]);
    expect(repo.roleOf(_andi), FamilyRole.anak);
    expect(AuthRepository.instance.nameOf(_andi), 'Andi Santoso');
    expect(AuthRepository.instance.nameOf(_ilyas), 'Ilyas');
  });

  test('AppSync.hydrateFromServer memakai fallback saat /families/me 404', () async {
    useRemote(MockClient((request) async {
      requests.add(request);
      switch ('${request.method} ${request.url.path}') {
        case 'GET /api/v1/families/me':
          return _json(_envelope(null, statusCode: 404, message: 'Not found'), statusCode: 404);
        case 'GET /api/v1/finance/setup':
          return _json(_envelope(<String, dynamic>{}));
        case 'GET /api/v1/transactions':
          return _json(_envelope({'items': <dynamic>[], 'total': 0}));
        case 'GET /api/v1/plans':
        case 'GET /api/v1/incomes':
          return _json(_envelope({'items': <dynamic>[]}));
      }
      return _json(_envelope(null, statusCode: 404), statusCode: 404);
    }));
    AuthRepository.instance.adoptUser(_userJson());
    FamilyRepository.instance.clearCache();

    await AppSync.hydrateFromServer();

    final repo = FamilyRepository.instance;
    expect(repo.spaceOf(_siti), _ilyas);
    expect(repo.roleOf(_siti), FamilyRole.pasangan);
    expect(repo.membersOf(_ilyas), [_ilyas, _siti]);
  });

  test('family_test google mock tanpa endpoint keluarga tetap jalan (fallback)', () async {
    // Mock hanya menyediakan endpoint auth/finance/transactions/plans/incomes.
    useRemote(MockClient((request) async {
      requests.add(request);
      switch (request.url.path) {
        case '/api/v1/finance/setup':
          return _json(_envelope(<String, dynamic>{}));
        case '/api/v1/transactions':
          return _json(_envelope({'items': <dynamic>[], 'total': 0}));
        case '/api/v1/plans':
        case '/api/v1/incomes':
          return _json(_envelope({'items': <dynamic>[]}));
      }
      return _json(_envelope(null, statusCode: 404, message: 'Not found'), statusCode: 404);
    }));
    AuthRepository.instance.adoptUser({
      ..._userJson(),
      'name': 'Ayu Lestari',
      'email': 'ayu@gmail.com',
      'role': 'kepala',
      'spaceId': 'ayu@gmail.com',
      'spaceOwnerName': 'Ayu Lestari',
      'familyName': 'Keluarga Ayu',
      'isOwner': true,
      'isInFamily': false,
    });
    FamilyRepository.instance.clearCache();

    await AppSync.hydrateFromServer();

    final repo = FamilyRepository.instance;
    expect(repo.roleOf('ayu@gmail.com'), FamilyRole.kepala);
    expect(repo.spaceOf('ayu@gmail.com'), 'ayu@gmail.com');
    expect(repo.familyNameOf('ayu@gmail.com'), 'Keluarga Ayu');
  });
}
