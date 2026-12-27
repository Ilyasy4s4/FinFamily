import '../api/json_utils.dart';
import 'transaction.dart';
import 'usage_status.dart';

UsageStatus _usageStatus(String? name) => switch (name) {
  'melebihi' => UsageStatus.melebihi,
  'merah' => UsageStatus.merah,
  'waspada' => UsageStatus.waspada,
  _ => UsageStatus.aman,
};

/// Total pengeluaran pribadi Anak per kategori (dari backend).
class ChildTotals {
  const ChildTotals({
    required this.primer,
    required this.sekunder,
    required this.tersier,
    required this.total,
    required this.needs,
    required this.wants,
  });

  factory ChildTotals.fromJson(Map<String, dynamic> json) => ChildTotals(
    primer: asInt(json['primer']),
    sekunder: asInt(json['sekunder']),
    tersier: asInt(json['tersier']),
    total: asInt(json['total']),
    needs: asInt(json['needs']),
    wants: asInt(json['wants']),
  );

  final int primer;
  final int sekunder;
  final int tersier;
  final int total;

  /// Kebutuhan = Primer.
  final int needs;

  /// Keinginan = Sekunder + Tersier.
  final int wants;
}

/// Insight kebiasaan belanja Anak (`insight` pada respons analisis).
class ChildSpendingInsight {
  const ChildSpendingInsight({
    required this.level,
    required this.share,
    required this.percent,
    required this.message,
  });

  factory ChildSpendingInsight.fromJson(Map<String, dynamic> json) =>
      ChildSpendingInsight(
        level: asString(json['level'], fallback: 'aman'),
        share: (json['share'] as num?)?.toDouble() ?? 0,
        percent: asInt(json['percent']),
        message: asString(json['message']),
      );

  final String level;
  final double share;
  final int percent;
  final String message;

  UsageStatus get status => _usageStatus(level);
}

/// Analisis jatah pribadi Anak (`GET /analysis/child` dan
/// `GET /analysis/child/:email`).
class ChildAnalysisData {
  const ChildAnalysisData({
    required this.month,
    required this.memberName,
    required this.memberEmail,
    required this.allowance,
    required this.hasJatah,
    required this.totals,
    required this.insight,
    required this.topTransactions,
    required this.weekly,
    required this.currentWeek,
    required this.transactionCount,
  });

  factory ChildAnalysisData.fromJson(Map<String, dynamic> json) {
    final member = asMap(json['member']);
    final rawCurrentWeek = json['currentWeek'];
    return ChildAnalysisData(
      month: asString(json['month']),
      memberName: asString(member['name']),
      memberEmail: asString(member['email']).trim().toLowerCase(),
      allowance: asInt(json['allowance']),
      hasJatah: json['hasJatah'] == true || asInt(json['allowance']) > 0,
      totals: ChildTotals.fromJson(asMap(json['totals'])),
      insight: ChildSpendingInsight.fromJson(asMap(json['insight'])),
      topTransactions: [
        for (final raw in asList(json['topTransactions']))
          Transaction.fromJson(asMap(raw)),
      ],
      weekly: [
        for (final raw in asList(json['weekly'])) asInt(asMap(raw)['total']),
      ],
      currentWeek: rawCurrentWeek is num ? rawCurrentWeek.toInt() : null,
      transactionCount: asInt(json['transactionCount']),
    );
  }

  final String month;
  final String memberName;
  final String memberEmail;
  final int allowance;
  final bool hasJatah;
  final ChildTotals totals;
  final ChildSpendingInsight insight;
  final List<Transaction> topTransactions;
  final List<int> weekly;
  final int? currentWeek;
  final int transactionCount;

  UsageSummary get usage => UsageSummary(used: totals.total, limit: allowance);
}

/// Pemantauan Anak oleh Kepala Keluarga
/// (`GET /analysis/children/:email/monitor`).
class ChildMonitorData {
  const ChildMonitorData({
    required this.month,
    required this.memberName,
    required this.memberEmail,
    required this.allowance,
    required this.used,
    required this.remaining,
    required this.totals,
    required this.transactions,
    required this.totalTransactions,
  });

  factory ChildMonitorData.fromJson(Map<String, dynamic> json) {
    final member = asMap(json['member']);
    return ChildMonitorData(
      month: asString(json['month']),
      memberName: asString(member['name']),
      memberEmail: asString(member['email']).trim().toLowerCase(),
      allowance: asInt(json['allowance']),
      used: asInt(json['used']),
      remaining: asInt(json['remaining']),
      totals: ChildTotals.fromJson(asMap(json['totals'])),
      transactions: [
        for (final raw in asList(json['transactions']))
          Transaction.fromJson(asMap(raw)),
      ],
      totalTransactions: asInt(json['totalTransactions']),
    );
  }

  final String month;
  final String memberName;
  final String memberEmail;
  final int allowance;
  final int used;
  final int remaining;
  final ChildTotals totals;

  /// Seluruh transaksi pribadi Anak (terbaru lebih dulu).
  final List<Transaction> transactions;
  final int totalTransactions;

  UsageSummary get usage => UsageSummary(used: used, limit: allowance);
}
