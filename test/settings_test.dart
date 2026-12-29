import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:finfamily/api/api_client.dart';
import 'package:finfamily/data/auth_repository.dart';
import 'package:finfamily/data/family_repository.dart';
import 'package:finfamily/data/feedback_repository.dart';
import 'package:finfamily/data/finance_repository.dart';
import 'package:finfamily/data/income_repository.dart';
import 'package:finfamily/data/notification_repository.dart';
import 'package:finfamily/data/plan_repository.dart';
import 'package:finfamily/data/transaction_repository.dart';
import 'package:finfamily/main.dart';
import 'package:finfamily/screens/login_screen.dart';

const _ilyas = 'ilyas@example.com';
const _siti = 'siti.santoso@example.com';
const _andi = 'gusti@gmail.com';

Future<void> _loginToHome(WidgetTester tester, String email) async {
  tester.view.physicalSize = const Size(1080, 3200);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(const FinFamilyApp());
  await tester.enterText(find.byType(TextFormField).at(0), email);
  await tester.enterText(find.byType(TextFormField).at(1), 'Keluarga123');
  await tester.tap(find.text('Masuk'));
  await tester.pumpAndSettle();
}

Future<void> _openSettings(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Menu'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Pengaturan'));
  await tester.pumpAndSettle();
  expect(find.text('Pengaturan'), findsOneWidget);
  expect(find.text('Kelola akun dan preferensi keuanganmu.'), findsOneWidget);
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AuthRepository.instance.reset();
    FinanceRepository.instance.reset();
    TransactionRepository.instance.reset();
    FamilyRepository.instance.reset();
    IncomeRepository.instance.reset();
    PlanRepository.instance.reset();
    FeedbackRepository.instance.reset();
    NotificationRepository.instance.reset();
  });

  group('Layar Pengaturan', () {
    testWidgets('Kepala Keluarga membuka Pengaturan dari menu avatar',
        (tester) async {
      await _loginToHome(tester, _ilyas);
      await _openSettings(tester);

      expect(find.text('AKUN'), findsOneWidget);
      expect(find.text('KEUANGAN'), findsOneWidget);
      expect(find.text('BANTUAN'), findsOneWidget);

      // Kartu profil: nama, email, peran, keluarga.
      expect(find.text('Ilyas'), findsNWidgets(2)); // profil + subjudul ubah nama
      expect(find.text(_ilyas), findsNWidgets(2)); // profil + baris email
      expect(find.text('Kepala Keluarga'), findsOneWidget);
      expect(find.text('Keluarga Ilyas'), findsOneWidget);

      // Menu keuangan khusus Kepala.
      expect(find.text('Ubah nama'), findsOneWidget);
      expect(find.text('Ubah password'), findsOneWidget);
      expect(find.text('Pengaturan Keuangan'), findsOneWidget);
      expect(find.text('Pemasukan Tambahan'), findsOneWidget);
      expect(find.text('Umpan Balik'), findsOneWidget);
      expect(find.text('Tentang FinFamily'), findsOneWidget);
      expect(find.text('Keluar'), findsOneWidget);
    });

    testWidgets('mengubah nama memperbarui profil, akun, dan sapaan Beranda',
        (tester) async {
      await _loginToHome(tester, _ilyas);
      await _openSettings(tester);

      await _tapVisible(tester, find.text('Ubah nama'));
      expect(find.text('Ubah Nama'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'Budi Santoso');
      await tester.tap(find.text('Simpan Nama'));
      await tester.pumpAndSettle();

      expect(find.text('Nama berhasil diperbarui.'), findsOneWidget);
      expect(AuthRepository.instance.currentUser!.name, 'Budi Santoso');
      expect(AuthRepository.instance.nameOf(_ilyas), 'Budi Santoso');
      expect(find.text('Ubah Nama'), findsNothing);
      expect(find.text('Budi Santoso'), findsNWidgets(2));

      await _tapVisible(tester, find.byTooltip('Kembali'));
      expect(find.text('Halo, Budi!'), findsOneWidget);
    });

    testWidgets('nama kosong ditolak dengan pesan validasi', (tester) async {
      await _loginToHome(tester, _ilyas);
      await _openSettings(tester);

      await _tapVisible(tester, find.text('Ubah nama'));
      await tester.enterText(find.byType(TextFormField), '   ');
      await tester.tap(find.text('Simpan Nama'));
      await tester.pumpAndSettle();

      expect(find.text('Nama wajib diisi'), findsOneWidget);
      expect(find.text('Ubah Nama'), findsOneWidget);
      expect(AuthRepository.instance.currentUser!.name, 'Ilyas');
    });

    testWidgets('password saat ini salah menampilkan pesan tanpa keluar akun',
        (tester) async {
      await _loginToHome(tester, _ilyas);
      await _openSettings(tester);

      await _tapVisible(tester, find.text('Ubah password'));
      expect(find.text('Ubah Password'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).at(0), 'Salah1234');
      await tester.enterText(find.byType(TextFormField).at(1), 'Baru12345');
      await tester.enterText(find.byType(TextFormField).at(2), 'Baru12345');
      final save = find.text('Simpan Password');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(find.text('Password saat ini salah'), findsOneWidget);
      expect(find.text('Ubah Password'), findsOneWidget);
      expect(AuthRepository.instance.currentUser, isNotNull);
      expect(AuthRepository.instance.currentUser!.password, 'Keluarga123');

      // Perbaiki password saat ini lalu simpan ulang.
      await tester.enterText(find.byType(TextFormField).at(0), 'Keluarga123');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(find.text('Password berhasil diperbarui.'), findsOneWidget);
      expect(find.text('Ubah Password'), findsNothing);
      expect(AuthRepository.instance.currentUser!.password, 'Baru12345');
    });

    testWidgets('password baru sama dengan password saat ini ditolak',
        (tester) async {
      await _loginToHome(tester, _ilyas);
      await _openSettings(tester);

      await _tapVisible(tester, find.text('Ubah password'));
      await tester.enterText(find.byType(TextFormField).at(0), 'Keluarga123');
      await tester.enterText(find.byType(TextFormField).at(1), 'Keluarga123');
      await tester.enterText(find.byType(TextFormField).at(2), 'Keluarga123');
      final save = find.text('Simpan Password');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(
        find.text('Password baru tidak boleh sama dengan password saat ini'),
        findsOneWidget,
      );
      expect(AuthRepository.instance.currentUser, isNotNull);
      expect(AuthRepository.instance.currentUser!.password, 'Keluarga123');
    });

    testWidgets('konfirmasi password tidak sama ditolak', (tester) async {
      await _loginToHome(tester, _ilyas);
      await _openSettings(tester);

      await _tapVisible(tester, find.text('Ubah password'));
      await tester.enterText(find.byType(TextFormField).at(0), 'Keluarga123');
      await tester.enterText(find.byType(TextFormField).at(1), 'Baru12345');
      await tester.enterText(find.byType(TextFormField).at(2), 'Beda12345');
      final save = find.text('Simpan Password');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(find.text('Konfirmasi password tidak sama'), findsOneWidget);
      expect(AuthRepository.instance.currentUser!.password, 'Keluarga123');
    });

    testWidgets('Pasangan: Pengaturan Keuangan terkunci, pemasukan tetap bisa',
        (tester) async {
      await _loginToHome(tester, _siti);
      await _openSettings(tester);

      expect(find.text('Pasangan'), findsOneWidget);
      expect(find.text('Pengaturan Keuangan'), findsOneWidget);
      expect(
        find.text('Hanya Kepala Keluarga yang dapat mengubah'),
        findsOneWidget,
      );

      await _tapVisible(tester, find.text('Pengaturan Keuangan'));
      expect(
        find.text('Hanya Kepala Keluarga yang dapat mengubah pengaturan keuangan.'),
        findsOneWidget,
      );
      // Tetap di Pengaturan, tidak membuka layar Pengaturan Keuangan.
      expect(find.text('Pengaturan'), findsOneWidget);
      expect(find.text('Pemasukan Tambahan'), findsOneWidget);

      await _tapVisible(tester, find.text('Pemasukan Tambahan'));
      expect(find.text('Catat Pemasukan'), findsOneWidget);
    });

    testWidgets('Anak: hanya melihat jatah bulanan tanpa menu keuangan',
        (tester) async {
      await _loginToHome(tester, _andi);
      await _openSettings(tester);

      expect(find.text('Anak'), findsOneWidget);
      expect(find.text('Jatah bulanan'), findsOneWidget);
      expect(find.text('Rp 1.000.000'), findsOneWidget);
      expect(find.text('Pengaturan Keuangan'), findsNothing);
      expect(find.text('Pemasukan Tambahan'), findsNothing);
    });

    testWidgets('Tentang FinFamily menampilkan dialog info dan bisa ditutup',
        (tester) async {
      await _loginToHome(tester, _ilyas);
      await _openSettings(tester);

      await _tapVisible(tester, find.text('Tentang FinFamily'));
      expect(find.text('Versi 1.0.0'), findsOneWidget);
      expect(find.textContaining('proyek capstone'), findsOneWidget);
      await tester.tap(find.text('Tutup'));
      await tester.pumpAndSettle();
      expect(find.text('Versi 1.0.0'), findsNothing);
      expect(find.text('Pengaturan'), findsOneWidget);
    });

    testWidgets('Umpan Balik terbuka dari Pengaturan dan bisa kembali',
        (tester) async {
      await _loginToHome(tester, _ilyas);
      await _openSettings(tester);

      await _tapVisible(tester, find.text('Umpan Balik'));
      expect(find.text('Kirim Umpan Balik'), findsOneWidget);
      await tester.tap(find.byTooltip('Kembali').last);
      await tester.pumpAndSettle();
      expect(find.text('Pengaturan'), findsOneWidget);
    });

    testWidgets('Keluar meminta konfirmasi; Batal tetap, Ya keluar ke Login',
        (tester) async {
      await _loginToHome(tester, _ilyas);
      await _openSettings(tester);

      final logout = find.widgetWithText(OutlinedButton, 'Keluar');
      await _tapVisible(tester, logout);
      expect(find.text('Keluar dari akun?'), findsOneWidget);

      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(find.text('Keluar dari akun?'), findsNothing);
      expect(find.text('Pengaturan'), findsOneWidget);
      expect(AuthRepository.instance.currentUser, isNotNull);

      await _tapVisible(tester, logout);
      await tester.tap(find.text('Ya, Keluar'));
      await tester.pumpAndSettle();

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(AuthRepository.instance.currentUser, isNull);
    });
  });

  group('Ganti password mode remote', () {
    tearDown(() {
      ApiClient.instance.onUnauthorized = null;
      ApiClient.instance.configure(fixtureModeOverride: true);
      ApiClient.instance.setTokenSync(null);
    });

    test('401 password saat ini salah tidak memicu logout otomatis', () async {
      var unauthorizedCalls = 0;
      ApiClient.instance.setTokenSync('test-token');
      ApiClient.instance.configure(
        client: MockClient((request) async {
          return http.Response(
            jsonEncode({
              'success': false,
              'message': 'Password saat ini salah',
              'statusCode': 401,
            }),
            401,
            headers: const {'content-type': 'application/json'},
          );
        }),
        baseUrlOverride: 'http://test.local/api/v1',
        fixtureModeOverride: false,
      );
      ApiClient.instance.onUnauthorized = () async {
        unauthorizedCalls++;
      };

      await expectLater(
        AuthRepository.instance.changePassword(
          currentPassword: 'salah',
          newPassword: 'Baru12345',
        ),
        throwsA(
          isA<ApiException>()
              .having((e) => e.message, 'message', 'Password saat ini salah')
              .having((e) => e.statusCode, 'statusCode', 401),
        ),
      );
      expect(unauthorizedCalls, 0);
      expect(ApiClient.instance.token, 'test-token');
    });

    test('request terautentikasi biasa yang 401 tetap memicu logout otomatis',
        () async {
      var unauthorizedCalls = 0;
      ApiClient.instance.setTokenSync('test-token');
      ApiClient.instance.configure(
        client: MockClient((request) async {
          return http.Response(
            jsonEncode({
              'success': false,
              'message': 'Sesi berakhir',
              'statusCode': 401,
            }),
            401,
            headers: const {'content-type': 'application/json'},
          );
        }),
        baseUrlOverride: 'http://test.local/api/v1',
        fixtureModeOverride: false,
      );
      ApiClient.instance.onUnauthorized = () async {
        unauthorizedCalls++;
      };

      await expectLater(
        ApiClient.instance.get('/auth/me'),
        throwsA(isA<ApiException>()),
      );
      expect(unauthorizedCalls, 1);
      expect(ApiClient.instance.token, isNull);
    });
  });
}
