import 'dart:math';

import 'package:image_picker/image_picker.dart';

import '../api/api_client.dart';
import '../api/json_utils.dart';
import '../models/receipt_item.dart';
import '../models/transaction.dart';
import '../services/receipt_service.dart';

/// Foto struk yang siap dikirim ke backend.
class ReceiptPhoto {
  const ReceiptPhoto({
    required this.bytes,
    required this.filename,
    this.mimeType,
  });

  final List<int> bytes;
  final String filename;
  final String? mimeType;
}

typedef ReceiptPhotoPicker = Future<ReceiptPhoto?> Function();

/// Ambil foto struk dari kamera perangkat.
Future<ReceiptPhoto?> pickReceiptPhotoWithCamera() =>
    _pickReceiptPhoto(ImageSource.camera);

/// Ambil foto struk yang sudah ada di galeri perangkat.
Future<ReceiptPhoto?> pickReceiptPhotoWithGallery() =>
    _pickReceiptPhoto(ImageSource.gallery);

Future<ReceiptPhoto?> _pickReceiptPhoto(ImageSource source) async {
  final XFile? file = await ImagePicker().pickImage(
    source: source,
    preferredCameraDevice: CameraDevice.rear,
    imageQuality: 85,
    maxWidth: 1600,
  );
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  if (bytes.isEmpty) return null;
  final name = file.name.trim().isEmpty ? 'struk.jpg' : file.name.trim();
  return ReceiptPhoto(
    bytes: bytes,
    filename: name,
    mimeType: file.mimeType ?? _mimeFromFilename(name),
  );
}

String _mimeFromFilename(String name) {
  final lower = name.toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.webp')) return 'image/webp';
  if (lower.endsWith('.heic')) return 'image/heic';
  return 'image/jpeg';
}

/// Hasil bacaan struk dari backend: daftar barang + sumbernya.
class ReceiptScanResult {
  const ReceiptScanResult({
    required this.source,
    required this.items,
    required this.total,
    required this.itemCount,
  });

  factory ReceiptScanResult.fromJson(Map<String, dynamic> json) {
    final items = <ReceiptItem>[];
    for (final raw in asList(json['items'])) {
      final item = asMap(raw);
      final name = asString(item['name']).trim();
      if (name.isEmpty) continue;
      items.add(
        ReceiptItem(
          name: name,
          price: asInt(item['price']),
          kategori: enumByName(Kategori.values, item['kategori'], Kategori.sekunder),
        ),
      );
    }
    final total = asInt(
      json['total'],
      fallback: items.fold(0, (sum, item) => sum + item.price),
    );
    return ReceiptScanResult(
      source: asString(json['source'], fallback: 'ocr'),
      items: items,
      total: total,
      itemCount: asInt(json['itemCount'], fallback: items.length),
    );
  }

  /// `ocr`, `demo`, atau `manual`.
  final String source;
  final List<ReceiptItem> items;
  final int total;
  final int itemCount;
}

/// Hasil `POST /receipts/save`: transaksi yang tersimpan (atau sudah ada bila
/// [duplicate] = true karena kunci idempotensi pernah dipakai).
class ReceiptSaveResult {
  const ReceiptSaveResult({
    required this.saveId,
    required this.idempotencyKey,
    required this.duplicate,
    required this.itemCount,
    required this.total,
    required this.transactions,
    required this.transactionIds,
  });

  factory ReceiptSaveResult.fromJson(Map<String, dynamic> json) {
    final transactions = <Transaction>[];
    for (final raw in asList(json['transactions'])) {
      final tx = asMap(raw);
      if (asString(tx['id']).isEmpty) continue;
      transactions.add(Transaction.fromJson(tx));
    }
    final ids = <String>[
      for (final raw in asList(json['transactionIds']))
        if (raw != null && raw.toString().isNotEmpty) raw.toString(),
    ];
    return ReceiptSaveResult(
      saveId: asString(json['saveId']),
      idempotencyKey: asString(json['idempotencyKey']),
      duplicate: json['duplicate'] == true,
      itemCount: asInt(json['itemCount'], fallback: transactions.length),
      total: asInt(
        json['total'],
        fallback: transactions.fold(0, (sum, tx) => sum + tx.amount),
      ),
      transactions: transactions,
      transactionIds: ids.isEmpty
          ? [for (final tx in transactions) tx.id]
          : ids,
    );
  }

  final String saveId;
  final String idempotencyKey;
  final bool duplicate;
  final int itemCount;
  final int total;
  final List<Transaction> transactions;
  final List<String> transactionIds;
}

/// Integrasi scan struk ke backend NestJS.
///
/// Mode remote:
/// - `POST /receipts/scan` multipart field `receipt` (foto) atau JSON
///   `{demo: true}` (contoh struk);
/// - `POST /receipts/save` dengan `idempotencyKey` agar simpan ulang tidak
///   membuat transaksi ganda.
///
/// Mode fixture memakai [DummyReceiptService] dan [AppSync.addTransaction].
class ReceiptRepository {
  ReceiptRepository._();

  static final ReceiptRepository instance = ReceiptRepository._();

  /// Bisa diganti pada test agar tidak memanggil plugin kamera/galeri.
  ReceiptPhotoPicker photoPicker = pickReceiptPhotoWithCamera;
  ReceiptPhotoPicker galleryPhotoPicker = pickReceiptPhotoWithGallery;

  bool get isRemote => ApiClient.instance.isRemote;

  Future<ReceiptPhoto?> pickPhoto() => photoPicker();

  Future<ReceiptPhoto?> pickGalleryPhoto() => galleryPhotoPicker();

  /// Baca contoh struk dari backend (butuh login/remote).
  Future<ReceiptScanResult> scanDemo() async {
    if (!isRemote) {
      final items = await const DummyReceiptService().scan();
      return ReceiptScanResult(
        source: 'demo',
        items: items,
        total: receiptTotal(items),
        itemCount: items.length,
      );
    }
    final data = asMap(
      await ApiClient.instance.post('/receipts/scan', body: {'demo': true}),
    );
    return ReceiptScanResult.fromJson(data);
  }

  /// Unggah foto struk ke layanan OCR melalui backend.
  Future<ReceiptScanResult> scanPhoto(ReceiptPhoto photo) async {
    final data = await ApiClient.instance.postMultipart(
      '/receipts/scan',
      fileField: 'receipt',
      bytes: photo.bytes,
      filename: photo.filename,
      contentType: photo.mimeType,
    );
    return ReceiptScanResult.fromJson(asMap(data));
  }

  /// Simpan barang hasil scan sebagai transaksi (idempoten per kunci).
  Future<ReceiptSaveResult> save({
    required String idempotencyKey,
    required List<ReceiptItem> items,
  }) async {
    final data = asMap(
      await ApiClient.instance.post(
        '/receipts/save',
        body: {
          'idempotencyKey': idempotencyKey,
          'items': [
            for (final item in items)
              {
                'name': item.name,
                'price': item.price,
                'kategori': item.kategori.name,
              },
          ],
        },
      ),
    );
    return ReceiptSaveResult.fromJson(data);
  }

  /// Kunci idempotensi baru yang pendek dan cukup unik untuk satu layar
  /// konfirmasi struk (dipakai ulang saat pengguna mencoba lagi).
  static String newIdempotencyKey() {
    final random = Random.secure().nextInt(0x7fffffff).toRadixString(36);
    return 'rcpt-${DateTime.now().microsecondsSinceEpoch}-$random';
  }
}
