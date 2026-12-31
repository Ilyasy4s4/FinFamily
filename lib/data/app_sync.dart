import '../api/api_client.dart';
import '../api/json_utils.dart';
import '../models/finance_setup.dart';
import '../models/income_entry.dart';
import '../models/plan.dart';
import '../models/receipt_item.dart';
import '../models/transaction.dart';
import 'auth_repository.dart';
import 'family_repository.dart';
import 'feedback_repository.dart';
import 'finance_repository.dart';
import 'income_repository.dart';
import 'notification_repository.dart';
import 'plan_repository.dart';
import 'receipt_repository.dart';
import 'session.dart';
import 'transaction_repository.dart';

/// Jembatan antara backend dan cache repository di memori.
/// Di mode fixture (test) perubahan hanya ditulis ke cache.
abstract final class AppSync {
  static final _api = ApiClient.instance;

  static void clearAll() {
    if (!_api.isRemote) return;
    FinanceRepository.instance.clear();
    FamilyRepository.instance.clearCache();
    TransactionRepository.instance.clear();
    PlanRepository.instance.clear();
    IncomeRepository.instance.reset();
    FeedbackRepository.instance.reset();
    NotificationRepository.instance.reset();
  }

  static Future<void> hydrateFromServer() async {
    if (!_api.isRemote) return;
    final user = AuthRepository.instance.currentUser;
    if (user == null) return;
    await _loadFamily(user);
    FamilyRepository.instance.setJatah(user.email, user.allowance);
    await _loadFinance();
    await _loadTransactions();
    // Plan dan pemasukan hanya boleh diakses Kepala/Pasangan.
    if (user.role != 'anak') {
      await _loadPlans();
      await _loadIncomes();
      await _loadNotifications();
    }
  }

  /// Muat pusat notifikasi (khusus Kepala/Pasangan). Mock test lama yang belum
  /// punya endpoint ini diabaikan agar hydrate tetap berhasil.
  static Future<void> _loadNotifications() async {
    try {
      await NotificationRepository.instance.loadFromServer(Session.spaceId);
    } on ApiException catch (e) {
      if (e.statusCode != 403 && e.statusCode != 404 && e.statusCode != 405) {
        rethrow;
      }
    }
  }

  /// Muat anggota keluarga aktif + simpan nama tampilan untuk label pencatat.
  static Future<void> _loadFamily(AppUser user) async {
    try {
      final data = asMap(await _api.get('/families/me'));
      final members = FamilyRepository.instance.applyFamilyDetail(data);
      for (final member in members) {
        AuthRepository.instance.rememberName(member.email, member.name);
      }
      final ownerEmail = asString(data['spaceId']).trim().toLowerCase();
      final ownerName = asString(asMap(data['owner'])['name']);
      if (ownerEmail.isNotEmpty && ownerName.isNotEmpty) {
        AuthRepository.instance.rememberName(ownerEmail, ownerName);
      }
    } on ApiException catch (e) {
      // Endpoint keluarga belum tersedia (mis. mock lama): pakai data pengguna.
      if (e.statusCode != 404 && e.statusCode != 405) rethrow;
      FamilyRepository.instance.applyFallback(
        email: user.email,
        spaceId: user.spaceId,
        role: user.role,
        allowance: user.allowance,
        familyName: user.familyName,
      );
      AuthRepository.instance.rememberName(user.spaceId, user.spaceOwnerName);
      AuthRepository.instance.rememberName(user.email, user.name);
    }
  }

  static Future<void> _loadFinance() async {
    final Map<String, dynamic> data;
    try {
      data = asMap(await _api.get('/finance/setup'));
    } on ApiException catch (e) {
      if (e.statusCode == 403) return; // peran Anak boleh tidak diberi akses
      rethrow;
    }
    if (data.isEmpty) return;
    FinanceRepository.instance.save(
      email: Session.spaceId,
      setup: FinanceSetup.fromJson(data),
      sekunderPercent: asInt(data['sekunderPercent']),
    );
  }

  static Future<void> _loadTransactions() async {
    final items = <Transaction>[];
    var offset = 0;
    while (true) {
      final data = asMap(await _api.get('/transactions', query: {'limit': 200, 'offset': offset}));
      final page = asList(data['items']);
      for (final raw in page) {
        final json = asMap(raw);
        AuthRepository.instance.rememberName(asString(json['authorEmail']), asString(json['authorName']));
        items.add(Transaction.fromJson(json));
      }
      offset += page.length;
      if (page.isEmpty || offset >= asInt(data['total'])) break;
    }
    // Server mengirim yang terbaru dulu; cache menyimpan yang terlama dulu.
    TransactionRepository.instance.replace(Session.spaceId, items.reversed.toList());
  }

  static Future<void> _loadPlans() async {
    final data = asMap(await _api.get('/plans'));
    PlanRepository.instance.replace(Session.spaceId, [
      for (final raw in asList(data['items'])) Plan.fromJson(asMap(raw)),
    ]);
  }

  static Future<void> _loadIncomes() async {
    final data = asMap(await _api.get('/incomes'));
    IncomeRepository.instance.reset();
    // Server mengirim yang terbaru dulu; cache menyimpan yang terlama dulu.
    for (final raw in asList(data['items']).reversed) {
      IncomeRepository.instance.add(Session.spaceId, IncomeEntry.fromJson(asMap(raw)));
    }
  }

  static Future<void> addIncome(IncomeEntry e) async {
    if (!_api.isRemote) {
      IncomeRepository.instance.add(Session.spaceId, e);
      return;
    }
    final data = await _api.post('/incomes', body: {
      'amount': e.amount,
      'source': e.source.name,
      'date': formatDateOnly(e.date),
      'note': e.note,
      'spendingAllocation': e.spendingAllocation,
    });
    IncomeRepository.instance.add(Session.spaceId, IncomeEntry.fromJson(asMap(data)));
  }

  static Future<void> addPlan(Plan p) async {
    if (!_api.isRemote) {
      PlanRepository.instance.add(Session.spaceId, p);
      return;
    }
    final data = await _api.post('/plans', body: {
      'goal': p.goal.name,
      'name': p.name,
      'targetAmount': p.targetAmount,
      'years': p.years,
      'startDate': formatDateOnly(p.startDate),
    });
    PlanRepository.instance.add(Session.spaceId, Plan.fromJson(asMap(data)));
  }

  static Future<void> addDeposit(String planId, PlanDeposit d) async {
    if (!_api.isRemote) {
      PlanRepository.instance.addDeposit(Session.spaceId, planId, d);
      return;
    }
    await _api.post('/plans/$planId/deposits', body: {
      'amount': d.amount,
      'date': formatDateOnly(d.date),
      'note': d.note,
    });
    // Sudah tersimpan: gagal memuat ulang tidak boleh memicu kirim ulang.
    try {
      await _loadPlans();
    } on ApiException {
      PlanRepository.instance.addDeposit(Session.spaceId, planId, d);
    }
  }

  static Future<void> removeDeposit(String planId, String depositId) async {
    if (_api.isRemote) await _api.delete('/plans/$planId/deposits/$depositId');
    PlanRepository.instance.removeDeposit(Session.spaceId, planId, depositId);
  }

  static Future<void> saveFinance(FinanceSetup setup, int sekunderPercent) async {
    if (_api.isRemote) {
      await _api.put('/finance/setup', body: {...setup.toJson(), 'sekunderPercent': sekunderPercent});
    }
    FinanceRepository.instance.save(email: Session.spaceId, setup: setup, sekunderPercent: sekunderPercent);
  }

  static Future<void> addTransaction(Transaction t) async {
    if (!_api.isRemote) {
      TransactionRepository.instance.add(Session.spaceId, t);
      return;
    }
    final data = await _api.post('/transactions', body: {
      'name': t.name,
      'amount': t.amount,
      'kategori': t.kategori.name,
      'pos': t.pos.name,
      'date': formatDateOnly(t.date),
      'note': t.note,
    });
    TransactionRepository.instance.add(Session.spaceId, Transaction.fromJson(asMap(data)));
  }

  /// Simpan barang hasil scan struk.
  /// Remote: `POST /receipts/save` (idempoten lewat [idempotencyKey]) lalu
  /// tambahkan transaksi dari server ke cache. Fixture: satu transaksi per
  /// barang lewat [addTransaction].
  static Future<ReceiptSaveResult> saveScannedReceipt({
    required String idempotencyKey,
    required List<ReceiptItem> items,
  }) async {
    if (!_api.isRemote) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final saved = <Transaction>[];
      var index = 0;
      for (final item in items) {
        final transaction = Transaction(
          id: '${now.microsecondsSinceEpoch}-${index++}',
          name: item.name,
          amount: item.price,
          kategori: item.kategori,
          pos: suggestPos(item.name, item.kategori),
          date: today,
          note: 'Dari scan struk',
          authorEmail: Session.email,
          isPersonal: Session.role == FamilyRole.anak,
        );
        await addTransaction(transaction);
        saved.add(transaction);
      }
      return ReceiptSaveResult(
        saveId: idempotencyKey,
        idempotencyKey: idempotencyKey,
        duplicate: false,
        itemCount: saved.length,
        total: saved.fold(0, (sum, tx) => sum + tx.amount),
        transactions: saved,
        transactionIds: [for (final tx in saved) tx.id],
      );
    }

    final result = await ReceiptRepository.instance.save(
      idempotencyKey: idempotencyKey,
      items: items,
    );
    for (final transaction in result.transactions) {
      TransactionRepository.instance.add(Session.spaceId, transaction);
    }
    return result;
  }

  static Future<void> removeTransaction(String id) async {
    if (_api.isRemote) await _api.delete('/transactions/$id');
    TransactionRepository.instance.remove(Session.spaceId, id);
  }
}
