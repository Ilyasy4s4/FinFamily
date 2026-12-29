import '../data/family_repository.dart';
import '../data/session.dart';
import '../data/transaction_repository.dart';
import '../models/chat_message.dart';
import '../models/transaction.dart';
import '../utils/date_labels.dart';
import '../utils/rupiah.dart';
import 'budget_service.dart';
import 'category_service.dart';

/// Balasan asisten untuk satu pertanyaan pengguna.
class ChatReply {
  const ChatReply({this.text = '', this.card, this.draft});

  final String text;
  final ChatDataCard? card;
  final ChatDraft? draft;
}

/// Asisten chat versi lokal untuk mode desain/demo.
///
/// Alurnya meniru notebook RAG FinFamily: kenali maksud pengguna dengan aturan
/// sederhana, jawab angka keuangan dari repository (bukan dikarang LLM), dan
/// aksi catat transaksi selalu menunggu konfirmasi "Simpan" / "Batal".
///
/// Di produksi, bagian ini diganti panggilan ke endpoint backend yang memakai
/// RAG + LLM; kartu data dan konfirmasi tetap sama.
class ChatAssistant {
  ChatAssistant._();

  static final ChatAssistant instance = ChatAssistant._();

  /// Batas pertanyaan per pengguna per hari (sesuai FAQ asisten).
  static const int dailyQuestionLimit = 20;

  /// Jeda "sedang mengetik" sebelum balasan muncul.
  static const Duration thinkingDelay = Duration(milliseconds: 650);

  Future<ChatReply> reply(String input) async {
    final raw = input.trim();
    final q = _norm(raw);
    if (q.isEmpty) {
      return const ChatReply(
        text: 'Silakan tulis pertanyaan atau transaksi yang ingin dicatat.',
      );
    }
    final now = DateTime.now();

    if (_isThanks(q)) {
      return const ChatReply(
        text: 'Sama-sama! Kalau ada yang mau dicek soal keuangan, tanyakan saja ya.',
      );
    }
    if (_isGreeting(q)) {
      return const ChatReply(
        text:
            'Halo! Ada yang bisa kubantu soal keuangan keluargamu? Kamu bisa '
            'cek sisa uang, total pengeluaran, mencatat transaksi, atau minta tips.',
      );
    }
    if (_wantsRecord(q)) return _record(raw);
    if (_isOutOfTopic(q)) {
      return const ChatReply(
        text:
            'Maaf, aku hanya membantu urusan keuangan keluarga. Coba tanyakan '
            'soal saldo, pengeluaran, atau catat transaksi ya.',
      );
    }
    if (_wantsHelp(q)) {
      return const ChatReply(
        text:
            'Aku bisa bantu cek sisa uang bebas belanja (atau sisa jatah untuk '
            'Anak), melihat total pengeluaran bulan ini, mencatat pemasukan dan '
            'pengeluaran lewat chat dengan konfirmasi, dan berbagi tips keuangan. '
            'Contoh: "Berapa sisa uang belanja?" atau "Catat beli kopi 28 ribu".',
      );
    }
    if (_wantsTips(q)) return ChatReply(text: _tipsFor(q));
    if (_wantsExpenseTotal(q)) return _expenseTotal(now);
    if (_wantsBalance(q)) return _balance(now);
    if (isConfirmation(raw)) {
      return const ChatReply(
        text: 'Tidak ada transaksi yang menunggu konfirmasi.',
      );
    }
    if (isCancellation(raw)) {
      return const ChatReply(text: 'Tidak ada yang perlu dibatalkan.');
    }
    return const ChatReply(
      text:
          'Maaf, aku belum paham maksudnya. Coba tulis dengan kalimat lain, '
          'misalnya "Berapa sisa uang belanja?" atau "Catat beli kopi 28 ribu".',
    );
  }

  /// Jawaban setelah draf transaksi berhasil disimpan, lengkap dengan kartu
  /// saldo terbaru.
  ChatReply confirmationReply(ChatDraft draft) {
    final card = _balanceCard(DateTime.now());
    if (Session.role == FamilyRole.anak) {
      if (draft.isIncome) {
        return ChatReply(
          text: 'Siap, pemasukan "${draft.name}" sudah dicatat.',
          card: card,
        );
      }
      return ChatReply(
        text:
            'Siap, pengeluaran "${draft.name}" sudah kucatat. '
            'Sisa jatahmu sekarang ${card.value}.',
        card: card,
      );
    }
    if (draft.isIncome) {
      return ChatReply(
        text:
            'Siap, pemasukan "${draft.name}" sudah dicatat dan langsung '
            'menambah saldo.',
        card: card,
      );
    }
    return ChatReply(
      text:
          'Siap, pengeluaran "${draft.name}" sudah kucatat. '
          'Sisa uang bebas belanja sekarang ${card.value}.',
      card: card,
    );
  }

  // ---------------------------------------------------------------------------
  // Deteksi maksud
  // ---------------------------------------------------------------------------

  static String _norm(String raw) => raw
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9\s.,]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static String _plain(String input) => input
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z\s]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  bool _isThanks(String q) =>
      q.startsWith('terima kasih') ||
      q == 'makasih' ||
      q == 'thanks' ||
      q == 'thank you';

  bool _isGreeting(String q) {
    final words = q.split(' ');
    if (words.length > 5) return false;
    const starters = [
      'halo',
      'hai',
      'hi',
      'hello',
      'pagi',
      'siang',
      'sore',
      'malam',
      'selamat',
      'assalamualaikum',
      'permisi',
      'apa kabar',
      'punten',
    ];
    return starters.any((s) => q == s || q.startsWith('$s '));
  }

  bool _wantsRecord(String q) {
    if (RegExp(r'\b(catat|mencatat|catatkan)\b').hasMatch(q)) return true;
    if (RegExp(r'^(beli|bayar|terima|gaji)\b').hasMatch(q)) return true;
    if (RegExp(r'\b(masukkan|tambahkan|input)\b').hasMatch(q) &&
        RegExp(r'\b(pengeluaran|pemasukan|transaksi)\b').hasMatch(q)) {
      return true;
    }
    return false;
  }

  bool _looksLikeIncome(String q) => RegExp(
    r'\b(pemasukan|pemasukkan|pendapatan|gaji|bonus|terima|menerima|lembur|freelance|jualan|beasiswa|honor|hadiah)\b',
  ).hasMatch(q);

  bool _isOutOfTopic(String q) {
    const keys = [
      'presiden',
      'pantun',
      'cuaca',
      'sepak bola',
      'pertandingan',
      'putarkan lagu',
      'lagu',
      'resep',
      'politik',
      'berita',
      'film',
      'puisi',
      'cara membuat kopi',
      'lelucon',
      'cerita lucu',
    ];
    return keys.any(q.contains);
  }

  bool _wantsHelp(String q) => const [
    'bisa apa',
    'bisa bantu apa',
    'fitur',
    'bantuan',
    'cara pakai',
    'cara menggunakan',
    'contoh pertanyaan',
    'apa yang bisa',
  ].any(q.contains);

  bool _wantsTips(String q) => const [
    'tips',
    'menabung',
    'nabung',
    'hemat',
    'boros',
    'dana darurat',
    'atur anggaran',
    'mengatur anggaran',
    'mengatur keuangan',
    'sisihkan',
  ].any(q.contains);

  bool _wantsExpenseTotal(String q) =>
      (q.contains('pengeluaran') ||
          q.contains('uang keluar') ||
          q.contains('uang yang keluar')) &&
      const [
        'total',
        'berapa',
        'cek',
        'lihat',
        'tampilkan',
        'rincian',
        'rekap',
      ].any(q.contains);

  bool _wantsBalance(String q) => const [
    'sisa',
    'saldo',
    'jatah',
    'uang bebas',
    'bebas belanja',
    'batas belanja',
    'uang belanja',
    'sisa budget',
  ].any(q.contains);

  static const _confirmWords = {
    'simpan',
    'ya',
    'iya',
    'oke',
    'ok',
    'lanjut',
    'lanjutkan',
    'benar',
    'betul',
    'setuju',
    'yakin',
    'boleh',
  };

  static const _negativeWords = {
    'tidak',
    'nggak',
    'gak',
    'ga',
    'enggak',
    'jangan',
    'batal',
    'batalkan',
    'gagal',
  };

  static const _cancelWords = {
    'batal',
    'batalkan',
    'batalin',
    'tidak',
    'nggak',
    'gak',
    'ga',
    'enggak',
    'jangan',
    'stop',
  };

  /// Apakah pengguna mengetik konfirmasi ("simpan", "ya", "oke", ...).
  static bool isConfirmation(String input) {
    final p = _plain(input);
    if (p.isEmpty) return false;
    final parts = p.split(' ');
    if (parts.length > 4) return false;
    if (parts.any(_negativeWords.contains)) return false;
    return parts.any(_confirmWords.contains);
  }

  /// Apakah pengguna mengetik pembatalan ("batal", "tidak jadi", ...).
  static bool isCancellation(String input) {
    final p = _plain(input);
    if (p.isEmpty) return false;
    final parts = p.split(' ');
    if (parts.length > 4) return false;
    return parts.any(_cancelWords.contains);
  }

  // ---------------------------------------------------------------------------
  // Catat transaksi
  // ---------------------------------------------------------------------------

  /// Mengambil nominal rupiah dari kalimat, mis. "28 ribu", "28rb", "28.000",
  /// "1,2 juta", atau "5 juta". Mengembalikan null jika tidak ada nominal.
  static ({int amount, String matched})? parseAmount(String text) {
    final re = RegExp(
      r'(\d+(?:[.,]\d+)*)\s*(ribu|rb|k|juta|jt|juta)?(?![a-z])',
      caseSensitive: false,
    );
    for (final m in re.allMatches(text)) {
      final number = m.group(1)!;
      final unit = (m.group(2) ?? '').toLowerCase();
      double? value;
      if (unit.isNotEmpty) {
        value = double.tryParse(number.replaceAll(',', '.'));
      } else {
        final digits = number.replaceAll(RegExp(r'[.,]'), '');
        value = int.tryParse(digits)?.toDouble();
        // Tanpa satuan, angka kecil (mis. "beli 3 telur") bukan nominal rupiah.
        if (value != null && value < 1000) continue;
      }
      if (value == null || value <= 0) continue;
      final multiplier = switch (unit) {
        'ribu' || 'rb' || 'k' => 1000,
        'juta' || 'jt' => 1000000,
        _ => 1,
      };
      final amount = (value * multiplier).round();
      if (amount <= 0) continue;
      return (amount: amount, matched: m.group(0)!);
    }
    return null;
  }

  Future<ChatReply> _record(String raw) async {
    final q = _norm(raw);
    final isIncome = _looksLikeIncome(q);
    final parsed = parseAmount(raw);
    if (parsed == null) {
      return ChatReply(
        text: isIncome
            ? 'Berapa nominal pemasukan yang diterima? Tulis lengkap, misalnya '
                  '"catat pemasukan jualan 250 ribu".'
            : 'Berapa nominalnya? Tulis lengkap, misalnya '
                  '"catat beli kopi 28 ribu".',
      );
    }
    final name = _extractName(raw, parsed.matched);
    if (isIncome) {
      return ChatReply(
        text:
            'Aku siap mencatat pemasukan ini. Setelah disimpan, nominalnya '
            'langsung menambah saldo.',
        draft: ChatDraft(isIncome: true, name: name, amount: parsed.amount),
      );
    }
    final kategori = await classifySafely(CategoryService.instance, name);
    return ChatReply(
      text:
          'Aku siap mencatat pengeluaran ini. Periksa dulu, lalu tekan '
          'Simpan atau Batal ya.',
      draft: ChatDraft(
        isIncome: false,
        name: name,
        amount: parsed.amount,
        kategori: kategori,
      ),
    );
  }

  String _extractName(String raw, String matched) {
    var text = raw.replaceFirst(matched, ' ');
    text = text
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    const stop = {
      'tolong',
      'mohon',
      'coba',
      'catat',
      'catatkan',
      'mencatat',
      'masukkan',
      'tambahkan',
      'input',
      'saya',
      'aku',
      'tadi',
      'mau',
      'ingin',
      'pengeluaran',
      'pemasukan',
      'transaksi',
      'sebesar',
      'rp',
      'rupiah',
      'ya',
      'dong',
      'deh',
      'kak',
      'kakak',
      'min',
      'ini',
      'itu',
      'untuk',
      'buat',
      'ke',
      'dalam',
      'lewat',
      'chat',
    };
    final words = text
        .split(' ')
        .where((w) => w.isNotEmpty && !stop.contains(w))
        .toList();
    if (words.isEmpty ||
        (words.length == 1 && (words.first == 'beli' || words.first == 'bayar'))) {
      return 'Pengeluaran';
    }
    final name = words.take(6).join(' ');
    return name.isEmpty ? 'Transaksi' : name[0].toUpperCase() + name.substring(1);
  }

  // ---------------------------------------------------------------------------
  // Jawaban berbasis data
  // ---------------------------------------------------------------------------

  ChatDataCard _balanceCard(DateTime now) {
    final space = Session.spaceId;
    final email = Session.email;
    if (Session.role == FamilyRole.anak) {
      final jatah = FamilyRepository.instance.jatahOf(email);
      final used = TransactionRepository.instance.personalInMonth(
        space,
        email,
        now,
      );
      return ChatDataCard(
        title: 'Sisa Jatah Bulan Ini',
        value: formatRupiah(jatah - used),
        rows: [
          ChatDataRow('Jatah bulanan', formatRupiah(jatah)),
          ChatDataRow('Terpakai', formatRupiah(used)),
        ],
        footnote: monthName(now),
      );
    }
    final budget = BudgetService.of(space);
    final used = TransactionRepository.instance.usedLimitInMonth(space, now);
    return ChatDataCard(
      title: 'Sisa Uang Bebas Belanja',
      value: formatRupiah(budget.limit - used),
      rows: [
        ChatDataRow('Batas belanja', formatRupiah(budget.limit)),
        ChatDataRow('Terpakai', formatRupiah(used)),
        ChatDataRow('Pemasukan tambahan', formatRupiah(budget.extra)),
      ],
      footnote: monthName(now),
    );
  }

  ChatReply _balance(DateTime now) {
    final space = Session.spaceId;
    final email = Session.email;
    final card = _balanceCard(now);
    if (Session.role == FamilyRole.anak) {
      final jatah = FamilyRepository.instance.jatahOf(email);
      if (jatah <= 0) {
        return ChatReply(
          text:
              'Jatah bulananmu belum ditetapkan oleh Kepala Keluarga. '
              'Sampaikan ke mereka ya.',
          card: card,
        );
      }
      final used = TransactionRepository.instance.personalInMonth(
        space,
        email,
        now,
      );
      final remaining = jatah - used;
      final text = remaining >= 0
          ? 'Sisa jatahmu bulan ini ${formatRupiah(remaining)}.'
          : 'Pengeluaranmu bulan ini sudah melebihi jatah sebesar '
                '${formatRupiah(-remaining)}. Yuk tahan belanja dulu ya.';
      return ChatReply(text: text, card: card);
    }
    final budget = BudgetService.of(space);
    if (budget.limit <= 0) {
      final text = Session.role == FamilyRole.kepala
          ? 'Batas belanja belum diatur. Yuk lengkapi Pengaturan Keuangan dulu.'
          : 'Batas belanja belum diatur. Minta Kepala Keluarga melengkapi '
                'Pengaturan Keuangan ya.';
      return ChatReply(text: text, card: card);
    }
    final used = TransactionRepository.instance.usedLimitInMonth(space, now);
    final remaining = budget.limit - used;
    final text = remaining >= 0
        ? 'Sisa uang bebas belanja bulan ini ${formatRupiah(remaining)}.'
        : 'Pengeluaran bulan ini sudah melebihi batas sebesar '
              '${formatRupiah(-remaining)}. Yuk tahan belanja dulu ya.';
    return ChatReply(text: text, card: card);
  }

  ChatReply _expenseTotal(DateTime now) {
    final space = Session.spaceId;
    final isChild = Session.role == FamilyRole.anak;
    final items = TransactionRepository.instance.all(
      space,
      memberEmail: isChild ? Session.email : null,
    );
    var needs = 0;
    var wants = 0;
    for (final item in items) {
      if (item.date.year != now.year || item.date.month != now.month) continue;
      if (item.kategori == Kategori.primer) {
        needs += item.amount;
      } else {
        wants += item.amount;
      }
    }
    final total = needs + wants;
    final card = ChatDataCard(
      title: 'Total Pengeluaran Bulan Ini',
      value: formatRupiah(total),
      rows: [
        ChatDataRow('Kebutuhan (Primer)', formatRupiah(needs)),
        ChatDataRow('Keinginan (Sekunder + Tersier)', formatRupiah(wants)),
      ],
      footnote: monthName(now),
    );
    final String text;
    if (total <= 0) {
      text = 'Belum ada pengeluaran yang tercatat bulan ini.';
    } else if (isChild) {
      text = 'Total pengeluaranmu bulan ini ${formatRupiah(total)}.';
    } else {
      text = 'Total pengeluaran keluarga bulan ini ${formatRupiah(total)}.';
    }
    return ChatReply(text: text, card: card);
  }

  String _tipsFor(String q) {
    if (q.contains('dana darurat')) {
      return 'Dana darurat sebaiknya dikumpulkan 3–6 kali pengeluaran '
          'bulanan dan disimpan terpisah dari uang belanja. Mulai dari target '
          'kecil, lalu naikkan bertahap ya.';
    }
    if (q.contains('hemat') ||
        q.contains('boros') ||
        q.contains('listrik') ||
        q.contains('tagihan')) {
      return 'Tips hemat: buat daftar belanja dan tetapkan batas anggaran, '
          'tunda pembelian yang tidak mendesak selama satu hari, matikan alat '
          'yang tidak dipakai, dan gabungkan perjalanan dalam satu rute.';
    }
    if (q.contains('anggaran') || q.contains('atur keuangan')) {
      return 'Atur anggaran dengan urutan: dahulukan kebutuhan pokok, '
          'cicilan, dan pendidikan; sisihkan tabungan; baru keinginan. Setelah '
          'itu cek sisa batas belanja secara rutin.';
    }
    return 'Mulai dari menyisihkan 10% pemasukan di awal, segera setelah uang '
        'masuk, lalu naikkan bertahap. Untuk target tertentu, tentukan jumlah '
        'dan tenggatnya, lalu bagi kekurangannya dengan sisa bulan untuk tahu '
        'setoran per bulan.';
  }
}
