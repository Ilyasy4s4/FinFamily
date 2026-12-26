import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:finfamily/data/auth_repository.dart';
import 'package:finfamily/data/finance_repository.dart';
import 'package:finfamily/data/transaction_repository.dart';
import 'package:finfamily/main.dart';
import 'package:finfamily/screens/main_shell.dart';
import 'package:finfamily/screens/register_screen.dart';
import 'package:finfamily/screens/setup_screen.dart';
import 'package:finfamily/services/google_auth_service.dart';

import 'support/google_test_utils.dart';

const _googleButtonKey = Key('google_sign_in_button');

Future<void> _openRegister(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(const FinFamilyApp());
  await tester.pumpAndSettle();
  final daftar = find.text('Daftar');
  await tester.ensureVisible(daftar);
  await tester.pumpAndSettle();
  await tester.tap(daftar);
  await tester.pumpAndSettle();
  expect(find.byType(RegisterScreen), findsOneWidget);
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

  testWidgets('tombol Lanjutkan dengan Google tampil', (tester) async {
    configureGoogleTest(
      google: google,
      client: buildGoogleMockClient(requests: []),
    );

    await _openRegister(tester);

    expect(find.text('Lanjutkan dengan Google'), findsOneWidget);
  });

  testWidgets('tombol tidak validasi Form saat form masih kosong', (
    tester,
  ) async {
    google.pending = Completer<String?>();
    configureGoogleTest(
      google: google,
      client: buildGoogleMockClient(requests: []),
    );

    await _openRegister(tester);
    await _tapGoogle(tester);

    expect(google.signInCalls, 1);
    expect(find.text('Nama wajib diisi'), findsNothing);
    expect(find.text('Email wajib diisi'), findsNothing);
    expect(find.text('Password wajib diisi'), findsNothing);

    google.pending!.complete(null);
    await tester.pumpAndSettle();
    expect(find.byType(RegisterScreen), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets(
    'sukses akun baru: ke SetupScreen dan stack login/daftar bersih',
    (tester) async {
      google.nextToken = 'google-id-token';
      configureGoogleTest(
        google: google,
        client: buildGoogleMockClient(
          requests: [],
          user: googleUserJson(setupDone: false),
        ),
      );

      await _openRegister(tester);
      await _tapGoogle(tester);
      await tester.pumpAndSettle();

      expect(find.byType(SetupScreen), findsOneWidget);
      expect(find.byType(RegisterScreen), findsNothing);
      expect(find.text('Selamat datang kembali'), findsNothing);
    },
  );

  testWidgets('sukses akun lama: ke MainShell', (tester) async {
    google.nextToken = 'google-id-token';
    configureGoogleTest(
      google: google,
      client: buildGoogleMockClient(
        requests: [],
        user: googleUserJson(setupDone: true),
      ),
    );

    await _openRegister(tester);
    await _tapGoogle(tester);
    await tester.pumpAndSettle();

    expect(find.byType(MainShell), findsOneWidget);
    expect(find.byType(RegisterScreen), findsNothing);
  });

  testWidgets('409 menampilkan snackbar pesan email sudah terdaftar password', (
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

    await _openRegister(tester);
    await _tapGoogle(tester);
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Email ini sudah terdaftar dengan password. Silakan masuk dengan email dan password.',
      ),
      findsOneWidget,
    );
    expect(find.byType(RegisterScreen), findsOneWidget);
  });

  testWidgets('error GoogleAuthException tampil lewat snackbar', (
    tester,
  ) async {
    google.nextError = const GoogleAuthException(
      'Login Google belum dikonfigurasi di perangkat ini.',
    );
    configureGoogleTest(
      google: google,
      client: buildGoogleMockClient(requests: []),
    );

    await _openRegister(tester);
    await _tapGoogle(tester);
    await tester.pumpAndSettle();

    expect(
      find.text('Login Google belum dikonfigurasi di perangkat ini.'),
      findsOneWidget,
    );
    expect(AuthRepository.instance.currentUser, isNull);
  });
}
