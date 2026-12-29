import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:finfamily/api/api_client.dart';
import 'package:finfamily/api/chat_agent_client.dart';
import 'package:finfamily/data/auth_repository.dart';
import 'package:finfamily/data/family_repository.dart';
import 'package:finfamily/data/feedback_repository.dart';
import 'package:finfamily/data/finance_repository.dart';
import 'package:finfamily/data/income_repository.dart';
import 'package:finfamily/data/notification_repository.dart';
import 'package:finfamily/data/plan_repository.dart';
import 'package:finfamily/data/transaction_repository.dart';
import 'package:finfamily/models/chat_message.dart';
import 'package:finfamily/models/income_entry.dart';
import 'package:finfamily/models/transaction.dart';
import 'package:finfamily/screens/chat_screen.dart';
import 'package:finfamily/services/chat_backend.dart';

const _ilyas = 'ilyas@example.com';
const _andi = 'gusti@gmail.com';
const _baseUrl = 'http://agent.test:8000';

http.Response _json(Object body, {int status = 200}) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Map<String, dynamic> _card({
  String title = 'Sisa Uang Bebas Belanja',
  String value = 'Rp450.000',
  List<Map<String, String>>? rows,
  String? footnote = 'Desember 2026',
}) => {
  'title': title,
  'value': value,
  'rows':
      rows ??
      [
        {'label': 'Batas belanja', 'value': 'Rp1.500.000'},
        {'label': 'Terpakai', 'value': 'Rp1.050.000'},
        {'label': 'Pemasukan tambahan', 'value': 'Rp0'},
      ],
  'footnote': footnote,
};

Map<String, dynamic> _draft({
  String approvalId = 'APR-KOPI',
  bool isIncome = false,
  String name = 'Beli kopi',
  int amount = 28000,
  String kategori = 'sekunder',
  String status = 'pending',
  String? source,
}) => {
  'approval_id': approvalId,
  'is_income': isIncome,
  'name': name,
  'amount': amount,
  'kategori': isIncome ? null : kategori,
  'kategori_label': isIncome
      ? null
      : kategori[0].toUpperCase() + kategori.substring(1),
  'source': source,
  'source_label': source == null
      ? null
      : source[0].toUpperCase() + source.substring(1),
  'status': status,
  'summary': 'Catat $name',
  'reason': isIncome
      ? 'Wajib dikonfirmasi pengguna sebelum disimpan. Menambah batas belanja Rp100.000.'
      : 'Wajib dikonfirmasi pengguna sebelum disimpan. Mengurangi sisa uang bebas belanja (Sekunder) dari Rp450.000 menjadi Rp422.000.',
  'scope': 'keluarga',
  'date': '2026-12-29',
};

Map<String, dynamic> _chatResponse({
  String threadId = 'THR-TEST-1',
  String status = 'completed',
  String answer = 'Sisa uang bebas belanja bulan ini Rp450.000.',
  Map<String, dynamic>? card,
  Map<String, dynamic>? draft,
  int remaining = 19,
  int used = 1,
  int limit = 20,
}) => {
  'thread_id': threadId,
  'status': status,
  'answer': answer,
  'card': card,
  'draft': draft,
  'approval_id': draft?['approval_id'],
  'quota': {'limit': limit, 'remaining': remaining, 'used': used},
  'trace': <String, dynamic>{},
};

Map<String, dynamic> _decisionResponse({
  required String approvalId,
  required bool approved,
  required Map<String, dynamic> draft,
  Map<String, dynamic>? card,
  Map<String, dynamic>? record,
  required String answer,
  bool idempotent = false,
}) => {
  'approval_id': approvalId,
  'status': approved ? 'approved' : 'rejected',
  'idempotent': idempotent,
  'answer': answer,
  'card': card,
  'draft': draft,
  'record': record,
};

Future<void> _pumpChat(WidgetTester tester, ChatAgentClient client) async {
  tester.view.physicalSize = const Size(1080, 3200);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: ChatScreen(backend: client)));
  await tester.pumpAndSettle();
}

Future<void> _send(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField).last, text);
  await tester.pump();
  await tester.tap(find.byTooltip('Kirim'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    AuthRepository.instance.reset();
    FinanceRepository.instance.reset();
    TransactionRepository.instance.reset();
    FamilyRepository.instance.reset();
    IncomeRepository.instance.reset();
    PlanRepository.instance.reset();
    FeedbackRepository.instance.reset();
    NotificationRepository.instance.reset();
    await AuthRepository.instance.login(_ilyas, 'Keluarga123');
  });

  group('ChatAgentClient', () {
    test('mengirim chat ke /api/agent/chat dan memetakan kartu, draf, kuota',
        () async {
      final requests = <http.Request>[];
      final client = ChatAgentClient(
        baseUrl: '$_baseUrl/',
        httpClient: MockClient((request) async {
          requests.add(request);
          return _json(
            _chatResponse(
              threadId: 'THR-ABC',
              status: 'waiting_approval',
              answer:
                  "Aku siap mencatat pengeluaran 'Beli kopi' Rp28.000 "
                  '(Sekunder). Periksa drafnya, lalu tekan Simpan atau Batal ya.',
              card: _card(
                title: 'Sisa Setelah Draf Disimpan',
                value: 'Rp422.000',
                rows: [
                  {'label': 'Sisa saat ini', 'value': 'Rp450.000'},
                  {'label': 'Draf ini', 'value': '-Rp28.000'},
                ],
              ),
              draft: _draft(),
            ),
          );
        }),
      );

      expect(client.baseUrl, _baseUrl);
      final result = await client.send(
        userEmail: _ilyas,
        message: 'catat beli kopi 28 ribu',
      );

      expect(requests, hasLength(1));
      final request = requests.single;
      expect(request.method, 'POST');
      expect(request.url.toString(), '$_baseUrl/api/agent/chat');
      expect(request.headers['content-type'], startsWith('application/json'));
      expect(jsonDecode(request.body), {
        'user_email': _ilyas,
        'message': 'catat beli kopi 28 ribu',
      });

      expect(result.threadId, 'THR-ABC');
      expect(result.status, ChatTurnStatus.waitingApproval);
      expect(result.answer, contains('Rp 28.000'));
      expect(result.card!.title, 'Sisa Setelah Draf Disimpan');
      expect(result.card!.value, 'Rp 422.000');
      expect(result.card!.rows.map((row) => row.value).toList(), [
        'Rp 450.000',
        '-Rp 28.000',
      ]);
      expect(result.card!.footnote, 'Desember 2026');

      final draft = result.draft!;
      expect(draft.approvalId, 'APR-KOPI');
      expect(draft.isIncome, isFalse);
      expect(draft.name, 'Beli kopi');
      expect(draft.amount, 28000);
      expect(draft.kategori, Kategori.sekunder);
      expect(draft.status, ChatDraftStatus.pending);
      expect(draft.scope, 'keluarga');
      expect(
        draft.reason,
        'Wajib dikonfirmasi pengguna sebelum disimpan. Mengurangi sisa '
        'uang bebas belanja (Sekunder) dari Rp 450.000 menjadi Rp 422.000.',
      );

      expect(result.quota!.limit, 20);
      expect(result.quota!.remaining, 19);
      expect(result.quota!.used, 1);
    });

    test('meneruskan thread_id pada pesan berikutnya', () async {
      Map<String, dynamic>? sent;
      final client = ChatAgentClient(
        baseUrl: _baseUrl,
        httpClient: MockClient((request) async {
          sent = jsonDecode(request.body) as Map<String, dynamic>;
          return _json(_chatResponse());
        }),
      );

      await client.send(
        userEmail: _ilyas,
        message: 'halo',
        threadId: 'THR-ABC',
      );
      expect(sent, {
        'user_email': _ilyas,
        'message': 'halo',
        'thread_id': 'THR-ABC',
      });
    });

    test('keputusan simpan memanggil endpoint approval dan mengisi repository',
        () async {
      final requests = <http.Request>[];
      final client = ChatAgentClient(
        baseUrl: _baseUrl,
        httpClient: MockClient((request) async {
          requests.add(request);
          return _json(
            _decisionResponse(
              approvalId: 'APR-KOPI',
              approved: true,
              answer:
                  'Siap, pengeluaran "Beli kopi" sudah kucatat. '
                  'Sisa uang bebas belanja sekarang Rp422.000.',
              card: _card(value: 'Rp422.000'),
              draft: _draft(status: 'saved'),
              record: {
                'id': 'trx-agent-1',
                'space_id': _ilyas,
                'member_email': _ilyas,
                'name': 'Beli kopi',
                'amount': 28000,
                'kategori': 'sekunder',
                'is_personal': false,
                'date': '2026-12-29',
                'kind': 'pengeluaran',
              },
            ),
          );
        }),
      );
      final draft = const ChatDraft(
        isIncome: false,
        name: 'Beli kopi',
        amount: 28000,
        approvalId: 'APR-KOPI',
      );

      final result = await client.decide(
        userEmail: _ilyas,
        draft: draft,
        approved: true,
      );

      final request = requests.single;
      expect(request.method, 'POST');
      expect(
        request.url.toString(),
        '$_baseUrl/api/approvals/APR-KOPI/decision',
      );
      expect(jsonDecode(request.body), {
        'user_email': _ilyas,
        'approved': true,
        'note': '',
      });
      expect(result.approved, isTrue);
      expect(
        result.answer,
        'Siap, pengeluaran "Beli kopi" sudah kucatat. '
        'Sisa uang bebas belanja sekarang Rp 422.000.',
      );
      expect(result.card!.value, 'Rp 422.000');
      expect(result.draft!.status, ChatDraftStatus.saved);

      final saved = TransactionRepository.instance
          .all(_ilyas)
          .where((t) => t.id == 'trx-agent-1')
          .toList();
      expect(saved, hasLength(1));
      expect(saved.single.name, 'Beli kopi');
      expect(saved.single.amount, 28000);
      expect(saved.single.kategori, Kategori.sekunder);
      expect(saved.single.note, 'Dicatat lewat Asisten FinFamily');
      expect(saved.single.isPersonal, isFalse);
      expect(saved.single.authorEmail, _ilyas);
      expect(saved.single.date, DateTime(2026, 12, 29));

      // Idempoten: respons ulang dengan record yang sama tidak menggandakan.
      await client.decide(userEmail: _ilyas, draft: draft, approved: true);
      expect(
        TransactionRepository.instance
            .all(_ilyas)
            .where((t) => t.id == 'trx-agent-1'),
        hasLength(1),
      );
    });

    test('record pemasukan disimpan ke IncomeRepository dengan porsi belanja',
        () async {
      final client = ChatAgentClient(
        baseUrl: _baseUrl,
        httpClient: MockClient((request) async {
          return _json(
            _decisionResponse(
              approvalId: 'APR-BONUS',
              approved: true,
              answer:
                  'Siap, pemasukan "Bonus" sudah dicatat dan langsung '
                  'menambah saldo.',
              card: _card(value: 'Rp550.000'),
              draft: _draft(
                approvalId: 'APR-BONUS',
                isIncome: true,
                name: 'Bonus',
                amount: 100000,
                source: 'bonus',
                status: 'saved',
              ),
              record: {
                'id': 'inc-agent-1',
                'space_id': _ilyas,
                'member_email': _ilyas,
                'name': 'Bonus',
                'source': 'bonus',
                'amount': 100000,
                'spending_allocation': 100000,
                'date': '2026-12-29',
                'kind': 'pemasukan',
              },
            ),
          );
        }),
      );

      await client.decide(
        userEmail: _ilyas,
        draft: const ChatDraft(
          isIncome: true,
          name: 'Bonus',
          amount: 100000,
          approvalId: 'APR-BONUS',
        ),
        approved: true,
      );

      final entries = IncomeRepository.instance.all(_ilyas);
      expect(entries, hasLength(1));
      expect(entries.single.id, 'inc-agent-1');
      expect(entries.single.amount, 100000);
      expect(entries.single.spendingAllocation, 100000);
      expect(entries.single.source, IncomeSource.bonus);
      expect(entries.single.note, 'Bonus');
      expect(entries.single.date, DateTime(2026, 12, 29));
    });

    test('record pengeluaran pribadi Anak dicatat sebagai transaksi pribadi',
        () async {
      await AuthRepository.instance.login(_andi, 'Keluarga123');
      final client = ChatAgentClient(
        baseUrl: _baseUrl,
        httpClient: MockClient((request) async {
          return _json(
            _decisionResponse(
              approvalId: 'APR-BOBA',
              approved: true,
              answer:
                  'Siap, pengeluaran "Beli boba" sudah kucatat. '
                  'Sisa jatahmu sekarang Rp535.000.',
              card: _card(title: 'Sisa Jatah Bulan Ini', value: 'Rp535.000'),
              draft: _draft(
                approvalId: 'APR-BOBA',
                name: 'Beli boba',
                amount: 15000,
                status: 'saved',
              ),
              record: {
                'id': 'trx-anak-1',
                'space_id': _ilyas,
                'member_email': _andi,
                'name': 'Beli boba',
                'amount': 15000,
                'kategori': 'sekunder',
                'is_personal': true,
                'date': '2026-12-29',
                'kind': 'pengeluaran',
              },
            ),
          );
        }),
      );

      await client.decide(
        userEmail: _andi,
        draft: const ChatDraft(
          isIncome: false,
          name: 'Beli boba',
          amount: 15000,
          approvalId: 'APR-BOBA',
        ),
        approved: true,
      );

      final personal = TransactionRepository.instance
          .all(_ilyas, memberEmail: _andi)
          .where((t) => t.id == 'trx-anak-1')
          .toList();
      expect(personal, hasLength(1));
      expect(personal.single.amount, 15000);
      expect(personal.single.isPersonal, isTrue);
      expect(personal.single.authorEmail, _andi);
    });

    test('error layanan diterjemahkan menjadi ApiException yang jelas',
        () async {
      final client = ChatAgentClient(
        baseUrl: _baseUrl,
        httpClient: MockClient((request) async {
          if (request.url.path == '/api/agent/chat') {
            return _json({
              'detail': "Pengguna 'baru@example.com' tidak ditemukan.",
            }, status: 404);
          }
          return _json({
            'detail': {
              'code': 'ALREADY_DECIDED',
              'message':
                  'Draf sudah dibatalkan sebelumnya sehingga tidak dapat disimpan.',
            },
          }, status: 409);
        }),
      );

      await expectLater(
        client.send(userEmail: 'baru@example.com', message: 'halo'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 404)
              .having(
                (e) => e.message,
                'message',
                "Pengguna 'baru@example.com' tidak ditemukan.",
              ),
        ),
      );
      await expectLater(
        client.decide(
          userEmail: _ilyas,
          draft: const ChatDraft(
            isIncome: false,
            name: 'Beli kopi',
            amount: 28000,
            approvalId: 'APR-KOPI',
          ),
          approved: true,
        ),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 409)
              .having(
                (e) => e.message,
                'message',
                'Draf sudah dibatalkan sebelumnya sehingga tidak dapat disimpan.',
              ),
        ),
      );
    });

    test('kegagalan koneksi menjadi pesan ramah tanpa statusCode', () async {
      final client = ChatAgentClient(
        baseUrl: _baseUrl,
        httpClient: MockClient((request) async {
          throw http.ClientException('Connection refused');
        }),
      );

      await expectLater(
        client.send(userEmail: _ilyas, message: 'halo'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', isNull)
              .having(
                (e) => e.message,
                'message',
                contains('Tidak dapat terhubung ke layanan Asisten FinFamily'),
              ),
        ),
      );
    });
  });

  group('ChatScreen dengan layanan agen', () {
    testWidgets(
        'jawaban agen menampilkan kartu, kuota server, dan melanjutkan thread',
        (tester) async {
      final bodies = <Map<String, dynamic>>[];
      final client = ChatAgentClient(
        baseUrl: _baseUrl,
        httpClient: MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          bodies.add(body);
          if (bodies.length == 1) {
            return _json(_chatResponse(threadId: 'THR-1', card: _card()));
          }
          return _json(
            _chatResponse(
              threadId: 'THR-1',
              answer: 'Total pengeluaran keluarga bulan ini Rp3.450.000.',
              card: _card(
                title: 'Total Pengeluaran Bulan Ini',
                value: 'Rp3.450.000',
                rows: [
                  {'label': 'Kebutuhan (Primer)', 'value': 'Rp2.400.000'},
                  {
                    'label': 'Keinginan (Sekunder + Tersier)',
                    'value': 'Rp1.050.000',
                  },
                ],
              ),
              remaining: 18,
              used: 2,
            ),
          );
        }),
      );

      await _pumpChat(tester, client);
      expect(find.text('Online · sisa 20 pertanyaan'), findsOneWidget);

      await tester.tap(find.text('Sisa uang belanja?'));
      await tester.pumpAndSettle();

      expect(find.text('Online · sisa 19 pertanyaan'), findsOneWidget);
      expect(find.text('Sisa Uang Bebas Belanja'), findsOneWidget);
      expect(find.text('Rp 450.000'), findsOneWidget);
      expect(find.text('Rp 1.500.000'), findsOneWidget);
      expect(
        find.text('Sisa uang bebas belanja bulan ini Rp 450.000.'),
        findsOneWidget,
      );
      expect(bodies.first, {
        'user_email': _ilyas,
        'message': 'Sisa uang belanja?',
      });

      await _send(tester, 'Total pengeluaran bulan ini');

      expect(find.text('Online · sisa 18 pertanyaan'), findsOneWidget);
      expect(find.text('Total Pengeluaran Bulan Ini'), findsOneWidget);
      expect(find.text('Rp 3.450.000'), findsOneWidget);
      expect(bodies, hasLength(2));
      expect(bodies[1], {
        'user_email': _ilyas,
        'message': 'Total pengeluaran bulan ini',
        'thread_id': 'THR-1',
      });
    });

    testWidgets(
        'draf agen menunggu konfirmasi dan tombol Simpan memanggil endpoint keputusan',
        (tester) async {
      final requests = <http.Request>[];
      final client = ChatAgentClient(
        baseUrl: _baseUrl,
        httpClient: MockClient((request) async {
          requests.add(request);
          if (request.url.path == '/api/agent/chat') {
            return _json(
              _chatResponse(
                threadId: 'THR-2',
                status: 'waiting_approval',
                answer:
                    "Aku siap mencatat pengeluaran 'Beli kopi' Rp28.000 "
                    '(Sekunder). Periksa drafnya, lalu tekan Simpan atau Batal ya.',
                card: _card(
                  title: 'Sisa Setelah Draf Disimpan',
                  value: 'Rp422.000',
                  rows: [
                    {'label': 'Sisa saat ini', 'value': 'Rp450.000'},
                    {'label': 'Draf ini', 'value': '-Rp28.000'},
                  ],
                ),
                draft: _draft(),
                remaining: 19,
                used: 1,
              ),
            );
          }
          return _json(
            _decisionResponse(
              approvalId: 'APR-KOPI',
              approved: true,
              answer:
                  'Siap, pengeluaran "Beli kopi" sudah kucatat. '
                  'Sisa uang bebas belanja sekarang Rp422.000.',
              card: _card(value: 'Rp422.000'),
              draft: _draft(status: 'saved'),
              record: {
                'id': 'trx-widget-1',
                'space_id': _ilyas,
                'member_email': _ilyas,
                'name': 'Beli kopi',
                'amount': 28000,
                'kategori': 'sekunder',
                'is_personal': false,
                'date': '2026-12-29',
                'kind': 'pengeluaran',
              },
            ),
          );
        }),
      );

      await _pumpChat(tester, client);
      await _send(tester, 'catat beli kopi 28 ribu');

      expect(find.text('Konfirmasi pencatatan'), findsOneWidget);
      expect(find.text('Beli kopi'), findsOneWidget);
      expect(find.text('Sekunder'), findsOneWidget);
      expect(find.text('Rp 28.000'), findsOneWidget);
      expect(
        find.textContaining('Wajib dikonfirmasi pengguna'),
        findsOneWidget,
      );
      expect(find.text('Sisa Setelah Draf Disimpan'), findsOneWidget);
      expect(find.text('Rp 422.000'), findsOneWidget);
      expect(find.text('Simpan'), findsOneWidget);
      expect(find.text('Batal'), findsOneWidget);
      expect(find.text('Online · sisa 19 pertanyaan'), findsOneWidget);
      expect(
        TransactionRepository.instance
            .all(_ilyas)
            .where((t) => t.id == 'trx-widget-1'),
        isEmpty,
      );

      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();

      expect(requests, hasLength(2));
      expect(
        requests.last.url.toString(),
        '$_baseUrl/api/approvals/APR-KOPI/decision',
      );
      expect(jsonDecode(requests.last.body), {
        'user_email': _ilyas,
        'approved': true,
        'note': '',
      });
      expect(find.text('Tersimpan'), findsOneWidget);
      expect(find.text('Simpan'), findsNothing);
      expect(find.textContaining('sudah kucatat'), findsOneWidget);
      expect(find.text('Rp 422.000'), findsNWidgets(2));
      expect(find.text('Online · sisa 19 pertanyaan'), findsOneWidget);

      final saved = TransactionRepository.instance
          .all(_ilyas)
          .where((t) => t.id == 'trx-widget-1')
          .toList();
      expect(saved, hasLength(1));
      expect(saved.single.name, 'Beli kopi');
      expect(saved.single.amount, 28000);
      expect(saved.single.kategori, Kategori.sekunder);
      expect(saved.single.note, 'Dicatat lewat Asisten FinFamily');
    });

    testWidgets(
        'ketikan simpan dan batal memakai endpoint keputusan tanpa memakan kuota',
        (tester) async {
      final requests = <http.Request>[];
      final client = ChatAgentClient(
        baseUrl: _baseUrl,
        httpClient: MockClient((request) async {
          requests.add(request);
          final path = request.url.path;
          if (path == '/api/agent/chat') {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            if (body['message'] == 'catat beli boba 15 ribu') {
              return _json(
                _chatResponse(
                  threadId: 'THR-3',
                  status: 'waiting_approval',
                  answer:
                      "Aku siap mencatat pengeluaran 'Beli boba' Rp15.000 "
                      '(Sekunder). Periksa drafnya, lalu tekan Simpan atau Batal ya.',
                  draft: _draft(
                    approvalId: 'APR-BOBA',
                    name: 'Beli boba',
                    amount: 15000,
                  ),
                  remaining: 19,
                  used: 1,
                ),
              );
            }
            return _json(
              _chatResponse(
                threadId: 'THR-3',
                status: 'waiting_approval',
                answer:
                    "Aku siap mencatat pengeluaran 'Beli kopi' Rp28.000 "
                    '(Sekunder). Periksa drafnya, lalu tekan Simpan atau Batal ya.',
                draft: _draft(),
                remaining: 18,
                used: 2,
              ),
            );
          }
          if (path == '/api/approvals/APR-BOBA/decision') {
            return _json(
              _decisionResponse(
                approvalId: 'APR-BOBA',
                approved: false,
                answer:
                    'Baik, draf "Beli boba" dibatalkan dan tidak dicatat.',
                draft: _draft(
                  approvalId: 'APR-BOBA',
                  name: 'Beli boba',
                  amount: 15000,
                  status: 'cancelled',
                ),
              ),
            );
          }
          return _json(
            _decisionResponse(
              approvalId: 'APR-KOPI',
              approved: true,
              answer:
                  'Siap, pengeluaran "Beli kopi" sudah kucatat. '
                  'Sisa uang bebas belanja sekarang Rp422.000.',
              card: _card(value: 'Rp422.000'),
              draft: _draft(status: 'saved'),
              record: {
                'id': 'trx-typed-1',
                'space_id': _ilyas,
                'member_email': _ilyas,
                'name': 'Beli kopi',
                'amount': 28000,
                'kategori': 'sekunder',
                'is_personal': false,
                'date': '2026-12-29',
                'kind': 'pengeluaran',
              },
            ),
          );
        }),
      );

      await _pumpChat(tester, client);

      await _send(tester, 'catat beli boba 15 ribu');
      expect(find.text('Konfirmasi pencatatan'), findsOneWidget);
      expect(find.text('Online · sisa 19 pertanyaan'), findsOneWidget);

      await _send(tester, 'batal');
      expect(find.text('Dibatalkan'), findsOneWidget);
      expect(find.text('Tidak ada data yang diubah.'), findsOneWidget);
      expect(
        find.text('Baik, draf "Beli boba" dibatalkan dan tidak dicatat.'),
        findsOneWidget,
      );
      expect(find.text('Konfirmasi pencatatan'), findsOneWidget);
      expect(find.text('Batal'), findsNothing);
      expect(find.text('Online · sisa 19 pertanyaan'), findsOneWidget);
      expect(requests, hasLength(2));
      expect(
        requests.last.url.toString(),
        '$_baseUrl/api/approvals/APR-BOBA/decision',
      );
      expect(jsonDecode(requests.last.body), {
        'user_email': _ilyas,
        'approved': false,
        'note': '',
      });

      await _send(tester, 'catat beli kopi 28 ribu');
      expect(find.text('Konfirmasi pencatatan'), findsNWidgets(2));
      expect(find.text('Simpan'), findsOneWidget);
      expect(find.text('Online · sisa 18 pertanyaan'), findsOneWidget);
      expect(requests, hasLength(3));
      expect(jsonDecode(requests.last.body), {
        'user_email': _ilyas,
        'message': 'catat beli kopi 28 ribu',
        'thread_id': 'THR-3',
      });

      await _send(tester, 'simpan');
      expect(find.text('Tersimpan'), findsOneWidget);
      expect(find.text('Simpan'), findsNothing);
      expect(find.textContaining('sudah kucatat'), findsOneWidget);
      expect(find.text('Online · sisa 18 pertanyaan'), findsOneWidget);
      expect(requests, hasLength(4));
      expect(
        requests.last.url.toString(),
        '$_baseUrl/api/approvals/APR-KOPI/decision',
      );
      expect(jsonDecode(requests.last.body), {
        'user_email': _ilyas,
        'approved': true,
        'note': '',
      });
      final saved = TransactionRepository.instance
          .all(_ilyas)
          .where((t) => t.id == 'trx-typed-1')
          .toList();
      expect(saved, hasLength(1));
      expect(saved.single.name, 'Beli kopi');
    });

    testWidgets('draf baru membatalkan draf lama di layanan agen',
        (tester) async {
      final requests = <http.Request>[];
      final client = ChatAgentClient(
        baseUrl: _baseUrl,
        httpClient: MockClient((request) async {
          requests.add(request);
          if (request.url.path == '/api/agent/chat') {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            final isKopi = body['message'] == 'catat beli kopi 28 ribu';
            return _json(
              _chatResponse(
                threadId: 'THR-4',
                status: 'waiting_approval',
                answer: isKopi
                    ? "Aku siap mencatat pengeluaran 'Beli kopi' Rp28.000 (Sekunder). Periksa drafnya, lalu tekan Simpan atau Batal ya."
                    : "Aku siap mencatat pengeluaran 'Beli boba' Rp15.000 (Sekunder). Periksa drafnya, lalu tekan Simpan atau Batal ya.",
                draft: isKopi
                    ? _draft()
                    : _draft(
                        approvalId: 'APR-BOBA',
                        name: 'Beli boba',
                        amount: 15000,
                      ),
                remaining: isKopi ? 19 : 18,
                used: isKopi ? 1 : 2,
              ),
            );
          }
          return _json(
            _decisionResponse(
              approvalId: 'APR-KOPI',
              approved: false,
              answer: 'Baik, draf "Beli kopi" dibatalkan dan tidak dicatat.',
              draft: _draft(status: 'cancelled'),
            ),
          );
        }),
      );

      await _pumpChat(tester, client);
      await _send(tester, 'catat beli kopi 28 ribu');
      expect(find.text('Simpan'), findsOneWidget);

      await _send(tester, 'catat beli boba 15 ribu');
      expect(find.text('Konfirmasi pencatatan'), findsNWidgets(2));
      expect(find.text('Dibatalkan'), findsOneWidget);
      expect(find.text('Simpan'), findsOneWidget);
      expect(find.text('Beli boba'), findsWidgets);

      expect(requests, hasLength(3));
      expect(
        requests.last.url.toString(),
        '$_baseUrl/api/approvals/APR-KOPI/decision',
      );
      expect(jsonDecode(requests.last.body), {
        'user_email': _ilyas,
        'approved': false,
        'note': '',
      });
    });

    testWidgets('kuota habis dari layanan menampilkan banner dan menutup kolom ketik',
        (tester) async {
      final client = ChatAgentClient(
        baseUrl: _baseUrl,
        httpClient: MockClient((request) async {
          return _json(
            _chatResponse(
              threadId: 'THR-Q',
              status: 'quota_exceeded',
              answer:
                  'Kuota pertanyaan harianmu sudah habis (20 pertanyaan/hari). '
                  'Coba lagi besok ya.',
              remaining: 0,
              used: 20,
              limit: 20,
            ),
          );
        }),
      );

      await _pumpChat(tester, client);
      await tester.tap(find.text('Sisa uang belanja?'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Kuota pertanyaan harianmu sudah habis (20 pertanyaan/hari). '
          'Coba lagi besok ya.',
        ),
        findsOneWidget,
      );
      expect(find.text('Batas pertanyaan hari ini habis'), findsWidgets);
      expect(
        find.text('Kamu sudah bertanya 20 kali. Kembali lagi besok ya.'),
        findsOneWidget,
      );
      expect(find.byType(TextField), findsNothing);
      expect(find.byTooltip('Kirim'), findsNothing);
    });

    testWidgets('layanan tidak bisa dihubungi menampilkan pesan ramah dan kuota kembali',
        (tester) async {
      var calls = 0;
      final client = ChatAgentClient(
        baseUrl: _baseUrl,
        httpClient: MockClient((request) async {
          calls += 1;
          if (calls == 1) {
            throw http.ClientException('Connection refused');
          }
          return _json(
            _chatResponse(
              threadId: 'THR-R',
              answer: 'Halo! Ada yang bisa kubantu soal keuangan keluargamu?',
            ),
          );
        }),
      );

      await _pumpChat(tester, client);
      await tester.tap(find.text('Sisa uang belanja?'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Tidak dapat terhubung ke layanan Asisten FinFamily. '
          'Pastikan layanan asisten sudah berjalan, lalu coba lagi ya.',
        ),
        findsOneWidget,
      );
      expect(find.text('Online · sisa 20 pertanyaan'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);

      await _send(tester, 'halo');
      expect(
        find.text('Halo! Ada yang bisa kubantu soal keuangan keluargamu?'),
        findsOneWidget,
      );
      expect(find.text('Online · sisa 19 pertanyaan'), findsOneWidget);
    });

    testWidgets('akun yang belum terdaftar di layanan agen mendapat pesan jelas',
        (tester) async {
      final client = ChatAgentClient(
        baseUrl: _baseUrl,
        httpClient: MockClient((request) async {
          return _json({
            'detail': "Pengguna 'ilyas@example.com' tidak ditemukan.",
          }, status: 404);
        }),
      );

      await _pumpChat(tester, client);
      await tester.tap(find.text('Sisa uang belanja?'));
      await tester.pumpAndSettle();

      expect(
        find.text('Maaf, akun ini belum terdaftar di layanan Asisten FinFamily.'),
        findsOneWidget,
      );
      expect(find.text('Online · sisa 20 pertanyaan'), findsOneWidget);
    });

    testWidgets('percakapan baru mereset thread_id', (tester) async {
      final bodies = <Map<String, dynamic>>[];
      final client = ChatAgentClient(
        baseUrl: _baseUrl,
        httpClient: MockClient((request) async {
          bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
          return _json(_chatResponse(threadId: 'THR-5'));
        }),
      );

      await _pumpChat(tester, client);
      await tester.tap(find.text('Sisa uang belanja?'));
      await tester.pumpAndSettle();
      expect(bodies.last.containsKey('thread_id'), isFalse);

      await tester.tap(find.byTooltip('Percakapan baru'));
      await tester.pumpAndSettle();
      expect(find.text('Mulai percakapan baru?'), findsOneWidget);
      await tester.tap(find.text('Mulai baru'));
      await tester.pumpAndSettle();
      expect(find.text('Halo, Ilyas! 👋'), findsOneWidget);

      await tester.tap(find.text('Sisa uang belanja?'));
      await tester.pumpAndSettle();
      expect(bodies, hasLength(2));
      expect(bodies.last.containsKey('thread_id'), isFalse);
    });
  });
}
