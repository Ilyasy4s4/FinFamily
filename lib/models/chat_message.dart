import 'transaction.dart';

/// Pengirim pesan di ruang chat asisten.
enum ChatRole { user, assistant }

/// Status draf transaksi yang dibuat asisten lewat chat.
enum ChatDraftStatus { pending, saved, cancelled }

/// Satu baris rincian pada kartu data jawaban asisten.
class ChatDataRow {
  const ChatDataRow(this.label, this.value);

  final String label;
  final String value;
}

/// Kartu data terstruktur yang menempel pada jawaban asisten.
///
/// Angka di sini dihitung aplikasi dari data keuangan (bukan dikarang LLM),
/// supaya nominal yang tampil selalu sama dengan isi Beranda.
class ChatDataCard {
  const ChatDataCard({
    required this.title,
    required this.value,
    this.rows = const [],
    this.footnote,
  });

  final String title;
  final String value;
  final List<ChatDataRow> rows;
  final String? footnote;
}

/// Draf transaksi dari chat yang menunggu konfirmasi pengguna.
/// Baru disimpan ke pembukuan setelah pengguna menekan "Simpan".
class ChatDraft {
  const ChatDraft({
    required this.isIncome,
    required this.name,
    required this.amount,
    this.kategori = Kategori.sekunder,
    this.status = ChatDraftStatus.pending,
    this.approvalId,
    this.reason,
    this.scope,
    this.source,
  });

  final bool isIncome;
  final String name;
  final int amount;

  /// Kategori pengeluaran (Primer/Sekunder/Tersier); tidak dipakai pemasukan.
  final Kategori kategori;
  final ChatDraftStatus status;

  /// ID persetujuan di layanan agen (dipakai untuk endpoint keputusan).
  final String? approvalId;

  /// Alasan guardrail yang ditampilkan sebelum pengguna menyimpan draf.
  final String? reason;

  /// Cakupan transaksi di layanan agen: 'keluarga' atau 'pribadi'.
  final String? scope;

  /// Sumber pemasukan dari layanan agen ('gaji', 'bonus', ...).
  final String? source;

  String get jenisLabel => isIncome ? 'Pemasukan' : 'Pengeluaran';

  String? get sourceLabel => switch (source) {
    'gaji' => 'Gaji',
    'freelance' => 'Freelance',
    'bonus' => 'Bonus',
    'beasiswa' => 'Beasiswa',
    'lainnya' => 'Lainnya',
    _ => null,
  };

  ChatDraft copyWith({ChatDraftStatus? status}) => ChatDraft(
    isIncome: isIncome,
    name: name,
    amount: amount,
    kategori: kategori,
    status: status ?? this.status,
    approvalId: approvalId,
    reason: reason,
    scope: scope,
    source: source,
  );
}

/// Satu gelembung pesan di layar Asisten FinFamily.
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.role,
    required this.text,
    required this.time,
    this.card,
    this.draft,
  });

  final String id;
  final ChatRole role;
  final String text;
  final DateTime time;
  final ChatDataCard? card;
  final ChatDraft? draft;

  ChatMessage copyWith({
    String? text,
    ChatDataCard? card,
    ChatDraft? draft,
  }) => ChatMessage(
    id: id,
    role: role,
    text: text ?? this.text,
    time: time,
    card: card ?? this.card,
    draft: draft ?? this.draft,
  );
}
