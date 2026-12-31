import 'package:flutter/material.dart';

import '../data/transaction_repository.dart';
import '../models/transaction.dart';
import '../theme/app_colors.dart';
import '../utils/rupiah.dart';

/// Jatah kebutuhan, tagihan, dan cicilan bulan ini: terpakai dan sisanya.
/// Pos tanpa jatah dan tanpa transaksi tidak ditampilkan.
class PosCard extends StatelessWidget {
  const PosCard({super.key, required this.space, required this.month});

  final String space;
  final DateTime month;

  @override
  Widget build(BuildContext context) {
    final repo = TransactionRepository.instance;
    final rows = <Widget>[];
    for (final pos in PosAnggaran.values) {
      if (pos == PosAnggaran.bebas) continue;
      final jatah = repo.jatahPos(space, pos);
      final used = repo.posInMonth(space, pos, month);
      if (jatah == 0 && used == 0) continue;
      rows.add(_row(pos, used, jatah));
    }
    if (rows.isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.fieldBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Jatah bulan ini',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Perkiraan. Kalau lebih dari jatah, kelebihannya memotong bebas belanja.',
            style: TextStyle(fontSize: 12.5, height: 1.45, color: AppColors.muted),
          ),
          ...rows,
        ],
      ),
    );
  }

  Widget _row(PosAnggaran pos, int used, int jatah) {
    final sisa = jatah - used;
    final ratio = jatah <= 0 ? 1.0 : (used / jatah).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  pos.label,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
              ),
              Text(
                sisa >= 0
                    ? 'Sisa ${formatRupiah(sisa)}'
                    : 'Lebih ${formatRupiah(-sisa)}',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: sisa >= 0 ? AppColors.accentDeep : AppColors.dangerDeep,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 8,
              backgroundColor: AppColors.softFill,
              valueColor: const AlwaysStoppedAnimation<Color>(AppColors.primary),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${formatRupiah(used)} dari ${formatRupiah(jatah)}',
            style: const TextStyle(fontSize: 12.5, color: AppColors.body),
          ),
        ],
      ),
    );
  }
}
