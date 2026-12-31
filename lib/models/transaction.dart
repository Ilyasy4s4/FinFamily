enum Kategori { primer, sekunder, tersier }

extension KategoriX on Kategori {
  String get label => switch (this) {
        Kategori.primer => 'Primer',
        Kategori.sekunder => 'Sekunder',
        Kategori.tersier => 'Tersier',
      };
}

/// Dari jatah mana pengeluaran diambil. Jatah kebutuhan, tagihan, dan cicilan
/// berasal dari Pengaturan Awal; hanya kelebihannya yang memotong bebas belanja.
enum PosAnggaran { kebutuhan, tagihan, cicilan, bebas }

extension PosAnggaranX on PosAnggaran {
  String get label => switch (this) {
        PosAnggaran.kebutuhan => 'Kebutuhan',
        PosAnggaran.tagihan => 'Tagihan',
        PosAnggaran.cicilan => 'Cicilan',
        PosAnggaran.bebas => 'Bebas belanja',
      };
}

/// Pos untuk transaksi tanpa pos: Primer = kebutuhan, lainnya = bebas.
PosAnggaran posFromKategori(Kategori kategori) => kategori == Kategori.primer
    ? PosAnggaran.kebutuhan
    : PosAnggaran.bebas;

/// Usulan pos dari nama barang (aturan sama dengan backend).
PosAnggaran suggestPos(String name, Kategori kategori) {
  final words = name.toLowerCase().split(RegExp(r'[^a-z]+')).toSet();
  if (words.any(const {'cicilan', 'angsuran'}.contains)) {
    return PosAnggaran.cicilan;
  }
  if (words.any(const {
    'tagihan', 'listrik', 'pln', 'pdam', 'internet', 'wifi', 'indihome',
    'pulsa', 'token', 'langganan',
  }.contains)) {
    return PosAnggaran.tagihan;
  }
  return posFromKategori(kategori);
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
    PosAnggaran? pos,
  }) : _pos = pos;

  final PosAnggaran? _pos;

  PosAnggaran get pos => _pos ?? posFromKategori(kategori);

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
      pos: PosAnggaran.values.asNameMap()[json['pos']],
    );
  }
}
