import '../api/json_utils.dart';

/// Tingkat kepentingan sebuah pengingat.
enum AppNotificationLevel { info, warning, danger }

/// Satu pengingat in-app.
///
/// [id] dibuat stabil per bulan/kondisi supaya status "sudah dibaca" tidak
/// hilang setiap kali layar dibuka ulang.
class AppNotification {
  const AppNotification({
    required this.id,
    required this.title,
    required this.message,
    required this.level,
    this.actionTab,
  });

  /// Bentuk item dari `GET /notifications` backend.
  factory AppNotification.fromJson(Map<String, dynamic> json) {
    final rawTab = json['actionTab'];
    return AppNotification(
      id: asString(json['id']),
      title: asString(json['title']),
      message: asString(json['message']),
      level: switch (asString(json['level'])) {
        'danger' => AppNotificationLevel.danger,
        'warning' => AppNotificationLevel.warning,
        _ => AppNotificationLevel.info,
      },
      actionTab: rawTab is num ? rawTab.toInt() : null,
    );
  }

  final String id;
  final String title;
  final String message;
  final AppNotificationLevel level;

  /// Tab MainShell yang dibuka saat kartu diketuk (2 = Analisis, 3 = Plan).
  final int? actionTab;
}
