import '../data/app_sync.dart';
import '../data/family_repository.dart';
import '../data/session.dart';
import '../models/chat_message.dart';
import '../models/income_entry.dart';
import '../models/transaction.dart';
import 'chat_assistant.dart';

/// Status satu giliran percakapan asisten.
enum ChatTurnStatus { completed, waitingApproval, quotaExceeded, error }

/// Kuota pertanyaan harian dari layanan asisten.
class ChatQuota {
  const ChatQuota({
    required this.limit,
    required this.remaining,
    required this.used,
  });

  final int limit;
  final int remaining;
  final int used;
}

/// Balasan asisten untuk satu pesan pengguna.
class ChatTurnResult {
  const ChatTurnResult({
    required this.status,
    required this.answer,
    this.threadId,
    this.card,
    this.draft,
    this.quota,
  });

  final ChatTurnStatus status;
  final String answer;
  final String? threadId;
  final ChatDataCard? card;
  final ChatDraft? draft;
  final ChatQuota? quota;
}

/// Hasil tombol/ketikan "Simpan" atau "Batal" untuk satu draf.
class ChatDecisionResult {
  const ChatDecisionResult({
    required this.approved,
    required this.answer,
    this.card,
    this.draft,
  });

  final bool approved;
  final String answer;
  final ChatDataCard? card;
  final ChatDraft? draft;
}

/// Kontrak backend asisten chat yang dipakai `ChatScreen`.
abstract class ChatBackend {
  /// Jeda "sedang mengetik" sebelum balasan ditampilkan.
  Duration get thinkingDelay;

  Future<ChatTurnResult> send({
    required String userEmail,
    required String message,
    String? threadId,
  });

  Future<ChatDecisionResult> decide({
    required String userEmail,
    required ChatDraft draft,
    required bool approved,
  });
}

/// Backend lokal (mode fixture/test): memakai [ChatAssistant] dan repository
/// di memori, tanpa jaringan.
class LocalChatBackend implements ChatBackend {
  @override
  Duration get thinkingDelay => ChatAssistant.thinkingDelay;

  @override
  Future<ChatTurnResult> send({
    required String userEmail,
    required String message,
    String? threadId,
  }) async {
    final reply = await ChatAssistant.instance.reply(message);
    return ChatTurnResult(
      status: reply.draft != null
          ? ChatTurnStatus.waitingApproval
          : ChatTurnStatus.completed,
      answer: reply.text,
      card: reply.card,
      draft: reply.draft,
    );
  }

  @override
  Future<ChatDecisionResult> decide({
    required String userEmail,
    required ChatDraft draft,
    required bool approved,
  }) async {
    if (!approved) {
      return ChatDecisionResult(
        approved: false,
        answer: 'Baik, pencatatan dibatalkan. Tidak ada data yang diubah.',
        draft: draft.copyWith(status: ChatDraftStatus.cancelled),
      );
    }
    await _persistDraft(draft);
    final reply = ChatAssistant.instance.confirmationReply(draft);
    return ChatDecisionResult(
      approved: true,
      answer: reply.text,
      card: reply.card,
      draft: draft.copyWith(status: ChatDraftStatus.saved),
    );
  }

  Future<void> _persistDraft(ChatDraft draft) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (draft.isIncome) {
      await AppSync.addIncome(
        IncomeEntry(
          id: 'chat-${now.microsecondsSinceEpoch}',
          amount: draft.amount,
          source: _incomeSourceFor(draft.name),
          date: today,
          note: draft.name,
          spendingAllocation: draft.amount,
        ),
      );
      return;
    }
    await AppSync.addTransaction(
      Transaction(
        id: 'chat-${now.microsecondsSinceEpoch}',
        name: draft.name,
        amount: draft.amount,
        kategori: draft.kategori,
        pos: suggestPos(draft.name, draft.kategori),
        date: today,
        note: 'Dicatat lewat Asisten FinFamily',
        authorEmail: Session.email,
        isPersonal: Session.role == FamilyRole.anak,
      ),
    );
  }

  IncomeSource _incomeSourceFor(String name) {
    final n = name.toLowerCase();
    if (n.contains('gaji')) return IncomeSource.gaji;
    if (n.contains('bonus') || n.contains('thr')) return IncomeSource.bonus;
    if (n.contains('beasiswa')) return IncomeSource.beasiswa;
    if (n.contains('freelance') || n.contains('freelancer')) {
      return IncomeSource.freelance;
    }
    return IncomeSource.lainnya;
  }
}
