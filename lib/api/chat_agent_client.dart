import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../data/income_repository.dart';
import '../data/session.dart';
import '../data/transaction_repository.dart';
import '../models/chat_message.dart';
import '../models/income_entry.dart';
import '../models/transaction.dart';
import '../services/chat_backend.dart';
import 'api_client.dart';
import 'json_utils.dart';

final RegExp _rupiahNoSpace = RegExp(r'Rp(?=\d)');

/// Menyamakan format rupiah layanan agen ("Rp450.000") dengan gaya aplikasi
/// ("Rp 450.000"). Teks negatif seperti "-Rp28.000" ikut dinormalkan.
String normalizeRupiahText(String text) =>
    text.replaceAll(_rupiahNoSpace, 'Rp ');

/// Klien HTTP untuk layanan agen mandiri FinFamily (`finfamily-agent`).
///
/// Endpoint yang dipakai:
/// - `POST /api/agent/chat` untuk bertanya / meminta mencatat transaksi,
/// - `POST /api/approvals/{id}/decision` untuk tombol/ketikan Simpan & Batal.
///
/// Setelah draf disimpan, record dari layanan agen dimasukkan ke repository
/// lokal (Beranda/Riwayat) tanpa mengirim ulang ke backend NestJS.
class ChatAgentClient implements ChatBackend {
  ChatAgentClient({
    http.Client? httpClient,
    String? baseUrl,
    this.timeout = const Duration(seconds: 45),
  }) : _http = httpClient ?? http.Client(),
       baseUrl = _normalizeBaseUrl(baseUrl ?? defaultBaseUrl());

  final http.Client _http;
  final String baseUrl;
  final Duration timeout;

  /// Alamat layanan agen. Atur lewat `--dart-define=AGENT_API_BASE_URL=...`;
  /// bawaan: emulator Android `http://10.0.2.2:8000`, lainnya
  /// `http://localhost:8000`.
  static String defaultBaseUrl() {
    const fromEnv = String.fromEnvironment('AGENT_API_BASE_URL');
    if (fromEnv.trim().isNotEmpty) {
      return _normalizeBaseUrl(fromEnv.trim());
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8000';
    }
    return 'http://localhost:8000';
  }

  static String _normalizeBaseUrl(String value) =>
      value.replaceAll(RegExp(r'/+$'), '');

  @override
  Duration get thinkingDelay => Duration.zero;

  @override
  Future<ChatTurnResult> send({
    required String userEmail,
    required String message,
    String? threadId,
  }) async {
    final json = await _postJson('/api/agent/chat', {
      'user_email': userEmail,
      'message': message,
      if (threadId != null && threadId.isNotEmpty) 'thread_id': threadId,
    });
    final status = switch (asString(json['status'])) {
      'waiting_approval' => ChatTurnStatus.waitingApproval,
      'quota_exceeded' => ChatTurnStatus.quotaExceeded,
      'error' => ChatTurnStatus.error,
      _ => ChatTurnStatus.completed,
    };
    final rawAnswer = asString(json['answer']).trim();
    final threadIdOut = asString(json['thread_id']).trim();
    return ChatTurnResult(
      status: status,
      answer: rawAnswer.isEmpty
          ? 'Maaf, asisten belum bisa menjawab. Coba lagi sebentar ya.'
          : normalizeRupiahText(rawAnswer),
      threadId: threadIdOut.isEmpty ? null : threadIdOut,
      card: _parseCard(json['card']),
      draft: _parseDraft(json['draft']),
      quota: _parseQuota(json['quota']),
    );
  }

  @override
  Future<ChatDecisionResult> decide({
    required String userEmail,
    required ChatDraft draft,
    required bool approved,
  }) async {
    final approvalId = draft.approvalId?.trim() ?? '';
    if (approvalId.isEmpty) {
      throw const ApiException(
        'Draf transaksi ini tidak memiliki ID persetujuan di layanan asisten.',
      );
    }
    final json = await _postJson(
      '/api/approvals/${Uri.encodeComponent(approvalId)}/decision',
      {'user_email': userEmail, 'approved': approved, 'note': ''},
    );
    final approvedOut = asString(json['status']) == 'approved';
    final record = json['record'];
    if (approvedOut && record is Map) {
      _cacheRecord(Map<String, dynamic>.from(record));
    }
    final rawAnswer = asString(json['answer']).trim();
    return ChatDecisionResult(
      approved: approvedOut,
      answer: normalizeRupiahText(rawAnswer),
      card: _parseCard(json['card']),
      draft: _parseDraft(json['draft']),
    );
  }

  // ---------------------------------------------------------------------------
  // HTTP
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>> _postJson(
    String path,
    Map<String, dynamic> body,
  ) async {
    final uri = Uri.parse('$baseUrl$path');
    http.Response response;
    try {
      response = await _http
          .post(
            uri,
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const ApiException(
        'Asisten FinFamily terlalu lama merespons. Coba lagi beberapa saat lagi ya.',
      );
    } catch (_) {
      throw const ApiException(
        'Tidak dapat terhubung ke layanan Asisten FinFamily. Pastikan layanan asisten sudah berjalan, lalu coba lagi ya.',
      );
    }

    final decoded = _decodeBody(response.body);
    final status = response.statusCode;
    if (status >= 200 && status < 300) {
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      throw const ApiException('Respons layanan Asisten FinFamily tidak valid.');
    }
    throw ApiException(_errorMessage(decoded, status), statusCode: status);
  }

  static dynamic _decodeBody(String body) {
    if (body.trim().isEmpty) return null;
    try {
      return jsonDecode(body);
    } catch (_) {
      return body;
    }
  }

  static String _errorMessage(dynamic decoded, int statusCode) {
    if (decoded is Map) {
      final detail = decoded['detail'];
      if (detail is Map) {
        final message = asString(detail['message']).trim();
        if (message.isNotEmpty) return message;
        final code = asString(detail['code']).trim();
        if (code.isNotEmpty) return code;
      }
      if (detail is String && detail.trim().isNotEmpty) return detail.trim();
      if (detail is List && detail.isNotEmpty) {
        final first = detail.first;
        if (first is Map && asString(first['msg']).trim().isNotEmpty) {
          return asString(first['msg']).trim();
        }
      }
      final message = asString(decoded['message']).trim();
      if (message.isNotEmpty) return message;
    }
    if (decoded is String &&
        decoded.trim().isNotEmpty &&
        !decoded.trimLeft().startsWith('<')) {
      return decoded.trim();
    }
    return 'Terjadi kesalahan pada layanan asisten (HTTP $statusCode).';
  }

  // ---------------------------------------------------------------------------
  // Pemetaan JSON -> model chat
  // ---------------------------------------------------------------------------

  static ChatDataCard? _parseCard(dynamic raw) {
    if (raw is! Map) return null;
    final title = asString(raw['title']).trim();
    if (title.isEmpty) return null;
    final rows = <ChatDataRow>[
      for (final item in asList(raw['rows']))
        if (item is Map)
          ChatDataRow(
            asString(item['label']),
            normalizeRupiahText(asString(item['value'])),
          ),
    ];
    final rawFootnote = raw['footnote'];
    final footnote = rawFootnote is String && rawFootnote.trim().isNotEmpty
        ? rawFootnote.trim()
        : null;
    return ChatDataCard(
      title: title,
      value: normalizeRupiahText(asString(raw['value'])),
      rows: rows,
      footnote: footnote,
    );
  }

  static ChatDraft? _parseDraft(dynamic raw) {
    if (raw is! Map) return null;
    final name = asString(raw['name']).trim();
    final amount = asInt(raw['amount']);
    if (name.isEmpty || amount <= 0) return null;
    final status = switch (asString(raw['status'])) {
      'saved' || 'approved' => ChatDraftStatus.saved,
      'cancelled' || 'canceled' || 'rejected' => ChatDraftStatus.cancelled,
      _ => ChatDraftStatus.pending,
    };
    final approvalId = asString(raw['approval_id']).trim();
    final reason = asString(raw['reason']).trim();
    final scope = asString(raw['scope']).trim();
    final source = asString(raw['source']).trim();
    return ChatDraft(
      isIncome: raw['is_income'] == true,
      name: name,
      amount: amount,
      kategori: _parseKategori(raw['kategori']),
      status: status,
      approvalId: approvalId.isEmpty ? null : approvalId,
      reason: reason.isEmpty ? null : normalizeRupiahText(reason),
      scope: scope.isEmpty ? null : scope,
      source: source.isEmpty ? null : source,
    );
  }

  static ChatQuota? _parseQuota(dynamic raw) {
    if (raw is! Map) return null;
    final limit = asInt(raw['limit']);
    if (limit <= 0) return null;
    final remaining = asInt(raw['remaining']).clamp(0, limit).toInt();
    final used = raw['used'] == null
        ? limit - remaining
        : asInt(raw['used']).clamp(0, limit).toInt();
    return ChatQuota(limit: limit, remaining: remaining, used: used);
  }

  static Kategori _parseKategori(dynamic raw) =>
      switch (asString(raw).toLowerCase()) {
        'primer' => Kategori.primer,
        'tersier' => Kategori.tersier,
        _ => Kategori.sekunder,
      };

  static IncomeSource _parseIncomeSource(dynamic raw) =>
      switch (asString(raw).toLowerCase()) {
        'gaji' => IncomeSource.gaji,
        'bonus' => IncomeSource.bonus,
        'beasiswa' => IncomeSource.beasiswa,
        'freelance' => IncomeSource.freelance,
        _ => IncomeSource.lainnya,
      };

  // ---------------------------------------------------------------------------
  // Sinkronisasi cache lokal setelah draf disimpan
  // ---------------------------------------------------------------------------

  void _cacheRecord(Map<String, dynamic> record) {
    final id = asString(record['id']).trim();
    if (id.isEmpty) return;
    final sessionSpace = Session.spaceId;
    final recordSpace = asString(record['space_id']).trim();
    final space = sessionSpace.isNotEmpty ? sessionSpace : recordSpace;
    if (space.isEmpty) return;
    final date = parseDateOnly(record['date']);
    final kind = asString(record['kind']);

    if (kind == 'pemasukan' || record.containsKey('source')) {
      if (IncomeRepository.instance.has(space, id)) return;
      IncomeRepository.instance.add(
        space,
        IncomeEntry(
          id: id,
          amount: asInt(record['amount']),
          source: _parseIncomeSource(record['source']),
          date: date,
          note: asString(record['name']).trim(),
          spendingAllocation: asInt(
            record['spending_allocation'],
            fallback: asInt(record['amount']),
          ),
        ),
      );
      return;
    }

    if (TransactionRepository.instance.has(space, id)) return;
    final memberEmail = asString(record['member_email']).trim();
    TransactionRepository.instance.add(
      space,
      Transaction(
        id: id,
        name: asString(record['name']).trim(),
        amount: asInt(record['amount']),
        kategori: _parseKategori(record['kategori']),
        date: date,
        note: 'Dicatat lewat Asisten FinFamily',
        authorEmail: memberEmail.isNotEmpty ? memberEmail : Session.email,
        isPersonal: record['is_personal'] == true,
      ),
    );
  }
}
