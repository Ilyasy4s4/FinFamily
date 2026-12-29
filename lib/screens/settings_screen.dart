import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../data/auth_repository.dart';
import '../data/family_repository.dart';
import '../data/session.dart';
import '../theme/app_colors.dart';
import '../utils/rupiah.dart';
import '../utils/validators.dart';
import '../widgets/app_background.dart';
import '../widgets/app_text_field.dart';
import '../widgets/error_banner.dart';
import '../widgets/gradient_button.dart';
import 'feedback_screen.dart';
import 'income_screen.dart';
import 'login_screen.dart';
import 'setup_screen.dart';

/// Pengaturan akun dan keuangan keluarga.
///
/// Berisi profil, ubah nama/password, pintasan pengaturan keuangan dan
/// pemasukan tambahan (sesuai peran), umpan balik, info aplikasi, dan keluar.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _loggingOut = false;

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _editName() async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => _EditNameSheet(
        initialName: AuthRepository.instance.currentUser?.name ?? '',
      ),
    );
    if (saved == true && mounted) _snack('Nama berhasil diperbarui.');
  }

  Future<void> _changePassword() async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => const _ChangePasswordSheet(),
    );
    if (saved == true && mounted) _snack('Password berhasil diperbarui.');
  }

  Future<void> _openFinanceSetup() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const SetupScreen(editMode: true)),
    );
  }

  void _financeLockedInfo() {
    _snack('Hanya Kepala Keluarga yang dapat mengubah pengaturan keuangan.');
  }

  Future<void> _openIncome() async {
    final saved = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute<bool>(builder: (_) => const IncomeScreen()));
    if (saved == true && mounted) {
      _snack('Pemasukan tersimpan. Batas belanja diperbarui.');
    }
  }

  void _openFeedback() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const FeedbackScreen(showBack: true),
      ),
    );
  }

  void _showAbout() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Tentang FinFamily'),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'FinFamily membantu keluarga mencatat pengeluaran, mengatur '
              'batas belanja, dan merencanakan tabungan bersama.',
              style: TextStyle(fontSize: 14, height: 1.5, color: AppColors.body),
            ),
            SizedBox(height: 10),
            Text(
              'Dikembangkan sebagai proyek capstone.',
              style: TextStyle(fontSize: 14, height: 1.5, color: AppColors.body),
            ),
            SizedBox(height: 12),
            Text(
              'Versi 1.0.0',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmLogout() async {
    if (_loggingOut) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Keluar dari akun?'),
        content: const Text(
          'Kamu perlu masuk lagi untuk membuka FinFamily.',
          style: TextStyle(fontSize: 14, height: 1.5, color: AppColors.body),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.dangerDeep),
            child: const Text('Ya, Keluar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _loggingOut = true);
    await AuthRepository.instance.logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        AuthRepository.instance,
        FamilyRepository.instance,
      ]),
      builder: (context, _) => _buildContent(context),
    );
  }

  Widget _buildContent(BuildContext context) {
    final user = AuthRepository.instance.currentUser;
    final email = user?.email ?? Session.email;
    final name = (user?.name ?? AuthRepository.instance.nameOf(email)).trim();
    final first = name.isEmpty ? 'F' : name.split(' ').first;
    final initial = first.isEmpty ? 'F' : first[0].toUpperCase();
    final role = Session.role;
    final familyName =
        (user?.familyName.isNotEmpty ?? false
            ? user!.familyName
            : FamilyRepository.instance.familyNameOf(Session.spaceId)) ??
        '';
    final jatah = FamilyRepository.instance.jatahOf(email);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(child: AppBackground()),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 8, 22, 32),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 430),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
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
                      const SizedBox(height: 10),
                      const Text(
                        'Pengaturan',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.6,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Kelola akun dan preferensi keuanganmu.',
                        style: TextStyle(
                          fontSize: 14.5,
                          height: 1.5,
                          color: AppColors.body,
                        ),
                      ),
                      const SizedBox(height: 18),
                      _ProfileCard(
                        initial: initial,
                        name: name.isEmpty ? 'Pengguna FinFamily' : name,
                        email: email,
                        roleLabel: role.label,
                        familyName: familyName,
                      ),
                      const SizedBox(height: 22),
                      const _SectionTitle('Akun'),
                      const SizedBox(height: 8),
                      _SettingsCard(
                        children: [
                          _SettingsTile(
                            icon: Icons.badge_outlined,
                            title: 'Ubah nama',
                            subtitle: name.isEmpty ? '-' : name,
                            onTap: _editName,
                          ),
                          _SettingsTile(
                            icon: Icons.lock_outline_rounded,
                            title: 'Ubah password',
                            subtitle: 'Perbarui kata sandi akunmu',
                            onTap: _changePassword,
                          ),
                          _SettingsTile(
                            icon: Icons.mail_outline_rounded,
                            title: 'Email',
                            subtitle: email,
                            trailing: const Text(
                              'Tetap',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      const _SectionTitle('Keuangan'),
                      const SizedBox(height: 8),
                      _SettingsCard(
                        children: role == FamilyRole.anak
                            ? [
                                _SettingsTile(
                                  icon: Icons.savings_outlined,
                                  title: 'Jatah bulanan',
                                  subtitle:
                                      'Ditetapkan oleh Kepala Keluarga',
                                  trailing: Text(
                                    jatah > 0
                                        ? formatRupiah(jatah)
                                        : 'Belum ada',
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.accentDeep,
                                    ),
                                  ),
                                ),
                              ]
                            : [
                                _SettingsTile(
                                  icon: Icons.account_balance_wallet_outlined,
                                  title: 'Pengaturan Keuangan',
                                  subtitle: role == FamilyRole.kepala
                                      ? 'Gaji, kebutuhan, cicilan, dan pembagian batas belanja'
                                      : 'Hanya Kepala Keluarga yang dapat mengubah',
                                  trailing: role == FamilyRole.kepala
                                      ? null
                                      : const Icon(
                                          Icons.lock_outline_rounded,
                                          size: 20,
                                          color: AppColors.muted,
                                        ),
                                  onTap: role == FamilyRole.kepala
                                      ? _openFinanceSetup
                                      : _financeLockedInfo,
                                ),
                                _SettingsTile(
                                  icon: Icons.add_card_rounded,
                                  title: 'Pemasukan Tambahan',
                                  subtitle:
                                      'Catat pemasukan di luar gaji; langsung menambah saldo',
                                  onTap: _openIncome,
                                ),
                              ],
                      ),
                      const SizedBox(height: 22),
                      const _SectionTitle('Bantuan'),
                      const SizedBox(height: 8),
                      _SettingsCard(
                        children: [
                          _SettingsTile(
                            icon: Icons.chat_bubble_outline_rounded,
                            title: 'Umpan Balik',
                            subtitle: 'Kirim saran dan ulasan untuk FinFamily',
                            onTap: _openFeedback,
                          ),
                          _SettingsTile(
                            icon: Icons.info_outline_rounded,
                            title: 'Tentang FinFamily',
                            subtitle: 'Info aplikasi dan versi',
                            onTap: _showAbout,
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      OutlinedButton.icon(
                        onPressed: _loggingOut ? null : _confirmLogout,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                          foregroundColor: AppColors.dangerDeep,
                          backgroundColor: AppColors.card,
                          side: const BorderSide(
                            color: AppColors.danger,
                            width: 1.3,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(22),
                          ),
                          textStyle: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        icon: _loggingOut
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.dangerDeep,
                                ),
                              )
                            : const Icon(Icons.logout_rounded, size: 20),
                        label: Text(_loggingOut ? 'Keluar...' : 'Keluar'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.initial,
    required this.name,
    required this.email,
    required this.roleLabel,
    required this.familyName,
  });

  final String initial;
  final String name;
  final String email;
  final String roleLabel;
  final String familyName;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: AppColors.fieldBorder),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14C2410C),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 62,
            height: 62,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: AppColors.logoGradient,
              border: Border.all(color: Colors.white, width: 2.5),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x26C2410C),
                  blurRadius: 10,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Text(
              initial,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, color: AppColors.body),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _Badge(
                      text: roleLabel,
                      background: AppColors.softFill,
                      foreground: AppColors.accentDeep,
                    ),
                    if (familyName.isNotEmpty)
                      _Badge(
                        text: familyName,
                        background: AppColors.background,
                        foreground: AppColors.body,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
    required this.text,
    required this.background,
    required this.foreground,
  });

  final String text;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: foreground,
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        label.toUpperCase(),
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.9,
          color: AppColors.muted,
        ),
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.fieldBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0)
                const Divider(
                  height: 1,
                  thickness: 1,
                  color: AppColors.fieldBorder,
                  indent: 68,
                ),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final sub = subtitle;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: AppColors.softFill,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, size: 21, color: AppColors.accentDeep),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  if (sub != null && sub.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      sub,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        height: 1.35,
                        color: AppColors.body,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 8),
              trailing!,
            ] else if (onTap != null)
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.muted,
              ),
          ],
        ),
      ),
    );
  }
}

class _EditNameSheet extends StatefulWidget {
  const _EditNameSheet({required this.initialName});

  final String initialName;

  @override
  State<_EditNameSheet> createState() => _EditNameSheetState();
}

class _EditNameSheetState extends State<_EditNameSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await AuthRepository.instance.updateProfile(_name.text.trim());
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.message;
      });
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          22,
          22,
          22,
          22 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Ubah Nama',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Nama ini tampil di sapaan beranda dan daftar anggota keluarga.',
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.45,
                    color: AppColors.body,
                  ),
                ),
                const SizedBox(height: 16),
                AppTextField(
                  label: 'Nama',
                  hint: 'Nama tampilan',
                  controller: _name,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _save(),
                  validator: (value) {
                    final text = value?.trim() ?? '';
                    if (text.isEmpty) return 'Nama wajib diisi';
                    if (text.length > 100) return 'Nama maksimal 100 karakter';
                    return null;
                  },
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  ErrorBanner(message: _error!),
                ],
                const SizedBox(height: 18),
                GradientButton(
                  label: 'Simpan Nama',
                  isLoading: _saving,
                  onPressed: _save,
                ),
                TextButton(
                  onPressed: _saving
                      ? null
                      : () => Navigator.of(context).pop(false),
                  child: const Text('Batal'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ChangePasswordSheet extends StatefulWidget {
  const _ChangePasswordSheet();

  @override
  State<_ChangePasswordSheet> createState() => _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends State<_ChangePasswordSheet> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await AuthRepository.instance.changePassword(
        currentPassword: _current.text,
        newPassword: _next.text,
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.message;
      });
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          22,
          22,
          22,
          22 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Ubah Password',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Masukkan password saat ini, lalu password baru minimal 8 karakter.',
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.45,
                    color: AppColors.body,
                  ),
                ),
                const SizedBox(height: 16),
                AppTextField(
                  label: 'Password saat ini',
                  hint: 'Masukkan password saat ini',
                  controller: _current,
                  obscure: true,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.password],
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Password saat ini wajib diisi';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                AppTextField(
                  label: 'Password baru',
                  hint: 'Minimal 8 karakter',
                  controller: _next,
                  obscure: true,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.newPassword],
                  validator: (value) {
                    final text = value ?? '';
                    if (text.isEmpty) return 'Password baru wajib diisi';
                    if (text.length < 8) {
                      return 'Password baru minimal 8 karakter';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                AppTextField(
                  label: 'Konfirmasi password baru',
                  hint: 'Ulangi password baru',
                  controller: _confirm,
                  obscure: true,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.newPassword],
                  onFieldSubmitted: (_) => _save(),
                  validator: (value) =>
                      Validators.confirmPassword(value, _next.text),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  ErrorBanner(message: _error!),
                ],
                const SizedBox(height: 18),
                GradientButton(
                  label: 'Simpan Password',
                  isLoading: _saving,
                  onPressed: _save,
                ),
                TextButton(
                  onPressed: _saving
                      ? null
                      : () => Navigator.of(context).pop(false),
                  child: const Text('Batal'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
