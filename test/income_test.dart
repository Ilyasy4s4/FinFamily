import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:finfamily/data/auth_repository.dart';
import 'package:finfamily/data/family_repository.dart';
import 'package:finfamily/data/finance_repository.dart';
import 'package:finfamily/data/income_repository.dart';
import 'package:finfamily/data/plan_repository.dart';
import 'package:finfamily/data/transaction_repository.dart';
import 'package:finfamily/main.dart';
import 'package:finfamily/services/budget_service.dart';

const _space = 'ilyas@example.com';

Future<void> _loginAsIlyas(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 3000);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(const FinFamilyApp());
  await tester.enterText(find.byType(TextFormField).at(0), _space);
  await tester.enterText(find.byType(TextFormField).at(1), 'Keluarga123');
  await tester.tap(find.text('Masuk'));
  await tester.pumpAndSettle();
}

Future<void> _openIncome(WidgetTester tester) async {
  final button = find.text('Ada Pemasukan Tambahan?');
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pumpAndSettle();
  expect(find.text('Catat Pemasukan'), findsOneWidget);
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
  });

  testWidgets('pemasukan baru tanpa menggeser slider langsung menambah saldo',
      (tester) async {
    await _loginAsIlyas(tester);
    final before = BudgetService.of(_space);
    expect(before.extra, 0);
    expect(before.limit, 1500000);

    await _openIncome(tester);

    // Bawaan 100%: seluruh nominal menambah batas belanja.
    final slider = tester.widget<Slider>(find.byType(Slider));
    expect(slider.value, 100);

    await tester.enterText(find.byType(TextFormField).at(0), '500000');
    await tester.pump();
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('Seluruh pemasukan menambah batas belanja.'), findsOneWidget);

    final save = find.text('Simpan Pemasukan');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    // Kembali ke Beranda dengan notifikasi tersimpan.
    expect(find.text('Sisa Uang Bebas Belanja'), findsOneWidget);
    expect(
      find.text('Pemasukan tersimpan. Batas belanja diperbarui.'),
      findsOneWidget,
    );

    final entries = IncomeRepository.instance.all(_space);
    expect(entries, hasLength(1));
    expect(entries.single.amount, 500000);
    expect(entries.single.spendingAllocation, 500000);

    final after = BudgetService.of(_space);
    expect(after.extra, 500000);
    expect(after.limit, before.limit + 500000);
  });

  testWidgets('slider bisa menyisihkan sebagian pemasukan ke tabungan',
      (tester) async {
    await _loginAsIlyas(tester);
    final before = BudgetService.of(_space);

    await _openIncome(tester);
    await tester.enterText(find.byType(TextFormField).at(0), '400000');
    await tester.pump();

    final sliderFinder = find.byType(Slider);
    await tester.ensureVisible(sliderFinder);
    tester.widget<Slider>(sliderFinder).onChanged!(50);
    await tester.pump();

    expect(find.text('50%'), findsWidgets);
    expect(
      find.textContaining('Rp 200.000 disisihkan ke tabungan'),
      findsOneWidget,
    );

    final save = find.text('Simpan Pemasukan');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    final entries = IncomeRepository.instance.all(_space);
    expect(entries.single.spendingAllocation, 200000);

    final after = BudgetService.of(_space);
    expect(after.extra, 200000);
    expect(after.limit, before.limit + 200000);
  });
}
