import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../data/finance_repository.dart';
import '../data/income_repository.dart';
import '../data/notification_repository.dart';
import '../data/plan_repository.dart';
import '../data/session.dart';
import '../data/transaction_repository.dart';
import '../models/app_notification.dart';
import '../services/notification_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_background.dart';

/// Pusat notifikasi in-app: pengingat batas belanja, cicilan, tagihan,
/// dan rencana yang belum tercapai.
///
/// Mode remote memuat `GET /notifications` dan menandai baca lewat backend;
/// mode fixture menghitung pengingat lokal dari cache repository.
class NotificationScreen extends StatefulWidget {
  const NotificationScreen({super.key, this.onNavigate});

  /// Pindah tab MainShell setelah notifikasi diketuk (2 = Analisis, 3 = Plan).
  final ValueChanged<int>? onNavigate;

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  late final bool _remote = ApiClient.instance.isRemote;
  List<AppNotification>? _remoteItems;
  bool _loading = false;
  bool _markingAll = false;
  String? _error;

  String get _space => Session.spaceId;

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
      final items = await NotificationRepository.instance.loadFromServer(_space);
      if (!mounted) return;
      setState(() {
        _remoteItems = items;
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

  Future<void> _open(AppNotification item) async {
    final tab = item.actionTab;
    final navigate = widget.onNavigate;
    if (_remote) {
      try {
        await NotificationRepository.instance.markReadOnServer(_space, item.id);
      } on ApiException catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(e.message)));
        return;
      }
    } else {
      NotificationRepository.instance.markRead(_space, item.id);
    }
    if (!mounted) return;
    if (tab == null || navigate == null) return;
    Navigator.of(context).pop();
    navigate(tab);
  }

  Future<void> _markAll(List<AppNotification> items) async {
    if (_markingAll) return;
    setState(() => _markingAll = true);
    try {
      await NotificationRepository.instance.markAllReadOnServer(
        _space,
        items.map((item) => item.id),
      );
      if (!mounted) return;
      setState(() => _markingAll = false);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _markingAll = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(child: AppBackground()),
          SafeArea(
            child: _remote ? _buildRemote(context) : _buildFixture(context),
          ),
        ],
      ),
    );
  }

  Widget _buildRemote(BuildContext context) {
    final items = _remoteItems;
    if (items == null) {
      return Center(
        child: _loading ? const CircularProgressIndicator() : _errorView(),
      );
    }
    return _buildList(context, items);
  }

  Widget _errorView() {
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off_rounded, size: 44, color: AppColors.body),
          const SizedBox(height: 12),
          Text(
            _error ?? 'Gagal memuat notifikasi.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, height: 1.5, color: AppColors.body),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _load,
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
    );
  }

  Widget _buildFixture(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        TransactionRepository.instance,
        IncomeRepository.instance,
        FinanceRepository.instance,
        PlanRepository.instance,
      ]),
      builder: (context, _) {
        final items = NotificationService.instance.forSpace(
          _space,
          DateTime.now(),
        );
        return _buildList(context, items);
      },
    );
  }

  Widget _buildList(BuildContext context, List<AppNotification> items) {
    return ListenableBuilder(
      listenable: NotificationRepository.instance,
      builder: (context, _) {
        final unread = NotificationRepository.instance.unreadCount(
          _space,
          items,
        );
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
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 20,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Notifikasi',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.6,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  unread == 0
                      ? 'Semua pengingat sudah dibaca.'
                      : '$unread pengingat belum dibaca.',
                  style: const TextStyle(
                    fontSize: 14.5,
                    height: 1.5,
                    color: AppColors.body,
                  ),
                ),
                if (unread > 0) ...[
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: _markingAll ? null : () => _markAll(items),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 0,
                          vertical: 6,
                        ),
                        foregroundColor: AppColors.accentDeep,
                        textStyle: const TextStyle(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      child: _markingAll
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Tandai semua dibaca'),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                if (items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      'Belum ada notifikasi.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14, color: AppColors.body),
                    ),
                  )
                else
                  for (final item in items) ...[
                    _NotificationTile(
                      item: item,
                      read: NotificationRepository.instance.isRead(
                        _space,
                        item.id,
                      ),
                      onTap: () => _open(item),
                    ),
                    const SizedBox(height: 10),
                  ],
                const SizedBox(height: 8),
                const Text(
                  'Pengingat dihitung dari batas belanja, cicilan, tagihan, dan Plan terbaru. '
                  'Notifikasi sistem (di luar aplikasi) belum aktif.',
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.5,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({
    required this.item,
    required this.read,
    required this.onTap,
  });

  final AppNotification item;
  final bool read;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = switch (item.level) {
      AppNotificationLevel.danger => const _LevelStyle(
        icon: Icons.error_outline_rounded,
        foreground: AppColors.dangerDeep,
        background: AppColors.dangerSoft,
      ),
      AppNotificationLevel.warning => const _LevelStyle(
        icon: Icons.warning_amber_rounded,
        foreground: Color(0xFF92400E),
        background: Color(0xFFFEF3C7),
      ),
      AppNotificationLevel.info => const _LevelStyle(
        icon: Icons.notifications_none_rounded,
        foreground: AppColors.accentDeep,
        background: AppColors.softFill,
      ),
    };

    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: read ? AppColors.fieldBorder : AppColors.primary,
              width: read ? 1 : 1.6,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: style.background,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(style.icon, color: style.foreground, size: 23),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.title,
                            style: TextStyle(
                              fontSize: 14.5,
                              height: 1.35,
                              fontWeight: read
                                  ? FontWeight.w600
                                  : FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                        if (!read)
                          Container(
                            margin: const EdgeInsets.only(left: 8, top: 5),
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: AppColors.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.message,
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.5,
                        color: AppColors.body,
                      ),
                    ),
                    if (item.actionTab != null) ...[
                      const SizedBox(height: 6),
                      const Text(
                        'Ketuk untuk membuka',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.accentDeep,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LevelStyle {
  const _LevelStyle({
    required this.icon,
    required this.foreground,
    required this.background,
  });

  final IconData icon;
  final Color foreground;
  final Color background;
}
