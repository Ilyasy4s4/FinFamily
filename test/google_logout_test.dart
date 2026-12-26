import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:finfamily/api/api_client.dart';
import 'package:finfamily/data/auth_repository.dart';
import 'package:finfamily/data/finance_repository.dart';
import 'package:finfamily/data/transaction_repository.dart';
import 'package:finfamily/main.dart';
import 'package:finfamily/screens/login_screen.dart';
import 'package:finfamily/screens/main_shell.dart';

import 'support/google_test_utils.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeGoogleAuthService google;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    google = FakeGoogleAuthService();
    AuthRepository.instance.reset();
    FinanceRepository.instance.reset();
    TransactionRepository.instance.reset();
    AuthRepository.instance.configureGoogleAuth(google);
    await AuthRepository.instance.login('ilyas@example.com', 'Keluarga123');
  });

  tearDown(resetGoogleTest);

  testWidgets('logout menunggu Google signOut selesai sebelum ke Login', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 3000);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final signOutPending = Completer<void>();
    google.signOutPending = signOutPending;

    await tester.pumpWidget(const FinFamilyApp(home: MainShell()));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keluar'));
    await tester.pump();

    // Navigasi belum terjadi selama signOut Google masih berjalan.
    expect(google.signOutCalls, 1);
    expect(find.byType(MainShell), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);

    signOutPending.complete();
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Selamat datang kembali'), findsOneWidget);
    expect(AuthRepository.instance.currentUser, isNull);
    expect(ApiClient.instance.token, isNull);
  });
}
