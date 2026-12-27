import '../api/api_client.dart';
import '../api/json_utils.dart';
import '../models/child_analysis.dart';

/// Endpoint analisis backend: pemantauan Anak oleh Kepala Keluarga dan
/// analisis jatah pribadi Anak.
///
/// Hanya dipanggil saat mode remote (`ApiClient.instance.isRemote`).
class ChildAnalysisRepository {
  ChildAnalysisRepository._();

  static final ChildAnalysisRepository instance = ChildAnalysisRepository._();

  /// Pemantauan seorang Anak di keluarga (Kepala Keluarga).
  Future<ChildMonitorData> monitorChild(String childEmail) async {
    final data = asMap(
      await ApiClient.instance.get(
        '/analysis/children/${Uri.encodeComponent(childEmail.trim())}/monitor',
      ),
    );
    return ChildMonitorData.fromJson(data);
  }

  /// Analisis jatah pribadi Anak yang sedang login.
  Future<ChildAnalysisData> childSelf() async {
    final data = asMap(await ApiClient.instance.get('/analysis/child'));
    return ChildAnalysisData.fromJson(data);
  }

  /// Laporan analisis seorang Anak (Kepala Keluarga / Pasangan).
  Future<ChildAnalysisData> childReport(String childEmail) async {
    final data = asMap(
      await ApiClient.instance.get(
        '/analysis/child/${Uri.encodeComponent(childEmail.trim())}',
      ),
    );
    return ChildAnalysisData.fromJson(data);
  }
}
