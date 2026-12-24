import 'package:flutter/material.dart';

import '../data/auth_repository.dart';
import '../services/google_auth_service.dart';
import '../theme/app_colors.dart';
import '../screens/main_shell.dart';
import '../screens/setup_screen.dart';

/// Pembatas "atau" di antara tombol utama dan tombol Google.
class OrDivider extends StatelessWidget {
  const OrDivider({super.key});

  @override
  Widget build(BuildContext context) {
    const line = Expanded(
      child: Divider(color: AppColors.fieldBorder, thickness: 1),
    );
    return const Row(
      children: [
        line,
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            'atau',
            style: TextStyle(fontSize: 13, color: AppColors.muted),
          ),
        ),
        line,
      ],
    );
  }
}

/// Tombol masuk/daftar dengan Google. Akun baru diarahkan ke Pengaturan Awal,
/// akun lama ke Beranda. Pembatalan tidak menampilkan pesan.
class GoogleSignInButton extends StatefulWidget {
  const GoogleSignInButton({super.key, required this.label});

  final String label;

  @override
  State<GoogleSignInButton> createState() => _GoogleSignInButtonState();
}

class _GoogleSignInButtonState extends State<GoogleSignInButton> {
  bool _isLoading = false;

  Future<void> _handlePressed() async {
    setState(() => _isLoading = true);
    try {
      final result = await GoogleAuthService.instance.signIn();
      if (!mounted || result == null) return;

      final user = AuthRepository.instance.signInWithGoogle(
        name: result.name,
        email: result.email,
      );
      if (!mounted) return;
      if (user == null) {
        _showMessage('Email ini sudah terdaftar. Masuk dengan password.');
        return;
      }

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(
          builder: (_) =>
              user.setupDone ? const MainShell() : const SetupScreen(),
        ),
        (route) => false,
      );
    } catch (_) {
      if (!mounted) return;
      _showMessage('Gagal masuk dengan Google. Coba lagi.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(26);
    return Container(
      height: 54,
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(color: AppColors.fieldBorder),
        color: Colors.white,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _isLoading ? null : _handlePressed,
          child: Center(
            child: _isLoading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        AppColors.primary,
                      ),
                    ),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(width: 15),
                      const _GoogleMark(),
                      const SizedBox(width: 12),
                      Text(
                        widget.label,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// Logo "G" Google sederhana, tanpa aset tambahan.
class _GoogleMark extends StatelessWidget {
  const _GoogleMark();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 20,
      height: 20,
      child: CustomPaint(painter: _GoogleMarkPainter()),
    );
  }
}

class _GoogleMarkPainter extends CustomPainter {
  const _GoogleMarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    final stroke = size.width * 0.18;

    final colors = [
      const Color(0xFF4285F4),
      const Color(0xFF34A853),
      const Color(0xFFFBBC05),
      const Color(0xFFEA4335),
    ];
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;

    for (var i = 0; i < 4; i++) {
      paint.color = colors[i];
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius - stroke / 2),
        (-0.5 + i) * 1.5708,
        1.5708,
        false,
        paint,
      );
    }

    paint
      ..style = PaintingStyle.fill
      ..color = colors[0];
    canvas.drawRect(
      Rect.fromLTWH(center.dx, center.dy - stroke / 2, radius, stroke),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
