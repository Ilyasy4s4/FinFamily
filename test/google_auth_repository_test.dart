import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:finfamily/api/api_client.dart';
import 'package:finfamily/data/auth_repository.dart';
import 'package:finfamily/services/google_auth_service.dart';

class FakeGoogleAuthService implements GoogleAuthService {
  @override
  bool isConfigured = true;

  String? nextToken;
  Object? nextError;
  int signInCalls = 0;
  int signOutCalls = 0;

  @override
  Future<String?> signIn() async {
    signInCalls++;
    if (nextError != null) throw nextError!;
    return nextToken;
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    if (nextError != null) throw nextError!;
  }
}

Map<String, dynamic> _envelope(dynamic data, {int statusCode = 200}) => {
  'success': statusCode >= 200 && statusCode < 300,
  'message': statusCode >= 200 && statusCode < 300 ? 'OK' : 'Error',
  'statusCode': statusCode,
  'data': data,
};

http.Response _json(dynamic body, {int statusCode = 200}) => http.Response(
  jsonEncode(body),
  statusCode,
  headers: const {'content-type': 'application/json'},
);

Map<String, dynamic> _userJson({
  bool setupDone = true,
  String role = 'kepala',
}) => {
  'id': 'user-google-1',
  'name': 'Ayu Lestari',
  'email': 'ayu@gmail.com',
  'setupDone': setupDone,
  'role': role,
  'familyId': 'family-1',
  'familyName': 'Keluarga Ayu',
  'spaceId': 'ayu@gmail.com',
  'spaceOwnerName': 'Ayu Lestari',
  'ownFamilyId': 'family-1',
  'ownSpaceId': 'ayu@gmail.com',
  'allowance': 750000,
  'isOwner': true,
  'isInFamily': false,
  'permissions': const {'manageFamily': true},
};

MockClient _successClient({
  required List<http.Request> requests,
  Map<String, dynamic>? user,
  String accessToken = 'google-access-token',
  bool failHydrate = false,
}) {
  return MockClient((request) async {
    requests.add(request);
    switch (request.url.path) {
      case '/api/v1/auth/google':
        return _json(
          _envelope({
            'accessToken': accessToken,
            'tokenType': 'Bearer',
            'expiresIn': 3600,
            'user': user ?? _userJson(),
          }),
        );
      case '/api/v1/finance/setup':
        if (failHydrate) {
          return _json(
            _envelope(null, statusCode: 500)..['message'] = 'Gagal memuat',
            statusCode: 500,
          );
        }
        return _json(_envelope(<String, dynamic>{}));
      case '/api/v1/transactions':
        return _json(_envelope({'items': <dynamic>[], 'total': 0}));
      case '/api/v1/plans':
      case '/api/v1/incomes':
        return _json(_envelope({'items': <dynamic>[]}));
      default:
        return _json(
          _envelope(null, statusCode: 404)..['message'] = 'Not found',
          statusCode: 404,
        );
    }
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeGoogleAuthService google;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    google = FakeGoogleAuthService();
    AuthRepository.instance.configureGoogleAuth(google);
    AuthRepository.instance.currentUser = null;
    ApiClient.instance.setTokenSync(null);
  });

  tearDown(() {
    AuthRepository.instance.configureGoogleAuth(GoogleSignInAuthService());
    ApiClient.instance.configure(fixtureModeOverride: true);
  });

  group('AuthRepository.loginWithGoogle', () {
    test('mengirim idToken ke POST /auth/google lalu menyimpan sesi', () async {
      final requests = <http.Request>[];
      ApiClient.instance.configure(
        client: _successClient(requests: requests),
        baseUrlOverride: 'http://test.local/api/v1',
        fixtureModeOverride: false,
      );
      google.nextToken = 'google-id-token';

      final user = await AuthRepository.instance.loginWithGoogle();

      expect(user, isNotNull);
      expect(user!.email, 'ayu@gmail.com');
      expect(user.name, 'Ayu Lestari');
      expect(user.role, 'kepala');
      expect(user.setupDone, isTrue);
      expect(user.familyId, 'family-1');
      expect(user.allowance, 750000);
      expect(AuthRepository.instance.currentUser, same(user));
      expect(ApiClient.instance.token, 'google-access-token');

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('finfamily_access_token'), 'google-access-token');

      final authRequest = requests.singleWhere(
        (r) => r.url.path == '/api/v1/auth/google',
      );
      expect(authRequest.method, 'POST');
      expect(authRequest.headers.containsKey('Authorization'), isFalse);
      expect(jsonDecode(authRequest.body), {'idToken': 'google-id-token'});
    });

    test('akun Google baru mengembalikan setupDone false', () async {
      ApiClient.instance.configure(
        client: _successClient(
          requests: <http.Request>[],
          user: _userJson(setupDone: false),
        ),
        baseUrlOverride: 'http://test.local/api/v1',
        fixtureModeOverride: false,
      );
      google.nextToken = 'google-id-token';

      final user = await AuthRepository.instance.loginWithGoogle();

      expect(user, isNotNull);
      expect(user!.setupDone, isFalse);
    });

    test(
      'dibatalkan pengguna: tidak ada request HTTP dan sesi tidak berubah',
      () async {
        final requests = <http.Request>[];
        ApiClient.instance.configure(
          client: _successClient(requests: requests),
          baseUrlOverride: 'http://test.local/api/v1',
          fixtureModeOverride: false,
        );
        google.nextToken = null;

        final user = await AuthRepository.instance.loginWithGoogle();

        expect(user, isNull);
        expect(google.signInCalls, 1);
        expect(requests, isEmpty);
        expect(AuthRepository.instance.currentUser, isNull);
        expect(ApiClient.instance.token, isNull);
      },
    );

    test(
      '401 dari backend diteruskan sebagai ApiException tanpa menghapus sesi',
      () async {
        ApiClient.instance.configure(
          client: MockClient((request) async {
            return _json({
              'success': false,
              'message': 'Token Google tidak valid',
              'statusCode': 401,
              'data': null,
            }, statusCode: 401);
          }),
          baseUrlOverride: 'http://test.local/api/v1',
          fixtureModeOverride: false,
        );
        google.nextToken = 'token-palsu';

        await expectLater(
          AuthRepository.instance.loginWithGoogle(),
          throwsA(
            isA<ApiException>()
                .having((e) => e.statusCode, 'statusCode', 401)
                .having(
                  (e) => e.message,
                  'message',
                  'Token Google tidak valid',
                ),
          ),
        );
        expect(AuthRepository.instance.currentUser, isNull);
        expect(ApiClient.instance.token, isNull);
      },
    );

    test('gagal hydrate setelah auth sukses: sesi di-rollback', () async {
      ApiClient.instance.configure(
        client: _successClient(requests: <http.Request>[], failHydrate: true),
        baseUrlOverride: 'http://test.local/api/v1',
        fixtureModeOverride: false,
      );
      google.nextToken = 'google-id-token';

      await expectLater(
        AuthRepository.instance.loginWithGoogle(),
        throwsA(isA<ApiException>()),
      );

      expect(AuthRepository.instance.currentUser, isNull);
      expect(ApiClient.instance.token, isNull);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('finfamily_access_token'), isNull);
    });
  });

  group('AuthRepository.logout', () {
    test('memanggil Google signOut dan membersihkan sesi lokal', () async {
      ApiClient.instance.configure(
        client: MockClient((request) async {
          if (request.url.path == '/api/v1/auth/logout') {
            return _json(_envelope(null, statusCode: 500), statusCode: 500);
          }
          return _json(_envelope(<String, dynamic>{}));
        }),
        baseUrlOverride: 'http://test.local/api/v1',
        fixtureModeOverride: false,
      );
      AuthRepository.instance.currentUser = AppUser(
        name: 'Ayu',
        email: 'ayu@gmail.com',
        password: '',
        setupDone: true,
      );
      await ApiClient.instance.setToken('jwt-lama');

      await AuthRepository.instance.logout();

      expect(google.signOutCalls, 1);
      expect(AuthRepository.instance.currentUser, isNull);
      expect(ApiClient.instance.token, isNull);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('finfamily_access_token'), isNull);
    });

    test('mode fixture tetap memanggil Google signOut', () async {
      ApiClient.instance.configure(fixtureModeOverride: true);
      AuthRepository.instance.currentUser = AppUser(
        name: 'Ayu',
        email: 'ayu@example.com',
        password: '',
      );

      await AuthRepository.instance.logout();

      expect(google.signOutCalls, 1);
      expect(AuthRepository.instance.currentUser, isNull);
    });
  });
}
