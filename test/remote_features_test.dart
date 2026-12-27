import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:finfamily/api/api_client.dart';
import 'package:finfamily/data/app_sync.dart';
import 'package:finfamily/data/auth_repository.dart';
import 'package:finfamily/data/child_analysis_repository.dart';
import 'package:finfamily/data/feedback_repository.dart';
import 'package:finfamily/data/notification_repository.dart';
import 'package:finfamily/data/receipt_repository.dart';
import 'package:finfamily/data/transaction_repository.dart';
import 'package:finfamily/models/receipt_item.dart';
import 'package:finfamily/models/transaction.dart';
import 'package:finfamily/screens/main_shell.dart';

const _ilyas = 'ilyas@example.com';
const _andi = 'andi@example.com';

Map<String, dynamic> _envelope(
  dynamic data, {
  int statusCode = 200,
  String? message,
}) => {
  'success': statusCode >= 200 && statusCode < 300,
  'message': message ?? (statusCode >= 200 && statusCode < 300 ? 'OK' : 'Error'),
  'statusCode': statusCode,
  'data': data,
};

http.Response _json(dynamic body, {int statusCode = 200}) => http.Response(
  jsonEncode(body),
  statusCode,
  headers: const {'content-type': 'application/json'},
);

Map<String, dynamic> _txJson(
  String id,
  String name,
  int amount,
  String kategori, {
  String authorEmail = _ilyas,
  bool isPersonal = false,
}) => {
  'id': id,
  'familyId': 'family-1',
  'name': name,
  'amount': amount,
  'kategori': kategori,
  'kategoriLabel': kategori,
  'date': '2026-12-26',
  'note': 'Dari scan struk',
  'authorId': 'user-1',
  'authorEmail': authorEmail,
  'authorName': 'Ilyas',
  'isPersonal': isPersonal,
  'createdAt': '2026-12-26T00:00:00.000Z',
  'updatedAt': '2026-12-26T00:00:00.000Z',
};

Map<String, dynamic> _demoScanData() => {
  'source': 'demo',
  'items': [
    {'name': 'Beras 5 kg', 'price': 68000, 'kategori': 'primer', 'kategoriLabel': 'Primer'},
    {'name': 'Telur 1 kg', 'price': 30000, 'kategori': 'primer', 'kategoriLabel': 'Primer'},
    {'name': 'Keripik kentang', 'price': 15000, 'kategori': 'sekunder', 'kategoriLabel': 'Sekunder'},
    {'name': 'Es krim', 'price': 12000, 'kategori': 'sekunder', 'kategoriLabel': 'Sekunder'},
  ],
  'total': 125000,
  'itemCount': 4,
};

Map<String, dynamic> _saveData({
  required String key,
  bool duplicate = false,
}) {
  final transactions = [
    _txJson('tx-1', 'Beras 5 kg', 68000, 'primer'),
    _txJson('tx-2', 'Telur 1 kg', 30000, 'primer'),
    _txJson('tx-3', 'Keripik kentang', 15000, 'sekunder'),
    _txJson('tx-4', 'Es krim', 12000, 'sekunder'),
  ];
  return {
    'saveId': 'save-1',
    'idempotencyKey': key,
    'duplicate': duplicate,
    'itemCount': 4,
    'total': 125000,
    'transactions': transactions,
    'transactionIds': [for (final tx in transactions) tx['id']],
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<http.Request> requests;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AuthRepository.instance.reset();
    TransactionRepository.instance.reset();
    FeedbackRepository.instance.reset();
    NotificationRepository.instance.reset();
    requests = <http.Request>[];
    ReceiptRepository.instance.photoPicker = pickReceiptPhotoWithCamera;
    ReceiptRepository.instance.galleryPhotoPicker = pickReceiptPhotoWithGallery;
  });

  tearDown(() {
    ApiClient.instance.configure(fixtureModeOverride: true);
    ApiClient.instance.setTokenSync(null);
    ReceiptRepository.instance.photoPicker = pickReceiptPhotoWithCamera;
    ReceiptRepository.instance.galleryPhotoPicker = pickReceiptPhotoWithGallery;
    FeedbackRepository.instance.reset();
    NotificationRepository.instance.reset();
    TransactionRepository.instance.reset();
    AuthRepository.instance.reset();
  });

  void useRemote(MockClient client) {
    ApiClient.instance.setTokenSync('test-token');
    ApiClient.instance.configure(
      client: client,
      baseUrlOverride: 'http://test.local/api/v1',
      fixtureModeOverride: false,
    );
  }

  group('Pantau Anak remote', () {
    test('monitorChild memanggil endpoint pemantauan dan mengurai hasilnya', () async {
      useRemote(MockClient((request) async {
        requests.add(request);
        return _json(
          _envelope({
            'month': '2026-12',
            'member': {
              'name': 'Andi',
              'email': _andi,
              'role': 'anak',
              'allowance': 1000000,
            },
            'allowance': 1000000,
            'used': 450000,
            'remaining': 550000,
            'usage': 0.45,
            'totals': {
              'primer': 312000,
              'sekunder': 138000,
              'tersier': 0,
              'total': 450000,
              'needs': 312000,
              'wants': 138000,
            },
            'transactions': [
              _txJson('t1', 'Boba', 28000, 'sekunder', authorEmail: _andi, isPersonal: true),
              _txJson('t2', 'Buku kuliah', 85000, 'primer', authorEmail: _andi, isPersonal: true),
            ],
            'totalTransactions': 2,
          }),
        );
      }));

      final data = await ChildAnalysisRepository.instance.monitorChild(_andi);

      expect(requests, hasLength(1));
      expect(requests.single.method, 'GET');
      expect(requests.single.url.pathSegments, [
        'api', 'v1', 'analysis', 'children', 'andi@example.com', 'monitor',
      ]);
      expect(requests.single.headers['Authorization'], 'Bearer test-token');
      expect(data.month, '2026-12');
      expect(data.memberName, 'Andi');
      expect(data.allowance, 1000000);
      expect(data.used, 450000);
      expect(data.remaining, 550000);
      expect(data.totals.primer, 312000);
      expect(data.totals.wants, 138000);
      expect(data.transactions, hasLength(2));
      expect(data.transactions.first.name, 'Boba');
      expect(data.transactions.first.kategori, Kategori.sekunder);
      expect(data.transactions.first.isPersonal, isTrue);
      expect(data.totalTransactions, 2);
      expect(data.usage.used, 450000);
    });

    test('childSelf mengurai insight, total, transaksi teratas, dan mingguan', () async {
      useRemote(MockClient((request) async {
        requests.add(request);
        return _json(
          _envelope({
            'month': '2026-12',
            'member': {'name': 'Andi', 'email': _andi, 'role': 'anak'},
            'allowance': 1000000,
            'hasJatah': true,
            'totals': {
              'primer': 312000,
              'sekunder': 138000,
              'tersier': 0,
              'total': 450000,
              'needs': 312000,
              'wants': 138000,
            },
            'usage': 0.45,
            'insight': {
              'level': 'waspada',
              'share': 0.3067,
              'percent': 31,
              'message': 'Keinginanmu 31% dari pengeluaran. Masih wajar.',
            },
            'topTransactions': [
              _txJson('t1', 'Transport kampus', 312000, 'primer', authorEmail: _andi, isPersonal: true),
            ],
            'weekly': [
              {'week': 1, 'total': 250000},
              {'week': 2, 'total': 200000},
            ],
            'currentWeek': 2,
            'transactionCount': 4,
          }),
        );
      }));

      final data = await ChildAnalysisRepository.instance.childSelf();

      expect(requests.single.url.path, '/api/v1/analysis/child');
      expect(data.hasJatah, isTrue);
      expect(data.allowance, 1000000);
      expect(data.totals.total, 450000);
      expect(data.insight.level, 'waspada');
      expect(data.insight.percent, 31);
      expect(data.insight.message, contains('31%'));
      expect(data.topTransactions.single.name, 'Transport kampus');
      expect(data.weekly, [250000, 200000]);
      expect(data.currentWeek, 2);
      expect(data.transactionCount, 4);
    });

    test('childReport memanggil endpoint laporan dan meneruskan error backend', () async {
      var call = 0;
      useRemote(MockClient((request) async {
        requests.add(request);
        call++;
        if (call == 1) {
          return _json(
            _envelope({
              'month': '2026-12',
              'member': {'name': 'Andi', 'email': _andi},
              'allowance': 1000000,
              'hasJatah': true,
              'totals': const <String, dynamic>{},
              'insight': const <String, dynamic>{},
              'topTransactions': const <dynamic>[],
              'weekly': const <dynamic>[],
              'transactionCount': 0,
            }),
          );
        }
        return _json(
          _envelope(null, statusCode: 403, message: 'Hanya Kepala/Pasangan'),
          statusCode: 403,
        );
      }));

      final data = await ChildAnalysisRepository.instance.childReport(_andi);
      expect(requests.first.url.pathSegments, [
        'api', 'v1', 'analysis', 'child', 'andi@example.com',
      ]);
      expect(data.memberEmail, _andi);
      expect(data.totals.total, 0);

      await expectLater(
        ChildAnalysisRepository.instance.childReport(_andi),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 403)
              .having((e) => e.message, 'message', contains('Kepala/Pasangan')),
        ),
      );
    });
  });

  group('Umpan balik remote', () {
    test('submit memanggil POST /feedback dengan rating dan menyimpan sentimen server', () async {
      useRemote(MockClient((request) async {
        requests.add(request);
        return _json(
          _envelope({
            'id': 'fb-1',
            'authorEmail': _ilyas,
            'text': 'Aplikasinya membantu',
            'rating': 5,
            'sentiment': {'label': 'positif', 'score': 0.92},
            'createdAt': '2026-12-26T10:00:00.000Z',
          }),
        );
      }));

      final entry = await FeedbackRepository.instance.submit(
        text: 'Aplikasinya membantu',
        authorEmail: _ilyas,
        rating: 5,
      );

      expect(requests.single.method, 'POST');
      expect(requests.single.url.path, '/api/v1/feedback');
      expect(jsonDecode(requests.single.body), {
        'text': 'Aplikasinya membantu',
        'rating': 5,
      });
      expect(entry.id, 'fb-1');
      expect(entry.rating, 5);
      expect(entry.sentiment?.label.name, 'positif');
      expect(FeedbackRepository.instance.all, hasLength(1));
    });

    test('submit tanpa rating tidak mengirim field rating', () async {
      useRemote(MockClient((request) async {
        requests.add(request);
        return _json(
          _envelope({
            'id': 'fb-2',
            'authorEmail': _ilyas,
            'text': 'Saran saja',
            'rating': null,
            'sentiment': null,
            'createdAt': '2026-12-26T10:00:00.000Z',
          }),
        );
      }));

      final entry = await FeedbackRepository.instance.submit(
        text: 'Saran saja',
        authorEmail: _ilyas,
      );

      expect((jsonDecode(requests.single.body) as Map).containsKey('rating'), isFalse);
      expect(entry.rating, isNull);
      expect(entry.sentiment, isNull);
    });

    test('loadMine memuat riwayat dari GET /feedback/me', () async {
      useRemote(MockClient((request) async {
        requests.add(request);
        return _json(
          _envelope({
            'items': [
              {
                'id': 'fb-2',
                'authorEmail': _ilyas,
                'text': 'Terbaru',
                'rating': 4,
                'sentiment': {'label': 'netral', 'score': 0.1},
                'createdAt': '2026-12-26T11:00:00.000Z',
              },
              {
                'id': 'fb-1',
                'authorEmail': _ilyas,
                'text': 'Lebih lama',
                'rating': null,
                'sentiment': null,
                'createdAt': '2026-12-25T11:00:00.000Z',
              },
            ],
            'total': 2,
          }),
        );
      }));

      final items = await FeedbackRepository.instance.loadMine();

      expect(requests.single.url.path, '/api/v1/feedback/me');
      expect(items, hasLength(2));
      expect(items.first.id, 'fb-2');
      expect(items.first.rating, 4);
      expect(items.last.sentiment, isNull);
      expect(FeedbackRepository.instance.all.map((e) => e.id), ['fb-2', 'fb-1']);
    });

    test('submit meneruskan pesan error backend', () async {
      useRemote(MockClient((request) async {
        return _json(
          _envelope(null, statusCode: 400, message: 'Umpan balik wajib diisi'),
          statusCode: 400,
        );
      }));

      await expectLater(
        FeedbackRepository.instance.submit(text: '', authorEmail: _ilyas),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 400)
              .having((e) => e.message, 'message', 'Umpan balik wajib diisi'),
        ),
      );
    });
  });

  group('Notifikasi remote', () {
    Map<String, dynamic> itemJson(
      String id, {
      required bool read,
      String level = 'info',
      int? actionTab,
    }) => {
      'id': id,
      'title': 'Pengingat $id',
      'message': 'Pesan $id',
      'level': level,
      'actionTab': actionTab,
      'read': read,
      'readAt': read ? '2026-12-26T09:00:00.000Z' : null,
    };

    test('loadFromServer menyimpan daftar dan status baca dari GET /notifications', () async {
      useRemote(MockClient((request) async {
        requests.add(request);
        return _json(
          _envelope({
            'month': '2026-12',
            'items': [
              itemJson('n1', read: true, actionTab: 2),
              itemJson('n2', read: false, level: 'warning'),
              itemJson('n3', read: false, level: 'danger'),
            ],
            'unreadCount': 2,
            'total': 3,
          }),
        );
      }));
      final repo = NotificationRepository.instance;

      final items = await repo.loadFromServer(_ilyas);

      expect(requests.single.url.path, '/api/v1/notifications');
      expect(items, hasLength(3));
      expect(repo.cachedFor(_ilyas), hasLength(3));
      expect(repo.isRead(_ilyas, 'n1'), isTrue);
      expect(repo.isRead(_ilyas, 'n2'), isFalse);
      expect(repo.unreadCount(_ilyas, items), 2);
      expect(items.first.actionTab, 2);
      expect(items[1].level.name, 'warning');
      expect(items[2].level.name, 'danger');
    });

    test('markReadOnServer memanggil POST /notifications/:id/read', () async {
      useRemote(MockClient((request) async {
        requests.add(request);
        return _json(
          _envelope({'id': 'n/2', 'read': true, 'readAt': '2026-12-26T10:00:00.000Z'}),
        );
      }));
      final repo = NotificationRepository.instance;

      await repo.markReadOnServer(_ilyas, 'n/2');

      expect(requests.single.method, 'POST');
      expect(requests.single.url.pathSegments, [
        'api', 'v1', 'notifications', 'n/2', 'read',
      ]);
      expect(repo.isRead(_ilyas, 'n/2'), isTrue);
    });

    test('markAllReadOnServer mengirim ids dan menandai semua dibaca', () async {
      useRemote(MockClient((request) async {
        requests.add(request);
        return _json(_envelope({'month': '2026-12', 'marked': 2, 'unreadCount': 0}));
      }));
      final repo = NotificationRepository.instance;

      await repo.markAllReadOnServer(_ilyas, ['n1', 'n2']);

      expect(requests.single.method, 'POST');
      expect(requests.single.url.path, '/api/v1/notifications/read-all');
      expect(jsonDecode(requests.single.body), {
        'ids': ['n1', 'n2'],
      });
      expect(repo.isRead(_ilyas, 'n1'), isTrue);
      expect(repo.isRead(_ilyas, 'n2'), isTrue);
    });

    test('loadFromServer meneruskan error backend', () async {
      useRemote(MockClient((request) async {
        return _json(
          _envelope(null, statusCode: 403, message: 'Tidak diizinkan'),
          statusCode: 403,
        );
      }));

      await expectLater(
        NotificationRepository.instance.loadFromServer(_ilyas),
        throwsA(
          isA<ApiException>().having((e) => e.statusCode, 'statusCode', 403),
        ),
      );
    });
  });

  group('Scan struk remote', () {
    const items = [
      ReceiptItem(name: 'Beras 5 kg', price: 68000, kategori: Kategori.primer),
      ReceiptItem(name: 'Keripik kentang', price: 15000, kategori: Kategori.sekunder),
    ];

    test('scanDemo memanggil POST /receipts/scan dengan demo true', () async {
      useRemote(MockClient((request) async {
        requests.add(request);
        return _json(_envelope(_demoScanData()));
      }));

      final result = await ReceiptRepository.instance.scanDemo();

      expect(requests.single.method, 'POST');
      expect(requests.single.url.path, '/api/v1/receipts/scan');
      expect(jsonDecode(requests.single.body), {'demo': true});
      expect(result.source, 'demo');
      expect(result.itemCount, 4);
      expect(result.total, 125000);
      expect(result.items.map((e) => e.name), [
        'Beras 5 kg', 'Telur 1 kg', 'Keripik kentang', 'Es krim',
      ]);
      expect(result.items.first.kategori, Kategori.primer);
      expect(result.items.last.kategori, Kategori.sekunder);
    });

    test('scanPhoto mengirim multipart field receipt lalu mengurai barang', () async {
      useRemote(MockClient((request) async {
        requests.add(request);
        return _json(
          _envelope({
            'source': 'ocr',
            'items': [
              {'name': 'Sayur bayam', 'price': 12000, 'kategori': 'primer', 'kategoriLabel': 'Primer'},
              {'name': 'Barang misterius', 'price': 5000},
            ],
            'total': 17000,
            'itemCount': 2,
          }),
        );
      }));

      final result = await ReceiptRepository.instance.scanPhoto(
        const ReceiptPhoto(
          bytes: [1, 2, 3, 4],
          filename: 'struk.jpg',
          mimeType: 'image/jpeg',
        ),
      );

      final request = requests.single;
      expect(request.method, 'POST');
      expect(request.url.path, '/api/v1/receipts/scan');
      expect(request.headers['content-type'], startsWith('multipart/form-data; boundary='));
      final body = utf8.decode(request.bodyBytes, allowMalformed: true);
      expect(body, contains('name="receipt"'));
      expect(body, contains('filename="struk.jpg"'));
      expect(body.toLowerCase(), contains('content-type: image/jpeg'));
      expect(result.source, 'ocr');
      expect(result.total, 17000);
      expect(result.items, hasLength(2));
      expect(result.items.first.kategori, Kategori.primer);
      expect(result.items.last.kategori, Kategori.sekunder);
    });

    test('scanPhoto meneruskan error 422 struk tidak terbaca', () async {
      useRemote(MockClient((request) async {
        requests.add(request);
        return _json(
          _envelope(
            null,
            statusCode: 422,
            message: 'Struk tidak terbaca. Coba foto ulang dengan pencahayaan lebih baik.',
          ),
          statusCode: 422,
        );
      }));

      await expectLater(
        ReceiptRepository.instance.scanPhoto(
          const ReceiptPhoto(bytes: [1, 2, 3], filename: 'buram.jpg'),
        ),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 422)
              .having((e) => e.message, 'message', contains('Struk tidak terbaca')),
        ),
      );
    });

    test('scanPhoto meneruskan error 503 layanan OCR belum dikonfigurasi', () async {
      useRemote(MockClient((request) async {
        requests.add(request);
        return _json(
          _envelope(
            null,
            statusCode: 503,
            message: 'Layanan OCR struk belum dikonfigurasi. Gunakan mode demo atau isi OCR_SERVICE_URL.',
          ),
          statusCode: 503,
        );
      }));

      await expectLater(
        ReceiptRepository.instance.scanPhoto(
          const ReceiptPhoto(bytes: [1, 2, 3], filename: 'struk.jpg'),
        ),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 503)
              .having((e) => e.message, 'message', contains('Layanan OCR')),
        ),
      );
    });

    test('save mengirim idempotencyKey dan items lalu mengurai transaksi', () async {
      useRemote(MockClient((request) async {
        requests.add(request);
        return _json(
          _envelope(
            _saveData(
              key: (jsonDecode(request.body) as Map)['idempotencyKey'] as String,
            ),
          ),
        );
      }));

      final result = await ReceiptRepository.instance.save(
        idempotencyKey: 'rcpt-key-1',
        items: items,
      );

      expect(requests.single.method, 'POST');
      expect(requests.single.url.path, '/api/v1/receipts/save');
      expect(jsonDecode(requests.single.body), {
        'idempotencyKey': 'rcpt-key-1',
        'items': [
          {'name': 'Beras 5 kg', 'price': 68000, 'kategori': 'primer'},
          {'name': 'Keripik kentang', 'price': 15000, 'kategori': 'sekunder'},
        ],
      });
      expect(result.saveId, 'save-1');
      expect(result.idempotencyKey, 'rcpt-key-1');
      expect(result.duplicate, isFalse);
      expect(result.itemCount, 4);
      expect(result.total, 125000);
      expect(result.transactions, hasLength(4));
      expect(result.transactionIds, ['tx-1', 'tx-2', 'tx-3', 'tx-4']);
      expect(result.transactions.first.name, 'Beras 5 kg');
      expect(result.transactions.first.kategori, Kategori.primer);
    });

    test('save mengembalikan duplicate true saat kunci idempotensi dipakai ulang', () async {
      var calls = 0;
      useRemote(MockClient((request) async {
        requests.add(request);
        calls++;
        return _json(
          _envelope(_saveData(key: 'rcpt-same', duplicate: calls > 1)),
        );
      }));

      final first = await ReceiptRepository.instance.save(
        idempotencyKey: 'rcpt-same',
        items: items,
      );
      final second = await ReceiptRepository.instance.save(
        idempotencyKey: 'rcpt-same',
        items: items,
      );

      expect(first.duplicate, isFalse);
      expect(second.duplicate, isTrue);
      expect(second.transactionIds, first.transactionIds);
      expect(
        requests.map((r) => (jsonDecode(r.body) as Map)['idempotencyKey']),
        ['rcpt-same', 'rcpt-same'],
      );
    });

    test('AppSync.saveScannedReceipt remote menyimpan ke backend lalu cache', () async {
      AuthRepository.instance.login(_ilyas, 'Keluarga123');
      TransactionRepository.instance.clear();
      useRemote(MockClient((request) async {
        requests.add(request);
        return _json(_envelope(_saveData(key: 'rcpt-sync')));
      }));

      final result = await AppSync.saveScannedReceipt(
        idempotencyKey: 'rcpt-sync',
        items: items,
      );

      expect(result.transactions, hasLength(4));
      expect(TransactionRepository.instance.all(_ilyas), hasLength(4));
      expect(
        TransactionRepository.instance.totalAll(_ilyas),
        125000,
      );
    });

    testWidgets('konfirmasi struk remote: gagal pertama lalu coba lagi dengan kunci sama', (tester) async {
      AuthRepository.instance.login(_ilyas, 'Keluarga123');
      TransactionRepository.instance.clear();
      final saveKeys = <String>[];
      var saveAttempt = 0;

      useRemote(MockClient((request) async {
        requests.add(request);
        if (request.method == 'POST' && request.url.path == '/api/v1/receipts/scan') {
          return _json(_envelope(_demoScanData()));
        }
        if (request.method == 'POST' && request.url.path == '/api/v1/receipts/save') {
          saveAttempt++;
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          saveKeys.add(body['idempotencyKey'] as String);
          if (saveAttempt == 1) {
            return _json(
              _envelope(null, statusCode: 500, message: 'Server sedang sibuk'),
              statusCode: 500,
            );
          }
          return _json(
            _envelope(_saveData(key: body['idempotencyKey'] as String)),
          );
        }
        return _json(
          _envelope(null, statusCode: 404, message: 'Not found'),
          statusCode: 404,
        );
      }));
      ReceiptRepository.instance.photoPicker = () async => const ReceiptPhoto(
        bytes: [1, 2, 3],
        filename: 'struk.jpg',
        mimeType: 'image/jpeg',
      );

      tester.view.physicalSize = const Size(1080, 3000);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const MaterialApp(home: MainShell()));
      await tester.tap(find.text('Transaksi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Scan Struk'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ambil Foto Struk'));
      await tester.pumpAndSettle();

      expect(find.text('Konfirmasi Struk'), findsOneWidget);
      expect(find.text('Struk terbaca. 4 barang ditemukan.'), findsOneWidget);
      expect(find.text('Rp 125.000'), findsOneWidget);

      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();

      expect(find.text('Konfirmasi Struk'), findsOneWidget);
      expect(find.text('Server sedang sibuk'), findsOneWidget);
      expect(TransactionRepository.instance.all(_ilyas), isEmpty);

      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();

      expect(find.text('Konfirmasi Struk'), findsNothing);
      expect(find.textContaining('Total Rp 125.000'), findsOneWidget);
      expect(saveAttempt, 2);
      expect(saveKeys, hasLength(2));
      expect(saveKeys[0], saveKeys[1]);
      expect(TransactionRepository.instance.all(_ilyas), hasLength(4));
      expect(TransactionRepository.instance.totalAll(_ilyas), 125000);
    });

    testWidgets('scan remote menampilkan pesan 422 dan pilihan input manual', (tester) async {
      AuthRepository.instance.login(_ilyas, 'Keluarga123');
      useRemote(MockClient((request) async {
        requests.add(request);
        return _json(
          _envelope(
            null,
            statusCode: 422,
            message: 'Struk tidak terbaca. Coba foto ulang dengan pencahayaan lebih baik.',
          ),
          statusCode: 422,
        );
      }));
      ReceiptRepository.instance.photoPicker = () async => const ReceiptPhoto(
        bytes: [1, 2, 3],
        filename: 'buram.jpg',
      );

      tester.view.physicalSize = const Size(1080, 3000);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const MaterialApp(home: MainShell()));
      await tester.tap(find.text('Transaksi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Scan Struk'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ambil Foto Struk'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Struk tidak terbaca'), findsOneWidget);
      expect(find.text('Foto Ulang'), findsOneWidget);
      expect(find.text('Pakai Input Manual'), findsOneWidget);

      await tester.tap(find.text('Pakai Input Manual'));
      await tester.pumpAndSettle();
      expect(find.text('Nama barang'), findsOneWidget);
    });

    testWidgets('scan remote dari galeri memakai foto galeri', (tester) async {
      AuthRepository.instance.login(_ilyas, 'Keluarga123');
      TransactionRepository.instance.clear();
      useRemote(MockClient((request) async {
        requests.add(request);
        if (request.method == 'POST' &&
            request.url.path == '/api/v1/receipts/scan') {
          return _json(_envelope(_demoScanData()));
        }
        return _json(
          _envelope(null, statusCode: 404, message: 'Not found'),
          statusCode: 404,
        );
      }));
      ReceiptRepository.instance.photoPicker =
          () async => throw StateError('kamera tidak boleh dipanggil');
      ReceiptRepository.instance.galleryPhotoPicker = () async =>
          const ReceiptPhoto(
            bytes: [1, 2, 3],
            filename: 'galeri.jpg',
            mimeType: 'image/jpeg',
          );

      tester.view.physicalSize = const Size(1080, 3000);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const MaterialApp(home: MainShell()));
      await tester.tap(find.text('Transaksi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Scan Struk'));
      await tester.pumpAndSettle();
      expect(find.text('Pilih dari Galeri'), findsOneWidget);
      await tester.tap(find.text('Pilih dari Galeri'));
      await tester.pumpAndSettle();

      expect(find.text('Konfirmasi Struk'), findsOneWidget);
      final scanRequest = requests.single;
      expect(scanRequest.method, 'POST');
      expect(
        utf8.decode(scanRequest.bodyBytes, allowMalformed: true),
        contains('filename="galeri.jpg"'),
      );
    });

    testWidgets('simpan menampilkan loading dan tidak mengirim ganda',
        (tester) async {
      AuthRepository.instance.login(_ilyas, 'Keluarga123');
      TransactionRepository.instance.clear();
      final saveCompleter = Completer<http.Response>();
      var saveCalls = 0;
      useRemote(MockClient((request) async {
        requests.add(request);
        if (request.method == 'POST' &&
            request.url.path == '/api/v1/receipts/scan') {
          return _json(_envelope(_demoScanData()));
        }
        if (request.method == 'POST' &&
            request.url.path == '/api/v1/receipts/save') {
          saveCalls++;
          return saveCompleter.future;
        }
        return _json(
          _envelope(null, statusCode: 404, message: 'Not found'),
          statusCode: 404,
        );
      }));
      ReceiptRepository.instance.photoPicker = () async =>
          const ReceiptPhoto(
            bytes: [1, 2, 3],
            filename: 'struk.jpg',
            mimeType: 'image/jpeg',
          );

      tester.view.physicalSize = const Size(1080, 3000);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const MaterialApp(home: MainShell()));
      await tester.tap(find.text('Transaksi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Scan Struk'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ambil Foto Struk'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Simpan'));
      await tester.pump();
      expect(saveCalls, 1);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Simpan'), findsNothing);

      saveCompleter.complete(
        _json(_envelope(_saveData(key: 'rcpt-loading'))),
      );
      await tester.pumpAndSettle();

      expect(saveCalls, 1);
      expect(find.text('Konfirmasi Struk'), findsNothing);
      expect(TransactionRepository.instance.all(_ilyas), hasLength(4));
    });
  });
}
