/// Sumber pemasukan tambahan yang dicatat setelah Pengaturan Awal.
enum IncomeSource { gaji, freelance, bonus, beasiswa, lainnya }

extension IncomeSourceX on IncomeSource {
  String get label => switch (this) {
    IncomeSource.gaji => 'Gaji',
    IncomeSource.freelance => 'Freelance',
    IncomeSource.bonus => 'Bonus',
    IncomeSource.beasiswa => 'Beasiswa',
    IncomeSource.lainnya => 'Lainnya',
  };
}

/// Satu pemasukan yang benar-benar diterima.
///
/// [spendingAllocation] adalah porsi yang boleh menambah batas belanja.
/// Bawaannya seluruh [amount] (pemasukan langsung menambah saldo); sisanya
/// dianggap surplus/tabungan bila pengguna menyisihkan sebagian.
class IncomeEntry {
  const IncomeEntry({
    required this.id,
    required this.amount,
    required this.source,
    required this.date,
    this.note = '',
    this.spendingAllocation = 0,
  });

  final String id;
  final int amount;
  final IncomeSource source;
  final DateTime date;
  final String note;
  final int spendingAllocation;

  factory IncomeEntry.fromJson(Map<String, dynamic> json) {
    final source = switch (json['source']) {
      'gaji' => IncomeSource.gaji,
      'bonus' => IncomeSource.bonus,
      'beasiswa' => IncomeSource.beasiswa,
      'lainnya' => IncomeSource.lainnya,
      _ => IncomeSource.freelance,
    };
    final rawDate = json['date'];
    final date = rawDate is String
        ? (DateTime.tryParse(rawDate)?.toLocal() ?? DateTime.now())
        : DateTime.now();
    return IncomeEntry(
      id: (json['id'] ?? '').toString(),
      amount: (json['amount'] as num?)?.round() ?? 0,
      source: source,
      date: DateTime(date.year, date.month, date.day),
      note: (json['note'] ?? '').toString(),
      spendingAllocation: (json['spendingAllocation'] as num?)?.round() ?? 0,
    );
  }
}
