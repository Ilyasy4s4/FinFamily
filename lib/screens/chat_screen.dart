import 'dart:async';

import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../api/chat_agent_client.dart';
import '../data/auth_repository.dart';
import '../data/family_repository.dart';
import '../data/session.dart';
import '../models/chat_message.dart';
import '../models/transaction.dart';
import '../services/chat_assistant.dart';
import '../services/chat_backend.dart';
import '../theme/app_colors.dart';
import '../utils/rupiah.dart';
import '../widgets/app_background.dart';

/// Layar Asisten FinFamily.
///
/// Desain mengikuti alur notebook RAG FinFamily:
/// - jawaban angka memakai kartu data yang dihitung backend dari data akun,
/// - transaksi yang disebut lewat chat tidak langsung disimpan, tetapi
///   menjadi draf dengan tombol "Simpan" / "Batal",
/// - kuota tanya dibatasi per hari (bawaan 20 pertanyaan) sesuai FAQ.
///
/// Backend bawaan adalah layanan agen mandiri (`finfamily-agent`) lewat
/// [ChatAgentClient]. Pada mode fixture (test) atau bila [backend] diisi,
/// layar memakai backend tersebut (mis. `LocalChatBackend`).
class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    this.questionLimit = ChatAssistant.dailyQuestionLimit,
    this.backend,
  });

  /// Batas kuota pertanyaan harian (dipakai sampai layanan mengirim kuota).
  final int questionLimit;

  /// Backend asisten; null = pilih otomatis (lokal saat mode fixture,
  /// layanan agen di aplikasi sebenarnya).
  final ChatBackend? backend;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final List<ChatMessage> _messages = [];

  late final ChatBackend _backend;
  late int _quotaLimit;
  late int _remaining;
  int _quotaUsed = 0;
  String? _threadId;
  bool _thinking = false;
  bool _savingDraft = false;
  bool _cancellingDraft = false;
  int _nextId = 0;

  bool get _isChild => Session.role == FamilyRole.anak;

  bool get _canSend =>
      !_thinking &&
      !_savingDraft &&
      !_cancellingDraft &&
      _remaining > 0 &&
      _input.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _backend =
        widget.backend ??
        (ApiClient.instance.fixtureMode
            ? LocalChatBackend()
            : ChatAgentClient());
    _quotaLimit = widget.questionLimit;
    _remaining = widget.questionLimit;
    _input.addListener(_onInputChanged);
  }

  @override
  void dispose() {
    _input.removeListener(_onInputChanged);
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onInputChanged() {
    if (mounted) setState(() {});
  }

  String get _firstName {
    final user = AuthRepository.instance.currentUser;
    final full = (user != null && user.name.trim().isNotEmpty)
        ? user.name.trim()
        : AuthRepository.instance.nameOf(Session.email);
    if (full.trim().isEmpty) return '';
    return full.trim().split(RegExp(r'\s+')).first;
  }

  // ---------------------------------------------------------------------------
  // Alur percakapan
  // ---------------------------------------------------------------------------

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _input.text).trim();
    if (text.isEmpty ||
        _thinking ||
        _savingDraft ||
        _cancellingDraft ||
        _remaining <= 0) {
      return;
    }

    if (_input.text.isNotEmpty) _input.clear();
    FocusScope.of(context).unfocus();

    // Ketikan "simpan"/"batal" saat ada draf pending adalah konfirmasi draf,
    // bukan pertanyaan baru, sehingga tidak mengurangi kuota.
    final typedDecision =
        _pendingDraftIndex() >= 0 &&
        (ChatAssistant.isConfirmation(text) ||
            ChatAssistant.isCancellation(text));

    final previousRemaining = _remaining;
    final previousUsed = _quotaUsed;
    final now = DateTime.now();
    setState(() {
      if (!typedDecision) {
        // Optimistis: kuota dikoreksi dari respons layanan (atau dikembalikan
        // bila permintaan gagal sebelum diproses).
        _remaining = _remaining > 0 ? _remaining - 1 : 0;
        if (_quotaLimit > 0) _quotaUsed = _quotaLimit - _remaining;
      }
      _messages.add(
        ChatMessage(
          id: 'm${_nextId++}',
          role: ChatRole.user,
          text: text,
          time: now,
        ),
      );
      _thinking = true;
    });
    _scrollToBottom();

    if (_backend.thinkingDelay > Duration.zero) {
      await Future<void>.delayed(_backend.thinkingDelay);
      if (!mounted) return;
    }

    if (typedDecision) {
      final pending = _pendingDraftIndex();
      if (pending >= 0 && ChatAssistant.isCancellation(text)) {
        await _cancelDraft(pending, typed: true);
        return;
      }
      if (pending >= 0 && ChatAssistant.isConfirmation(text)) {
        await _saveDraft(pending);
        return;
      }
    }

    ChatTurnResult result;
    try {
      result = await _backend.send(
        userEmail: Session.email,
        message: text,
        threadId: _threadId,
      );
    } on ApiException catch (e) {
      _receiveChatError(previousRemaining, previousUsed, _chatErrorText(e));
      return;
    } catch (_) {
      _receiveChatError(
        previousRemaining,
        previousUsed,
        'Maaf, asisten sedang tidak bisa menjawab. Coba lagi sebentar ya.',
      );
      return;
    }
    if (!mounted) return;

    final superseded = <ChatDraft>[];
    setState(() {
      if (result.threadId != null && result.threadId!.isNotEmpty) {
        _threadId = result.threadId;
      }
      final quota = result.quota;
      if (quota != null) {
        if (quota.limit > 0) _quotaLimit = quota.limit;
        _remaining = quota.remaining;
        _quotaUsed = quota.used;
      }

      final replyDraft = result.draft;
      var attachDraft = replyDraft != null;
      if (replyDraft != null && replyDraft.status == ChatDraftStatus.pending) {
        // Hanya boleh ada satu draf yang menunggu konfirmasi.
        for (var i = 0; i < _messages.length; i++) {
          final draft = _messages[i].draft;
          if (draft != null &&
              draft.status == ChatDraftStatus.pending &&
              (replyDraft.approvalId == null ||
                  draft.approvalId != replyDraft.approvalId)) {
            if (draft.approvalId != null) superseded.add(draft);
            _messages[i] = _messages[i].copyWith(
              draft: draft.copyWith(status: ChatDraftStatus.cancelled),
            );
          }
        }
      } else if (replyDraft != null) {
        // Konfirmasi/pembatalan lewat ketikan diproses layanan agen:
        // perbarui kartu draf yang sudah tampil, bukan menambah kartu baru.
        for (var i = _messages.length - 1; i >= 0; i--) {
          final existing = _messages[i].draft;
          if (existing != null &&
              existing.status == ChatDraftStatus.pending &&
              (existing.approvalId == null ||
                  existing.approvalId == replyDraft.approvalId)) {
            _messages[i] = _messages[i].copyWith(draft: replyDraft);
            attachDraft = false;
            break;
          }
        }
      }

      _messages.add(
        ChatMessage(
          id: 'm${_nextId++}',
          role: ChatRole.assistant,
          text: result.answer,
          time: DateTime.now(),
          card: result.card,
          draft: attachDraft ? replyDraft : null,
        ),
      );
      _thinking = false;
    });
    for (final draft in superseded) {
      unawaited(_rejectSuperseded(draft));
    }
    _scrollToBottom();
  }

  void _receiveChatError(int previousRemaining, int previousUsed, String text) {
    if (!mounted) return;
    setState(() {
      _remaining = previousRemaining;
      _quotaUsed = previousUsed;
      _messages.add(
        ChatMessage(
          id: 'm${_nextId++}',
          role: ChatRole.assistant,
          text: text,
          time: DateTime.now(),
        ),
      );
      _thinking = false;
    });
    _scrollToBottom();
  }

  String _chatErrorText(ApiException e) {
    if (e.statusCode == null) return e.message;
    if (e.statusCode == 404) {
      return 'Maaf, akun ini belum terdaftar di layanan Asisten FinFamily.';
    }
    return 'Maaf, asisten belum bisa memproses permintaanmu: ${e.message}';
  }

  /// Best-effort: draf lama yang digantikan draf baru tidak boleh tetap
  /// berstatus pending di layanan agen.
  Future<void> _rejectSuperseded(ChatDraft draft) async {
    try {
      await _backend.decide(
        userEmail: Session.email,
        draft: draft,
        approved: false,
      );
    } catch (_) {
      // Draf lama sudah tidak ditampilkan sebagai pending di layar.
    }
  }

  int _pendingDraftIndex() {
    for (var i = _messages.length - 1; i >= 0; i--) {
      final draft = _messages[i].draft;
      if (draft != null && draft.status == ChatDraftStatus.pending) return i;
    }
    return -1;
  }

  Future<void> _cancelDraft(int index, {bool typed = false}) async {
    if (_savingDraft || _cancellingDraft) return;
    if (!typed && _thinking) return;
    if (index < 0 || index >= _messages.length) {
      if (typed && mounted) setState(() => _thinking = false);
      return;
    }
    final draft = _messages[index].draft;
    if (draft == null || draft.status != ChatDraftStatus.pending) {
      if (typed && mounted) setState(() => _thinking = false);
      return;
    }

    setState(() => _cancellingDraft = true);
    try {
      final result = await _backend.decide(
        userEmail: Session.email,
        draft: draft,
        approved: false,
      );
      if (!mounted) return;
      setState(() {
        _messages[index] = _messages[index].copyWith(
          draft: draft.copyWith(status: ChatDraftStatus.cancelled),
        );
        _messages.add(
          ChatMessage(
            id: 'm${_nextId++}',
            role: ChatRole.assistant,
            text: result.answer,
            time: DateTime.now(),
            card: result.card,
          ),
        );
        _cancellingDraft = false;
        _thinking = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _messages.add(
          ChatMessage(
            id: 'm${_nextId++}',
            role: ChatRole.assistant,
            text: _decisionErrorText(e, saving: false),
            time: DateTime.now(),
          ),
        );
        _cancellingDraft = false;
        _thinking = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _messages.add(
          ChatMessage(
            id: 'm${_nextId++}',
            role: ChatRole.assistant,
            text:
                'Maaf, pembatalan belum diproses. Coba tekan Batal sekali lagi ya.',
            time: DateTime.now(),
          ),
        );
        _cancellingDraft = false;
        _thinking = false;
      });
    }
    _scrollToBottom();
  }

  Future<void> _saveDraft(int index) async {
    if (index < 0 || index >= _messages.length) {
      if (mounted) setState(() => _thinking = false);
      return;
    }
    final draft = _messages[index].draft;
    if (draft == null ||
        draft.status != ChatDraftStatus.pending ||
        _savingDraft) {
      if (mounted) setState(() => _thinking = false);
      return;
    }

    setState(() => _savingDraft = true);
    try {
      final result = await _backend.decide(
        userEmail: Session.email,
        draft: draft,
        approved: true,
      );
      if (!mounted) return;
      setState(() {
        _messages[index] = _messages[index].copyWith(
          draft: draft.copyWith(status: ChatDraftStatus.saved),
        );
        _messages.add(
          ChatMessage(
            id: 'm${_nextId++}',
            role: ChatRole.assistant,
            text: result.answer,
            time: DateTime.now(),
            card: result.card,
          ),
        );
        _savingDraft = false;
        _thinking = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _messages.add(
          ChatMessage(
            id: 'm${_nextId++}',
            role: ChatRole.assistant,
            text: _decisionErrorText(e, saving: true),
            time: DateTime.now(),
          ),
        );
        _savingDraft = false;
        _thinking = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _messages.add(
          ChatMessage(
            id: 'm${_nextId++}',
            role: ChatRole.assistant,
            text:
                'Maaf, transaksi belum tersimpan. Coba tekan Simpan sekali lagi ya.',
            time: DateTime.now(),
          ),
        );
        _savingDraft = false;
        _thinking = false;
      });
    }
    _scrollToBottom();
  }

  String _decisionErrorText(ApiException e, {required bool saving}) {
    final subject = saving
        ? 'Maaf, transaksi belum tersimpan'
        : 'Maaf, pembatalan belum diproses';
    if (e.statusCode == null) return '$subject. ${e.message}';
    return '$subject: ${e.message}';
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
  }

  Future<void> _confirmNewChat() async {
    if (_messages.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text(
          'Mulai percakapan baru?',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AppColors.ink,
          ),
        ),
        content: const Text(
          'Pesan di percakapan ini akan dihapus. Sisa kuota pertanyaan hari '
          'ini tidak berubah.',
          style: TextStyle(fontSize: 13.5, height: 1.45, color: AppColors.body),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(
              'Batal',
              style: TextStyle(color: AppColors.body, fontWeight: FontWeight.w700),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(
              'Mulai baru',
              style: TextStyle(
                color: AppColors.accentDeep,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _messages.clear();
      _nextId = 0;
      _threadId = null;
      _thinking = false;
      _savingDraft = false;
      _cancellingDraft = false;
    });
  }

  // ---------------------------------------------------------------------------
  // Tampilan
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          const Positioned.fill(child: AppBackground()),
          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  children: [
                    _buildHeader(),
                    Expanded(
                      child: _messages.isEmpty
                          ? _buildWelcome()
                          : _buildMessages(),
                    ),
                    if (_remaining <= 0)
                      _buildQuotaBanner()
                    else
                      _Composer(
                        controller: _input,
                        thinking: _thinking,
                        canSend: _canSend,
                        onSend: _send,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    final subtitle = _remaining > 0
        ? 'Online · sisa $_remaining pertanyaan'
        : 'Batas pertanyaan hari ini habis';
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 6, 8, 8),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Kembali',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(
              Icons.arrow_back_ios_new_rounded,
              size: 19,
              color: AppColors.ink,
            ),
          ),
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: AppColors.logoGradient,
              border: Border.all(color: Colors.white, width: 2.5),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x26C2410C),
                  blurRadius: 10,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: const Icon(
              Icons.auto_awesome_rounded,
              size: 20,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Asisten FinFamily',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0xFF2E9E6B),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Percakapan baru',
            onPressed: _messages.isEmpty ? null : _confirmNewChat,
            icon: Icon(
              Icons.add_comment_outlined,
              size: 21,
              color: _messages.isEmpty ? AppColors.hint : AppColors.ink,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWelcome() {
    final first = _firstName;
    final greeting = first.isEmpty ? 'Halo! 👋' : 'Halo, $first! 👋';
    final suggestions = _isChild
        ? const [
            (
              Icons.account_balance_wallet_outlined,
              'Sisa jatahku berapa?',
            ),
            (Icons.receipt_long_outlined, 'Total pengeluaran bulan ini'),
            (Icons.edit_note_rounded, 'Catat beli boba 15 ribu'),
            (Icons.lightbulb_outline_rounded, 'Tips menabung'),
          ]
        : const [
            (Icons.account_balance_wallet_outlined, 'Sisa uang belanja?'),
            (Icons.receipt_long_outlined, 'Total pengeluaran bulan ini'),
            (Icons.edit_note_rounded, 'Catat beli kopi 28 ribu'),
            (Icons.lightbulb_outline_rounded, 'Tips menabung'),
          ];

    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: constraints.maxHeight > 36 ? constraints.maxHeight - 36 : 0,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 76,
                height: 76,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AppColors.logoGradient,
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x40C2410C),
                      blurRadius: 22,
                      offset: Offset(0, 10),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.auto_awesome_rounded,
                  size: 34,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                greeting,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Aku Asisten FinFamily. Tanyakan kondisi keuanganmu atau suruh '
                'aku mencatat transaksi lewat chat.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.5,
                  color: AppColors.body,
                ),
              ),
              const SizedBox(height: 26),
              const Text(
                'COBA TANYAKAN',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                  color: AppColors.muted,
                ),
              ),
              const SizedBox(height: 12),
              for (final item in suggestions)
                _SuggestionTile(
                  icon: item.$1,
                  label: item.$2,
                  onTap: () => _send(item.$2),
                ),
              const SizedBox(height: 4),
              const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(
                      Icons.info_outline_rounded,
                      size: 14,
                      color: AppColors.muted,
                    ),
                  ),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Angka keuangan dihitung dari data akunmu. Asisten tetap '
                      'bisa keliru, jadi periksa lagi sebelum menyimpan.',
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.45,
                        color: AppColors.muted,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMessages() {
    final count = _messages.length + (_thinking ? 1 : 0);
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
      itemCount: count,
      itemBuilder: (context, index) {
        if (index >= _messages.length) return const _TypingBubble();
        final message = _messages[index];
        if (message.role == ChatRole.user) return _UserBubble(message: message);
        final pending = message.draft?.status == ChatDraftStatus.pending;
        return _AssistantBubble(
          message: message,
          timeLabel: _formatTime(message.time),
          saving: _savingDraft && pending,
          cancelling: _cancellingDraft && pending,
          onSave: () => _saveDraft(index),
          onCancel: () => _cancelDraft(index),
        );
      },
    );
  }

  Widget _buildQuotaBanner() {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(top: BorderSide(color: AppColors.fieldBorder)),
        boxShadow: [
          BoxShadow(
            color: Color(0x0F8A4B16),
            blurRadius: 18,
            offset: Offset(0, -6),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.softFill,
            ),
            child: const Icon(
              Icons.hourglass_bottom_rounded,
              size: 21,
              color: AppColors.accentDeep,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Batas pertanyaan hari ini habis',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Kamu sudah bertanya $_quotaUsed kali. '
                  'Kembali lagi besok ya.',
                  style: const TextStyle(
                    fontSize: 12.5,
                    height: 1.4,
                    color: AppColors.body,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String _formatTime(DateTime time) {
  final h = time.hour.toString().padLeft(2, '0');
  final m = time.minute.toString().padLeft(2, '0');
  return '$h.$m';
}

class _SuggestionTile extends StatelessWidget {
  const _SuggestionTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(18);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: AppColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: const BorderSide(color: AppColors.fieldBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: AppColors.softFill,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, size: 19, color: AppColors.accentDeep),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                const Icon(
                  Icons.north_east_rounded,
                  size: 17,
                  color: AppColors.muted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UserBubble extends StatelessWidget {
  const _UserBubble({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 44, bottom: 14),
      child: Align(
        alignment: Alignment.centerRight,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 310),
          padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
          decoration: const BoxDecoration(
            gradient: AppColors.buttonDeepGradient,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(20),
              topRight: Radius.circular(6),
              bottomLeft: Radius.circular(20),
              bottomRight: Radius.circular(20),
            ),
            boxShadow: [
              BoxShadow(
                color: Color(0x26C2410C),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Text(
            message.text,
            style: const TextStyle(
              fontSize: 14,
              height: 1.45,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}

class _AssistantBubble extends StatelessWidget {
  const _AssistantBubble({
    required this.message,
    required this.timeLabel,
    required this.saving,
    required this.cancelling,
    required this.onSave,
    required this.onCancel,
  });

  final ChatMessage message;
  final String timeLabel;
  final bool saving;
  final bool cancelling;
  final VoidCallback onSave;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final card = message.card;
    final draft = message.draft;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: AppColors.logoGradient,
            ),
            child: const Icon(
              Icons.auto_awesome_rounded,
              size: 14,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  constraints: const BoxConstraints(maxWidth: 330),
                  padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(6),
                      topRight: Radius.circular(20),
                      bottomLeft: Radius.circular(20),
                      bottomRight: Radius.circular(20),
                    ),
                    border: Border.all(color: AppColors.fieldBorder),
                  ),
                  child: Text(
                    message.text,
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.45,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                if (card != null) ...[
                  const SizedBox(height: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 330),
                    child: _DataCard(card: card),
                  ),
                ],
                if (draft != null) ...[
                  const SizedBox(height: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: _DraftCard(
                      draft: draft,
                      saving: saving,
                      cancelling: cancelling,
                      onSave: onSave,
                      onCancel: onCancel,
                    ),
                  ),
                ],
                Padding(
                  padding: const EdgeInsets.only(top: 4, left: 4),
                  child: Text(
                    timeLabel,
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: AppColors.muted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TypingBubble extends StatelessWidget {
  const _TypingBubble();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: AppColors.logoGradient,
            ),
            child: const Icon(
              Icons.auto_awesome_rounded,
              size: 14,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(6),
                topRight: Radius.circular(20),
                bottomLeft: Radius.circular(20),
                bottomRight: Radius.circular(20),
              ),
              border: Border.all(color: AppColors.fieldBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < 3; i++) ...[
                  if (i > 0) const SizedBox(width: 5),
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i == 1
                          ? AppColors.primarySoft
                          : const Color(0xFFE3CDB8),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DataCard extends StatelessWidget {
  const _DataCard({required this.card});

  final ChatDataCard card;

  IconData get _icon {
    if (card.title.startsWith('Total')) return Icons.receipt_long_outlined;
    if (card.title.startsWith('Sisa Jatah')) return Icons.savings_outlined;
    return Icons.account_balance_wallet_outlined;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: AppColors.softFill,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(_icon, size: 15, color: AppColors.accentDeep),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  card.title,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.accentDeep,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            card.value,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
              color: AppColors.ink,
            ),
          ),
          if (card.rows.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final row in card.rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2.5),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        row.label,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.body,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      row.value,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
          ],
          if (card.footnote != null) ...[
            const SizedBox(height: 6),
            Text(
              card.footnote!,
              style: const TextStyle(fontSize: 10.5, color: AppColors.muted),
            ),
          ],
        ],
      ),
    );
  }
}

class _DraftCard extends StatelessWidget {
  const _DraftCard({
    required this.draft,
    required this.saving,
    required this.cancelling,
    required this.onSave,
    required this.onCancel,
  });

  final ChatDraft draft;
  final bool saving;
  final bool cancelling;
  final VoidCallback onSave;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final status = draft.status;
    final pending = status == ChatDraftStatus.pending;
    final busy = saving || cancelling;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: pending ? const Color(0xFFFFD0A0) : AppColors.fieldBorder,
          width: pending ? 1.5 : 1.2,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F8A4B16),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: AppColors.softFill,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  draft.isIncome
                      ? Icons.south_west_rounded
                      : Icons.north_east_rounded,
                  size: 15,
                  color: AppColors.accentDeep,
                ),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Konfirmasi pencatatan',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.1,
                    color: AppColors.accentDeep,
                  ),
                ),
              ),
              if (status == ChatDraftStatus.saved)
                const _StatusChip(saved: true),
              if (status == ChatDraftStatus.cancelled)
                const _StatusChip(saved: false),
            ],
          ),
          const SizedBox(height: 10),
          _DraftRow(label: 'Jenis', value: draft.jenisLabel),
          _DraftRow(label: 'Nama', value: draft.name),
          if (!draft.isIncome)
            _DraftRow(label: 'Kategori', value: draft.kategori.label),
          if (draft.isIncome && draft.sourceLabel != null)
            _DraftRow(label: 'Sumber', value: draft.sourceLabel!),
          _DraftRow(
            label: 'Nominal',
            value: formatRupiah(draft.amount),
            bold: true,
          ),
          if (pending && (draft.reason?.trim().isNotEmpty ?? false)) ...[
            const SizedBox(height: 8),
            Text(
              draft.reason!.trim(),
              style: const TextStyle(
                fontSize: 11.5,
                height: 1.4,
                color: AppColors.muted,
              ),
            ),
          ],
          if (pending) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 42,
                    child: OutlinedButton(
                      onPressed: busy ? null : onCancel,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.body,
                        backgroundColor: AppColors.card,
                        side: const BorderSide(
                          color: AppColors.fieldBorder,
                          width: 1.3,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                        padding: EdgeInsets.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        textStyle: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      child: cancelling
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.0,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  AppColors.body,
                                ),
                              ),
                            )
                          : const Text('Batal'),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 42,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(15),
                        gradient: AppColors.buttonDeepGradient,
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x33C2410C),
                            blurRadius: 10,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(15),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: busy ? null : onSave,
                          child: Center(
                            child: saving
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        Colors.white,
                                      ),
                                    ),
                                  )
                                : const Text(
                                    'Simpan',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 10),
            Text(
              status == ChatDraftStatus.saved
                  ? 'Transaksi tersimpan dan saldo sudah diperbarui.'
                  : 'Tidak ada data yang diubah.',
              style: const TextStyle(
                fontSize: 12,
                height: 1.4,
                color: AppColors.body,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DraftRow extends StatelessWidget {
  const _DraftRow({
    required this.label,
    required this.value,
    this.bold = false,
  });

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 74,
            child: Text(
              label,
              style: const TextStyle(fontSize: 12.5, color: AppColors.body),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: bold ? 14 : 12.5,
                fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.saved});

  final bool saved;

  @override
  Widget build(BuildContext context) {
    final fg = saved ? const Color(0xFF1F7A4D) : AppColors.dangerDeep;
    final bg = saved ? const Color(0xFFE3F4EA) : AppColors.dangerSoft;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            saved ? Icons.check_circle_rounded : Icons.cancel_rounded,
            size: 13,
            color: fg,
          ),
          const SizedBox(width: 4),
          Text(
            saved ? 'Tersimpan' : 'Dibatalkan',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.thinking,
    required this.canSend,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool thinking;
  final bool canSend;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(top: BorderSide(color: AppColors.fieldBorder)),
        boxShadow: [
          BoxShadow(
            color: Color(0x0F8A4B16),
            blurRadius: 18,
            offset: Offset(0, -6),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => onSend(),
              style: const TextStyle(
                fontSize: 14,
                height: 1.4,
                color: AppColors.ink,
              ),
              decoration: InputDecoration(
                hintText: thinking
                    ? 'Asisten sedang menjawab…'
                    : 'Tulis pertanyaan atau transaksi…',
                hintStyle: const TextStyle(
                  fontSize: 14,
                  color: AppColors.hint,
                ),
                filled: true,
                fillColor: AppColors.card,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 13,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: const BorderSide(color: AppColors.fieldBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: const BorderSide(
                    color: AppColors.primary,
                    width: 1.4,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          _SendButton(enabled: canSend, loading: thinking, onTap: onSend),
        ],
      ),
    );
  }
}

class _SendButton extends StatelessWidget {
  const _SendButton({
    required this.enabled,
    required this.loading,
    required this.onTap,
  });

  final bool enabled;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final active = enabled || loading;
    return Tooltip(
      message: 'Kirim',
      child: Semantics(
        button: true,
        enabled: enabled,
        child: GestureDetector(
          onTap: enabled ? onTap : null,
          behavior: HitTestBehavior.opaque,
          child: Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: active ? AppColors.buttonDeepGradient : null,
              color: active ? null : AppColors.softFill,
              boxShadow: active
                  ? const [
                      BoxShadow(
                        color: Color(0x33C2410C),
                        blurRadius: 10,
                        offset: Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: loading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                  )
                : Icon(
                    Icons.arrow_upward_rounded,
                    size: 22,
                    color: enabled ? Colors.white : AppColors.muted,
                  ),
          ),
        ),
      ),
    );
  }
}
