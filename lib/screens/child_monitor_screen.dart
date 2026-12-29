import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../data/auth_repository.dart';
import '../data/child_analysis_repository.dart';
import '../data/family_repository.dart';
import '../data/session.dart';
import '../data/transaction_repository.dart';
import '../models/child_analysis.dart';
import '../models/transaction.dart';
import '../models/usage_status.dart';
import '../theme/app_colors.dart';
import '../theme/status_style.dart';
import '../utils/date_labels.dart';
import '../utils/rupiah.dart';
import '../widgets/app_background.dart';
import '../widgets/transaction_tile.dart';

/// Pemantauan Anak oleh Kepala Keluarga: jatah, sisa jatah, dan riwayat (ROL_020 langkah 4).
///
/// Mode remote memuat data dari `GET /analysis/children/:email/monitor`
/// (semua transaksi pribadi Anak, termasuk yang dicatat di perangkatnya).
/// Mode fixture memakai cache transaksi keluarga di memori.
class ChildMonitorScreen extends StatefulWidget {
  const ChildMonitorScreen({super.key, required this.childEmail});

  final String childEmail;

  @override
  State<ChildMonitorScreen> createState() => _ChildMonitorScreenState();
}

class _ChildMonitorScreenState extends State<ChildMonitorScreen> {
  late final bool _remote = ApiClient.instance.isRemote;
  ChildMonitorData? _data;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (_remote) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await ChildAnalysisRepository.instance.monitorChild(
        widget.childEmail,
      );
      if (!mounted) return;
      if (data.memberName.isNotEmpty) {
        AuthRepository.instance.rememberName(widget.childEmail, data.memberName);
      }
      setState(() {
        _data = data;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_remote) return _buildFixture(context);
    final data = _data;
    if (data == null) {
      return _scaffold(
        context,
        _loading
            ? const Center(child: CircularProgressIndicator())
            : _ErrorState(message: _error ?? 'Gagal memuat data Anak.', onRetry: _load),
      );
    }
    final name = data.memberName.isNotEmpty
        ? data.memberName
        : AuthRepository.instance.nameOf(widget.childEmail);
    return _scaffold(
      context,
      _content(
        context,
        name: name,
        jatah: data.allowance,
        used: data.used,
        items: data.transactions,
      ),
    );
  }

  Widget _buildFixture(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const Positioned.fill(child: AppBackground()),
        SafeArea(
          child: ListenableBuilder(
            listenable: Listenable.merge([
              TransactionRepository.instance,
              FamilyRepository.instance,
            ]),
            builder: (context, _) {
              final space = Session.spaceId;
              final repo = TransactionRepository.instance;
              final jatah = FamilyRepository.instance.jatahOf(widget.childEmail);
              final used = repo.personalInMonth(
                space,
                widget.childEmail,
                DateTime.now(),
              );
              final items = repo.all(space, memberEmail: widget.childEmail);
              final name = AuthRepository.instance.nameOf(widget.childEmail);
              return _content(
                context,
                name: name,
                jatah: jatah,
                used: used,
                items: items,
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _scaffold(BuildContext context, Widget child) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(child: AppBackground()),
          SafeArea(child: child),
        ],
      ),
    );
  }

  Widget _content(
    BuildContext context, {
    required String name,
    required int jatah,
    required int used,
    required List<Transaction> items,
  }) {
    final summary = UsageSummary(used: used, limit: jatah);
    final style = statusStyleFor(summary.status);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 430),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 24),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: IconButton(
                onPressed: () => Navigator.of(context).pop(),
                tooltip: 'Kembali',
                padding: EdgeInsets.zero,
                alignment: Alignment.centerLeft,
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20, color: AppColors.ink),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Pantau $name',
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.6,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: AppColors.fieldBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Sisa jatah bulan ini',
                          style: TextStyle(fontSize: 14, color: AppColors.body),
                        ),
                      ),
                      if (jatah > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                          decoration: BoxDecoration(
                            color: style.background,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            summary.status.label,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: style.foreground,
                            ),
                          ),
                        ),
                    ],
                  ),
                  Text(
                    formatRupiah(jatah - used),
                    style: const TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.8,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: LinearProgressIndicator(
                      value: summary.ratio.clamp(0.0, 1.0),
                      minHeight: 10,
                      backgroundColor: AppColors.softFill,
                      valueColor: AlwaysStoppedAnimation<Color>(style.bar),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Terpakai ${formatRupiah(used)} dari jatah ${formatRupiah(jatah)}',
                    style: const TextStyle(fontSize: 13.5, color: AppColors.body),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Riwayat transaksi',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.ink),
            ),
            const SizedBox(height: 10),
            if (items.isEmpty)
              const Text('Belum ada transaksi.', style: TextStyle(color: AppColors.body))
            else
              for (final item in items) ...[
                TransactionTile(
                  transaction: item,
                  dateText: formatDate(item.date),
                ),
                const SizedBox(height: 10),
              ],
          ],
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded, size: 44, color: AppColors.body),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, height: 1.5, color: AppColors.body),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: onRetry,
              style: FilledButton.styleFrom(backgroundColor: AppColors.accentDeep),
              child: const Text('Coba lagi'),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Kembali'),
            ),
          ],
        ),
      ),
    );
  }
}
