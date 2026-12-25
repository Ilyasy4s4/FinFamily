import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:finfamily/api/api_client.dart';
import 'package:finfamily/data/auth_repository.dart';
import 'package:finfamily/services/google_auth_service.dart';

class FakeGoogleAuthService implements GoogleAuthService {
  FakeGoogleAuthService({this.isConfigured = true});

  @override
  bool isConfigured;

  String? nextToken;
  Object? nextError;
  Completer<String?>? pending;
  Completer<void>? signOutPending;
  int signInCalls = 0;
  int signOutCalls = 0;

  @override
  Future<String?> signIn() {
    signInCalls++;
    if (pending != null) return pending!.future;
    if (nextError != null) return Future.error(nextError!);
    return Future.value(nextToken);
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    if (signOutPending != null) await signOutPending!.future;
    if (nextError != null) throw nextError!;
  }
}

Map<String, dynamic> googleUserJson({
  bool setupDone = true,
  String role = 'kepala',
  String email = 'ayu@gmail.com',
  String name = 'Ayu Lestari',
}) => {
  'id': 'user-google-1',
  'name': name,
  'email': email,
  'setupDone': setupDone,
  'role': role,
  'familyId': 'family-1',
  'familyName': 'Keluarga $name',
  'spaceId': email,
  'spaceOwnerName': name,
  'ownFamilyId': 'family-1',
  'ownSpaceId': email,
  'allowance': 750000,
  'isOwner': true,
  'isInFamily': false,
  'permissions': const {'manageFamily': true},
};

http.Response jsonResponse(
  dynamic data, {
  int status = 200,
  String message = 'OK',
}) {
  final ok = status >= 200 && status < 300;
  return http.Response(
    jsonEncode({
      'success': ok,
      'message': ok ? 'OK' : message,
      'statusCode': status,
      'data': data,
    }),
    status,
    headers: const {'content-type': 'application/json'},
  );
}

MockClient buildGoogleMockClient({
  required List<http.Request> requests,
  Map<String, dynamic>? user,
  String accessToken = 'google-access-token',
  int authStatus = 200,
  String authMessage = 'Token Google tidak valid',
}) {
  return MockClient((request) async {
    requests.add(request);
    switch (request.url.path) {
      case '/api/v1/auth/google':
        if (authStatus != 200) {
          return jsonResponse(null, status: authStatus, message: authMessage);
        }
        return jsonResponse({
          'accessToken': accessToken,
          'tokenType': 'Bearer',
          'expiresIn': 3600,
          'user': user ?? googleUserJson(),
        });
      case '/api/v1/finance/setup':
        return jsonResponse(<String, dynamic>{});
      case '/api/v1/transactions':
        return jsonResponse({'items': <dynamic>[], 'total': 0});
      case '/api/v1/plans':
      case '/api/v1/incomes':
        return jsonResponse({'items': <dynamic>[]});
      case '/api/v1/auth/logout':
        return jsonResponse(null);
      default:
        return jsonResponse(null, status: 404, message: 'Not found');
    }
  });
}

void configureGoogleTest({
  required FakeGoogleAuthService google,
  required http.Client client,
}) {
  AuthRepository.instance.reset();
  AuthRepository.instance.currentUser = null;
  AuthRepository.instance.configureGoogleAuth(google);
  ApiClient.instance.setTokenSync(null);
  ApiClient.instance.configure(
    client: client,
    baseUrlOverride: 'http://test.local/api/v1',
    fixtureModeOverride: false,
  );
}

void resetGoogleTest() {
  AuthRepository.instance.configureGoogleAuth(GoogleSignInAuthService());
  ApiClient.instance.setTokenSync(null);
  ApiClient.instance.configure(fixtureModeOverride: true);
}
