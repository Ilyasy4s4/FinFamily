import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import '../api/json_utils.dart';
import '../services/sentiment_service.dart';

class FeedbackEntry {
  const FeedbackEntry({
    required this.id,
    required this.authorEmail,
    required this.text,
    required this.createdAt,
    this.rating,
    this.sentiment,
  });

  factory FeedbackEntry.fromJson(Map<String, dynamic> json) {
    final rawRating = json['rating'];
    final rawSentiment = json['sentiment'];
    Sentiment? sentiment;
    if (rawSentiment is Map) {
      final label = switch (rawSentiment['label']) {
        'positif' => SentimentLabel.positif,
        'negatif' => SentimentLabel.negatif,
        'netral' => SentimentLabel.netral,
        _ => null,
      };
      if (label != null) {
        sentiment = Sentiment(
          label: label,
          score: (rawSentiment['score'] as num?)?.toDouble() ?? 0,
        );
      }
    }
    return FeedbackEntry(
      id: asString(json['id']),
      authorEmail: asString(json['authorEmail']).trim().toLowerCase(),
      text: asString(json['text']),
      rating: rawRating is num ? rawRating.round() : null,
      sentiment: sentiment,
      createdAt: parseDateTime(json['createdAt']),
    );
  }

  final String id;
  final String authorEmail;
  final String text;
  final DateTime createdAt;

  /// 1..5, null jika tidak diisi.
  final int? rating;

  /// null jika layanan sentimen gagal (label menyusul).
  final Sentiment? sentiment;
}

/// Ringkasan untuk TIM PENGEMBANG (tidak ditampilkan di aplikasi pengguna).
class FeedbackSummary {
  const FeedbackSummary({
    required this.total,
    required this.positif,
    required this.netral,
    required this.negatif,
    required this.unlabeled,
    required this.averageRating,
  });

  final int total;
  final int positif;
  final int netral;
  final int negatif;
  final int unlabeled;
  final double? averageRating;
}

/// Umpan balik pengguna. Mode remote memakai `POST /feedback` dan
/// `GET /feedback/me`; mode fixture memakai data di memori.
class FeedbackRepository extends ChangeNotifier {
  FeedbackRepository._();

  static final FeedbackRepository instance = FeedbackRepository._();

  final List<FeedbackEntry> _items = [];

  bool get _remote => ApiClient.instance.isRemote;

  List<FeedbackEntry> get all => List.unmodifiable(_items);

  void reset() {
    _items.clear();
    notifyListeners();
  }

  void add(FeedbackEntry entry) {
    _items.add(entry);
    notifyListeners();
  }

  /// Kirim umpan balik baru. Remote: `POST /feedback` (sentimen dihitung
  /// backend). Fixture: analisis sentimen lokal lalu simpan di memori.
  Future<FeedbackEntry> submit({
    required String text,
    required String authorEmail,
    int? rating,
  }) async {
    if (_remote) {
      final body = <String, dynamic>{'text': text};
      if (rating != null) body['rating'] = rating;
      final data = asMap(
        await ApiClient.instance.post('/feedback', body: body),
      );
      final entry = FeedbackEntry.fromJson(data);
      _items.insert(0, entry);
      notifyListeners();
      return entry;
    }
    final sentiment = await analyzeSafely(SentimentService.instance, text);
    final entry = FeedbackEntry(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      authorEmail: authorEmail,
      text: text,
      rating: rating,
      sentiment: sentiment,
      createdAt: DateTime.now(),
    );
    add(entry);
    return entry;
  }

  /// Riwayat umpan balik milik pengguna yang login (terbaru lebih dulu).
  Future<List<FeedbackEntry>> loadMine() async {
    if (!_remote) return all;
    final data = asMap(await ApiClient.instance.get('/feedback/me'));
    final items = [
      for (final raw in asList(data['items']))
        FeedbackEntry.fromJson(asMap(raw)),
    ];
    _items
      ..clear()
      ..addAll(items);
    notifyListeners();
    return List.unmodifiable(_items);
  }

  FeedbackSummary summary() {
    var positif = 0, netral = 0, negatif = 0, unlabeled = 0;
    var ratingSum = 0, ratingCount = 0;
    for (final item in _items) {
      switch (item.sentiment?.label) {
        case SentimentLabel.positif:
          positif++;
        case SentimentLabel.netral:
          netral++;
        case SentimentLabel.negatif:
          negatif++;
        case null:
          unlabeled++;
      }
      final rating = item.rating;
      if (rating != null) {
        ratingSum += rating;
        ratingCount++;
      }
    }
    return FeedbackSummary(
      total: _items.length,
      positif: positif,
      netral: netral,
      negatif: negatif,
      unlabeled: unlabeled,
      averageRating: ratingCount == 0 ? null : ratingSum / ratingCount,
    );
  }

  /// Data untuk dianalisis tim pengembang (mis. di Google Colab).
  String exportCsv() {
    String quote(String value) =>
        '"${value.replaceAll('"', '""').replaceAll(RegExp(r'\s*\n\s*'), ' ')}"';
    final lines = ['id,rating,label,score,teks'];
    for (final item in _items) {
      lines.add([
        item.id,
        item.rating?.toString() ?? '',
        item.sentiment?.label.label ?? '',
        item.sentiment?.score.toStringAsFixed(2) ?? '',
        quote(item.text),
      ].join(','));
    }
    return lines.join('\n');
  }
}
