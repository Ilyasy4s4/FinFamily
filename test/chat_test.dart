import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:finfamily/data/auth_repository.dart';
import 'package:finfamily/data/family_repository.dart';
import 'package:finfamily/data/feedback_repository.dart';
import 'package:finfamily/data/finance_repository.dart';
import 'package:finfamily/data/income_repository.dart';
import 'package:finfamily/data/notification_repository.dart';
import 'package:finfamily/data/plan_repository.dart';
import 'package:finfamily/data/transaction_repository.dart';
import 'package:finfamily/main.dart';
import 'package:finfamily/models/transaction.dart';
import 'package:finfamily/screens/chat_screen.dart';
import 'package:finfamily/services/chat_assistant.dart';

const _ilyas = 'ilyas@example.com';
const _andi = 'gusti@gmail.com';

Future<void> _loginAs(WidgetTester tester, String email) async {
  tester.view.physicalSize = const Size(1080, 3200);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(const FinFamilyApp());
  await tester.enterText(find.byType(TextFormField).at(0), email);
  await tester.enterText(find.byType(TextFormField).at(1), 'Keluarga123');
  await tester.tap(find.text('Masuk'));
  await tester.pumpAndSettle();
}

Future<void> _openChat(WidgetTester tester) async {
  final entry = find.text('Tanya Asisten FinFamily');
  await tester.ensureVisible(entry);
  await tester.pumpAndSettle();
  await tester.tap(entry);
  await tester.pumpAndSettle();
  expect(find.text('Asisten FinFamily'), findsOneWidget);
}

Future<void> _send(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField).last, text);
  await tester.pump();
  await tester.tap(find.byTooltip('Kirim'));
  await tester.pump();
  await tester.pump(
    ChatAssistant.thinkingDelay + const Duration(milliseconds: 50),
  );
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

  group('ChatAssistant', () {
    test('parseAmount mengenali berbagai format nominal', () {
      expect(ChatAssistant.parseAmount('beli kopi 28 ribu')?.amount, 28000);
      expect(ChatAssistant.parseAmount('kopi 28rb')?.amount, 28000);
      expect(ChatAssistant.parseAmount('kopi 28k')?.amount, 28000);
      expect(ChatAssistant.parseAmount('kopi Rp 28.000')?.amount, 28000);
      expect(ChatAssistant.parseAmount('beli 1,2 juta')?.amount, 1200000);
      expect(ChatAssistant.parseAmount('gaji 5 juta')?.amount, 5000000);
      expect(ChatAssistant.parseAmount('bayar 75.000')?.amount, 75000);
      expect(ChatAssistant.parseAmount('halo'), isNull);
      expect(ChatAssistant.parseAmount('beli 3 telur'), isNull);
    });

    test('kata konfirmasi dan pembatalan', () {
      expect(ChatAssistant.isConfirmation('ya, simpan'), isTrue);
      expect(ChatAssistant.isConfirmation('jangan simpan'), isFalse);
      expect(ChatAssistant.isCancellation('tidak jadi'), isTrue);
      expect(ChatAssistant.isCancellation('lanjut'), isFalse);
    });
  });

  group('Layar Asisten FinFamily', () {
    testWidgets('sapaan, kuota, dan saran pertanyaan menampilkan sisa uang',
        (tester) async {
      await _loginAs(tester, _ilyas);
      await _openChat(tester);

      expect(find.text('Halo, Ilyas! 👋'), findsOneWidget);
      expect(find.text('COBA TANYAKAN'), findsOneWidget);
      expect(find.text('Online · sisa 20 pertanyaan'), findsOneWidget);
      expect(find.text('Sisa uang belanja?'), findsOneWidget);
      expect(find.text('Catat beli kopi 28 ribu'), findsOneWidget);

      await tester.tap(find.text('Sisa uang belanja?'));
      await tester.pump();
      await tester.pump(
        ChatAssistant.thinkingDelay + const Duration(milliseconds: 50),
      );
      await tester.pumpAndSettle();

      expect(find.text('Online · sisa 19 pertanyaan'), findsOneWidget);
      expect(find.text('Sisa Uang Bebas Belanja'), findsOneWidget);
      expect(find.text('Rp 450.000'), findsOneWidget);
      expect(find.text('Batas belanja'), findsOneWidget);
      expect(find.text('Rp 1.500.000'), findsOneWidget);
    });

    testWidgets('catat pengeluaran lewat chat menunggu konfirmasi lalu menyimpan',
        (tester) async {
      await _loginAs(tester, _ilyas);
      await _openChat(tester);

      await _send(tester, 'catat beli kopi 28 ribu');
      expect(find.text('Konfirmasi pencatatan'), findsOneWidget);
      expect(find.text('Pengeluaran'), findsOneWidget);
      expect(find.text('Beli kopi'), findsOneWidget);
      expect(find.text('Sekunder'), findsOneWidget);
      expect(find.text('Rp 28.000'), findsOneWidget);
      expect(find.text('Simpan'), findsOneWidget);
      expect(find.text('Batal'), findsOneWidget);

      // Sebelum disimpan, transaksi belum masuk ke pembukuan.
      expect(
        TransactionRepository.instance
            .all(_ilyas)
            .where((t) => t.name == 'Beli kopi'),
        isEmpty,
      );

      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();

      expect(find.text('Tersimpan'), findsOneWidget);
      expect(
        find.text('Transaksi tersimpan dan saldo sudah diperbarui.'),
        findsOneWidget,
      );
      expect(find.text('Simpan'), findsNothing);
      expect(find.textContaining('sudah kucatat'), findsOneWidget);
      expect(find.text('Rp 422.000'), findsOneWidget);

      final saved = TransactionRepository.instance
          .all(_ilyas)
          .where((t) => t.name == 'Beli kopi')
          .toList();
      expect(saved, hasLength(1));
      expect(saved.single.amount, 28000);
      expect(saved.single.kategori, Kategori.sekunder);
      expect(saved.single.note, 'Dicatat lewat Asisten FinFamily');
      expect(saved.single.isPersonal, isFalse);
    });

    testWidgets('tombol Batal membatalkan draf tanpa mengubah data',
        (tester) async {
      await _loginAs(tester, _ilyas);
      await _openChat(tester);
      final before = TransactionRepository.instance.all(_ilyas).length;

      await _send(tester, 'catat beli boba 15 ribu');
      expect(find.text('Konfirmasi pencatatan'), findsOneWidget);
      expect(find.text('Beli boba'), findsOneWidget);

      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();

      expect(find.text('Dibatalkan'), findsOneWidget);
      expect(find.text('Tidak ada data yang diubah.'), findsOneWidget);
      expect(find.text('Simpan'), findsNothing);
      expect(TransactionRepository.instance.all(_ilyas).length, before);
    });

    testWidgets('mengetik simpan atau batal mengonfirmasi draf',
        (tester) async {
      await _loginAs(tester, _ilyas);
      await _openChat(tester);

      await _send(tester, 'catat beli kopi 28 ribu');
      await _send(tester, 'simpan');
      expect(find.text('Tersimpan'), findsOneWidget);
      expect(find.textContaining('sudah kucatat'), findsOneWidget);

      await _send(tester, 'catat beli boba 15 ribu');
      final before = TransactionRepository.instance.all(_ilyas).length;
      await _send(tester, 'batal');
      expect(find.text('Dibatalkan'), findsOneWidget);
      expect(
        find.text('Baik, pencatatan dibatalkan. Tidak ada data yang diubah.'),
        findsOneWidget,
      );
      expect(TransactionRepository.instance.all(_ilyas).length, before);
    });

    testWidgets('pemasukan lewat chat menambah batas belanja setelah disimpan',
        (tester) async {
      await _loginAs(tester, _ilyas);
      await _openChat(tester);

      await _send(tester, 'catat pemasukan bonus 100 ribu');
      expect(find.text('Konfirmasi pencatatan'), findsOneWidget);
      expect(find.text('Pemasukan'), findsOneWidget);
      expect(find.text('Bonus'), findsOneWidget);
      expect(find.text('Kategori'), findsNothing);
      expect(find.text('Rp 100.000'), findsOneWidget);

      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();

      expect(find.text('Tersimpan'), findsOneWidget);
      expect(
        find.text(
          'Siap, pemasukan "Bonus" sudah dicatat dan langsung menambah saldo.',
        ),
        findsOneWidget,
      );
      final entries = IncomeRepository.instance.all(_ilyas);
      expect(entries, hasLength(1));
      expect(entries.single.amount, 100000);
      expect(entries.single.spendingAllocation, 100000);
      expect(find.text('Rp 550.000'), findsOneWidget);
    });

    testWidgets('anak hanya melihat jatah dan mencatat transaksi pribadi',
        (tester) async {
      await _loginAs(tester, _andi);
      await _openChat(tester);

      expect(find.text('Halo, Andi! 👋'), findsOneWidget);
      expect(find.text('Sisa jatahku berapa?'), findsOneWidget);
      expect(find.text('Catat beli boba 15 ribu'), findsOneWidget);

      await tester.tap(find.text('Sisa jatahku berapa?'));
      await tester.pump();
      await tester.pump(
        ChatAssistant.thinkingDelay + const Duration(milliseconds: 50),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sisa Jatah Bulan Ini'), findsOneWidget);
      expect(find.text('Rp 550.000'), findsOneWidget);
      expect(find.text('Rp 1.000.000'), findsOneWidget);
      expect(find.text('Rp 450.000'), findsOneWidget);

      await _send(tester, 'catat beli boba 15 ribu');
      expect(find.text('Beli boba'), findsOneWidget);
      expect(find.text('Rp 15.000'), findsOneWidget);

      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();

      expect(find.text('Tersimpan'), findsOneWidget);
      expect(find.text('Rp 535.000'), findsOneWidget);
      final personal = TransactionRepository.instance
          .all(_ilyas, memberEmail: _andi)
          .where((t) => t.name == 'Beli boba' && t.amount == 15000)
          .toList();
      expect(personal, hasLength(1));
      expect(personal.single.isPersonal, isTrue);
      expect(personal.single.authorEmail, _andi);
    });

    testWidgets('kuota habis menampilkan banner dan menutup kolom ketik',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 3200);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        const MaterialApp(home: ChatScreen(questionLimit: 1)),
      );
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('Online · sisa 1 pertanyaan'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'halo');
      await tester.pump();
      await tester.tap(find.byTooltip('Kirim'));
      await tester.pump();
      await tester.pump(
        ChatAssistant.thinkingDelay + const Duration(milliseconds: 50),
      );
      await tester.pumpAndSettle();

      expect(find.text('Batas pertanyaan hari ini habis'), findsWidgets);
      expect(
        find.text('Kamu sudah bertanya 1 kali. Kembali lagi besok ya.'),
        findsOneWidget,
      );
      expect(find.byType(TextField), findsNothing);
      expect(find.byTooltip('Kirim'), findsNothing);
    });

    testWidgets('percakapan baru menghapus pesan tanpa mengembalikan kuota',
        (tester) async {
      await _loginAs(tester, _ilyas);
      await _openChat(tester);

      await _send(tester, 'halo');
      expect(find.text('Online · sisa 19 pertanyaan'), findsOneWidget);

      await tester.tap(find.byTooltip('Percakapan baru'));
      await tester.pumpAndSettle();
      expect(find.text('Mulai percakapan baru?'), findsOneWidget);

      await tester.tap(find.text('Mulai baru'));
      await tester.pumpAndSettle();

      expect(find.text('Halo, Ilyas! 👋'), findsOneWidget);
      expect(find.text('COBA TANYAKAN'), findsOneWidget);
      expect(find.text('Online · sisa 19 pertanyaan'), findsOneWidget);
    });
  });
}
