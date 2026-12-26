import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:finfamily/data/auth_repository.dart';
import 'package:finfamily/data/finance_repository.dart';
import 'package:finfamily/data/transaction_repository.dart';
import 'package:finfamily/main.dart';
import 'package:finfamily/screens/login_screen.dart';
import 'package:finfamily/screens/main_shell.dart';
import 'package:finfamily/screens/setup_screen.dart';
import 'package:finfamily/services/google_auth_service.dart';
import 'package:finfamily/widgets/error_banner.dart';

import 'support/google_test_utils.dart';

const _googleButtonKey = Key('google_sign_in_button');

void _phoneScreen(WidgetTester tester, {double height = 2400}) {
  tester.view.physicalSize = Size(1080, height);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
}

Future<void> _pumpLogin(WidgetTester tester, {double height = 2400}) async {
  _phoneScreen(tester, height: height);
  await tester.pumpWidget(const FinFamilyApp());
  await tester.pumpAndSettle();
}

Future<void> _tapGoogle(WidgetTester tester) async {
  final button = find.byKey(_googleButtonKey);
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeGoogleAuthService google;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    google = FakeGoogleAuthService();
    FinanceRepository.instance.reset();
    TransactionRepository.instance.reset();
  });

  tearDown(resetGoogleTest);

  testWidgets('tombol Google tersembunyi jika belum dikonfigurasi', (
    tester,
  ) async {
    google.isConfigured = false;
    configureGoogleTest(
      google: google,
      client: buildGoogleMockClient(requests: []),
    );

    await _pumpLogin(tester);

    expect(find.text('Masuk dengan Google'), findsNothing);
    expect(find.byKey(_googleButtonKey), findsNothing);
  });

  testWidgets('tombol Google tampil di lebar 360px tanpa overflow', (
    tester,
  ) async {
    configureGoogleTest(
      google: google,
      client: buildGoogleMockClient(requests: []),
    );

    await _pumpLogin(tester);

    expect(find.text('Masuk dengan Google'), findsOneWidget);
    expect(find.byKey(_googleButtonKey), findsOneWidget);
  });

  testWidgets('membatalkan dialog Google tidak menampilkan error', (
    tester,
  ) async {
    final pending = Completer<String?>();
    google.pending = pending;
    configureGoogleTest(
      google: google,
      client: buildGoogleMockClient(requests: []),
    );

    await _pumpLogin(tester);
    await _tapGoogle(tester);

    // Loading state dan tap kedua diabaikan.
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Masuk dengan Google'), findsNothing);
    await tester.tap(find.byKey(_googleButtonKey), warnIfMissed: false);
    await tester.pump();
    expect(google.signInCalls, 1);

    pending.complete(null);
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Masuk dengan Google'), findsOneWidget);
    expect(find.byType(ErrorBanner), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('akun Google lama langsung masuk ke MainShell', (tester) async {
    google.nextToken = 'google-id-token';
    configureGoogleTest(
      google: google,
      client: buildGoogleMockClient(
        requests: [],
        user: googleUserJson(setupDone: true),
      ),
    );

    await _pumpLogin(tester, height: 3000);
    await _tapGoogle(tester);
    await tester.pumpAndSettle();

    expect(find.byType(MainShell), findsOneWidget);
    expect(find.text('Halo, Ayu!'), findsOneWidget);
    expect(AuthRepository.instance.currentUser?.email, 'ayu@gmail.com');
  });

  testWidgets('akun Google baru diarahkan ke SetupScreen', (tester) async {
    google.nextToken = 'google-id-token';
    configureGoogleTest(
      google: google,
      client: buildGoogleMockClient(
        requests: [],
        user: googleUserJson(setupDone: false),
      ),
    );

    await _pumpLogin(tester);
    await _tapGoogle(tester);
    await tester.pumpAndSettle();

    expect(find.byType(SetupScreen), findsOneWidget);
    expect(find.text('Pengaturan Awal'), findsOneWidget);
  });

  testWidgets('401 dari backend tampil di ErrorBanner', (tester) async {
    google.nextToken = 'token-palsu';
    configureGoogleTest(
      google: google,
      client: buildGoogleMockClient(
        requests: [],
        authStatus: 401,
        authMessage: 'Token Google tidak valid',
      ),
    );

    await _pumpLogin(tester);
    await _tapGoogle(tester);
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(ErrorBanner), findsOneWidget);
    expect(find.text('Token Google tidak valid'), findsOneWidget);
    expect(AuthRepository.instance.currentUser, isNull);
  });

  testWidgets('409 Conflict menampilkan pesan email sudah terdaftar password', (
    tester,
  ) async {
    google.nextToken = 'google-id-token';
    configureGoogleTest(
      google: google,
      client: buildGoogleMockClient(
        requests: [],
        authStatus: 409,
        authMessage: 'Email sudah terdaftar',
      ),
    );

    await _pumpLogin(tester);
    await _tapGoogle(tester);
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Email ini sudah terdaftar dengan password. Silakan masuk dengan email dan password.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('gangguan jaringan menampilkan pesan koneksi', (tester) async {
    google.nextToken = 'google-id-token';
    configureGoogleTest(
      google: google,
      client: MockClient((request) async {
        throw Exception('offline');
      }),
    );

    await _pumpLogin(tester);
    await _tapGoogle(tester);
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Tidak dapat terhubung ke server. Periksa koneksi internet lalu coba lagi.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('GoogleAuthException ditampilkan jelas', (tester) async {
    google.nextError = const GoogleAuthException(
      'Login Google belum dikonfigurasi dengan benar di perangkat ini.',
    );
    configureGoogleTest(
      google: google,
      client: buildGoogleMockClient(requests: []),
    );

    await _pumpLogin(tester);
    await _tapGoogle(tester);
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Login Google belum dikonfigurasi dengan benar di perangkat ini.',
      ),
      findsOneWidget,
    );
  });
}
