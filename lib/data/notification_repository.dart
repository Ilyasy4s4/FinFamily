import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import '../api/json_utils.dart';
import '../models/app_notification.dart';

/// Pusat notifikasi in-app: daftar pengingat (cache) dan status "sudah
/// dibaca" per ruang.
///
/// Mode fixture menyimpan status baca di memori dan daftar dihitung lokal oleh
/// `NotificationService`. Mode remote memuat daftar dari `GET /notifications`
/// serta menandai baca lewat `POST /notifications/:id/read` dan
/// `POST /notifications/read-all`.
class NotificationRepository extends ChangeNotifier {
  NotificationRepository._();

  static final NotificationRepository instance = NotificationRepository._();

  final Map<String, Set<String>> _readBySpace = {};
  final Map<String, List<AppNotification>> _cachedBySpace = {};

  bool get isRemote => ApiClient.instance.isRemote;

  bool isRead(String space, String id) =>
      _readBySpace[space]?.contains(id) ?? false;

  /// Daftar notifikasi terakhir dari backend untuk [space] (null = belum dimuat).
  List<AppNotification>? cachedFor(String space) => _cachedBySpace[space];

  void markRead(String space, String id) {
    final read = _readBySpace.putIfAbsent(space, () => <String>{});
    if (read.add(id)) notifyListeners();
  }

  void markAllRead(String space, Iterable<String> ids) {
    final read = _readBySpace.putIfAbsent(space, () => <String>{});
    var changed = false;
    for (final id in ids) {
      if (read.add(id)) changed = true;
    }
    if (changed) notifyListeners();
  }

  int unreadCount(String space, List<AppNotification> items) =>
      items.where((item) => !isRead(space, item.id)).length;

  /// Muat daftar notifikasi bulan berjalan beserta status baca dari backend.
  Future<List<AppNotification>> loadFromServer(String space) async {
    if (!isRemote) {
      return _cachedBySpace[space] ?? const <AppNotification>[];
    }
    final data = asMap(await ApiClient.instance.get('/notifications'));
    final items = <AppNotification>[];
    final read = <String>{};
    for (final raw in asList(data['items'])) {
      final json = asMap(raw);
      final item = AppNotification.fromJson(json);
      if (item.id.isEmpty) continue;
      items.add(item);
      if (json['read'] == true) read.add(item.id);
    }
    _cachedBySpace[space] = List.unmodifiable(items);
    _readBySpace[space] = read;
    notifyListeners();
    return List.unmodifiable(items);
  }

  /// Tandai satu notifikasi sudah dibaca (remote: `POST /notifications/:id/read`).
  Future<void> markReadOnServer(String space, String id) async {
    if (!isRemote) {
      markRead(space, id);
      return;
    }
    await ApiClient.instance.post(
      '/notifications/${Uri.encodeComponent(id)}/read',
    );
    markRead(space, id);
  }

  /// Tandai semua notifikasi (atau [ids] tertentu) sudah dibaca.
  /// Remote: `POST /notifications/read-all`.
  Future<void> markAllReadOnServer(String space, Iterable<String> ids) async {
    final list = ids.toList();
    if (!isRemote) {
      markAllRead(space, list);
      return;
    }
    await ApiClient.instance.post(
      '/notifications/read-all',
      body: {if (list.isNotEmpty) 'ids': list},
    );
    markAllRead(space, list);
  }

  void reset() {
    _readBySpace.clear();
    _cachedBySpace.clear();
    notifyListeners();
  }
}
