enum Kategori { primer, sekunder, tersier }

extension KategoriX on Kategori {
  String get label => switch (this) {
        Kategori.primer => 'Primer',
        Kategori.sekunder => 'Sekunder',
        Kategori.tersier => 'Tersier',
      };
}

class Transaction {
  const Transaction({
    required this.id,
    required this.name,
    required this.amount,
    required this.kategori,
    required this.date,
    this.note = '',
    this.authorEmail = '',
    this.isPersonal = false,
  });

  final String id;
  final String name;
  final int amount;
  final Kategori kategori;
  final DateTime date;
  final String note;

  /// Akun yang mencatat transaksi.
  final String authorEmail;

  /// true = transaksi pribadi Anak (dihitung dari jatah, bukan dari batas keluarga).
  final bool isPersonal;

  factory Transaction.fromJson(Map<String, dynamic> json) {
    final kategori = switch (json['kategori']) {
      'primer' => Kategori.primer,
      'tersier' => Kategori.tersier,
      _ => Kategori.sekunder,
    };
    final rawDate = json['date'];
    final date = rawDate is String
        ? (DateTime.tryParse(rawDate)?.toLocal() ?? DateTime.now())
        : DateTime.now();
    return Transaction(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      amount: (json['amount'] as num?)?.round() ?? 0,
      kategori: kategori,
      date: DateTime(date.year, date.month, date.day),
      note: (json['note'] ?? '').toString(),
      authorEmail: (json['authorEmail'] ?? '').toString(),
      isPersonal: json['isPersonal'] == true,
    );
  }
}
