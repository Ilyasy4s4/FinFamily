import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Latar khas FinFamily: krem hangat dengan pita oranye di sudut kanan atas,
/// gelembung lembut di tepi, serta ombak, matahari, dan rumah keluarga di
/// bagian bawah — seragam dengan halaman Login.
///
/// Semua digambar dengan vektor (tanpa aset gambar) supaya tetap tajam di
/// segala kepadatan layar.
///
/// - `illustrated: true` → versi penuh seperti halaman Login/Registrasi:
///   pita lebar dan ilustrasi rumah keluarga.
/// - `illustrated: false` (bawaan) → versi untuk layar berisi konten: pita
///   sudut lebih ramping dan ilustrasi rumah lebih redup, sehingga kartu dan
///   teks tetap menonjol.
class AppBackground extends StatelessWidget {
  const AppBackground({super.key, this.illustrated = false});

  final bool illustrated;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _AppBackgroundPainter(illustrated: illustrated),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _AppBackgroundPainter extends CustomPainter {
  const _AppBackgroundPainter({required this.illustrated});

  final bool illustrated;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;

    _paintTopRight(canvas, w, h);
    _paintSoftDetails(canvas, w, h);
    _paintBottom(canvas, w, h);
  }

  void _paintTopRight(Canvas canvas, double w, double h) {
    // Sapuan peach lembut di belakang pita oranye.
    final wash = Path()
      ..moveTo(w * 0.58, 0)
      ..lineTo(w, 0)
      ..lineTo(w, h * 0.145)
      ..cubicTo(w * 0.91, h * 0.155, w * 0.83, h * 0.130, w * 0.77, h * 0.085)
      ..cubicTo(w * 0.71, h * 0.045, w * 0.66, h * 0.020, w * 0.58, 0)
      ..close();
    canvas.drawPath(
      wash,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            AppColors.backdropWash,
            AppColors.backdropWash.withValues(alpha: 0.70),
            AppColors.backdropWash.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(Rect.fromLTWH(w * 0.58, 0, w * 0.42, h * 0.155)),
    );

    // Pita oranye di sudut kanan atas. Di layar konten pita diperkecil dan
    // ditempel ke sudut agar tidak menutupi tombol header.
    final ribbonScale = illustrated ? 1.0 : 0.68;
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, w, h));
    canvas.translate(w, 0);
    canvas.scale(ribbonScale);
    canvas.translate(-w, 0);

    final ribbon = Path()
      ..moveTo(w * 0.70, -h * 0.005)
      ..quadraticBezierTo(w * 0.85, h * 0.020, w * 1.01, h * 0.004)
      ..lineTo(w * 1.01, h * 0.100)
      ..cubicTo(w * 0.94, h * 0.135, w * 0.87, h * 0.125, w * 0.82, h * 0.095)
      ..cubicTo(
        w * 0.775,
        h * 0.065,
        w * 0.735,
        h * 0.030,
        w * 0.70,
        -h * 0.005,
      )
      ..close();
    canvas.drawPath(
      ribbon,
      Paint()
        ..shader = AppColors.ribbonGradient.createShader(
          Rect.fromLTWH(w * 0.70, 0, w * 0.31, h * 0.14),
        ),
    );
    canvas.restore();

    // Kotak kecil aksen hanya pada versi penuh (Login/Registrasi). Di layar
    // konten kotak ini dulu terlihat seperti sisa elemen di dekat tombol
    // header, jadi sengaja tidak digambar.
    if (illustrated) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(w - 60, h * 0.145, 18, 18),
          const Radius.circular(5),
        ),
        Paint()..color = AppColors.backdropAccent,
      );
    }
  }

  void _paintSoftDetails(Canvas canvas, double w, double h) {
    // Gelembung samar di tepi kanan.
    canvas.drawCircle(
      Offset(w * 1.03, h * 0.690),
      w * 0.115,
      Paint()..color = AppColors.backdropBubble.withValues(alpha: 0.65),
    );

    // Gelembung lembut di tepi kiri.
    canvas.drawCircle(
      Offset(-w * 0.045, h * 0.610),
      w * 0.085,
      Paint()..color = AppColors.backdropBubbleSoft.withValues(alpha: 0.85),
    );

    // Gelembung kecil transparan di kanan bawah.
    canvas.drawCircle(
      Offset(w * 0.985, h * 0.735),
      w * 0.055,
      Paint()..color = const Color(0xFFFCEBD9).withValues(alpha: 0.7),
    );
  }

  void _paintBottom(Canvas canvas, double w, double h) {
    // Langit peach hangat di balik ilustrasi rumah.
    final peach = Path()
      ..moveTo(w * 0.46, h * 1.02)
      ..cubicTo(w * 0.62, h * 0.965, w * 0.80, h * 0.940, w * 1.02, h * 0.870)
      ..lineTo(w * 1.02, h * 1.02)
      ..close();
    canvas.drawPath(peach, Paint()..color = AppColors.backdropSky);

    // Matahari besar yang lembut.
    canvas.drawCircle(
      Offset(w * 0.97, h * 0.935),
      w * 0.225,
      Paint()..color = AppColors.backdropSun.withValues(alpha: 0.85),
    );

    // Ombak krem.
    final creamWave = Path()
      ..moveTo(-w * 0.05, h * 1.02)
      ..lineTo(-w * 0.05, h * 0.945)
      ..cubicTo(w * 0.16, h * 0.905, w * 0.30, h * 0.965, w * 0.47, h * 0.978)
      ..cubicTo(w * 0.60, h * 0.988, w * 0.68, h * 1.000, w * 0.75, h * 1.02)
      ..close();
    canvas.drawPath(
      creamWave,
      Paint()..color = AppColors.backdropCreamWave.withValues(alpha: 0.90),
    );

    // Ombak oranye di sudut kiri bawah.
    final orangeWave = Path()
      ..moveTo(-w * 0.05, h * 1.02)
      ..lineTo(-w * 0.05, h * 0.985)
      ..cubicTo(w * 0.08, h * 0.952, w * 0.20, h * 0.955, w * 0.31, h * 0.988)
      ..quadraticBezierTo(w * 0.40, h * 1.012, w * 0.52, h * 1.02)
      ..close();
    canvas.drawPath(
      orangeWave,
      Paint()
        ..shader = AppColors.waveGradient.createShader(
          Rect.fromLTWH(0, h * 0.94, w * 0.55, h * 0.08),
        ),
    );

    _paintHouse(canvas, w, h);
  }

  void _paintHouse(Canvas canvas, double w, double h) {
    // Di layar konten ilustrasi rumah dibuat lebih redup agar tidak bersaing
    // dengan kartu dan teks di atasnya.
    final opacity = illustrated ? 1.0 : 0.72;

    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.020
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = AppColors.backdropHouseLine.withValues(alpha: opacity);

    // Atap.
    final roof = Path()
      ..moveTo(w * 0.615, h * 0.918)
      ..lineTo(w * 0.795, h * 0.845)
      ..quadraticBezierTo(w * 0.815, h * 0.837, w * 0.835, h * 0.845)
      ..lineTo(w * 1.015, h * 0.918);
    canvas.drawPath(roof, outline);

    // Cerobong asap.
    final chimney = Path()
      ..moveTo(w * 0.925, h * 0.888)
      ..lineTo(w * 0.925, h * 0.854)
      ..lineTo(w * 0.965, h * 0.854)
      ..lineTo(w * 0.965, h * 0.906);
    canvas.drawPath(chimney, outline);

    // Dinding.
    final walls = Path()
      ..moveTo(w * 0.655, h * 0.918)
      ..lineTo(w * 0.655, h * 1.010)
      ..lineTo(w * 0.975, h * 1.010)
      ..lineTo(w * 0.975, h * 0.918);
    canvas.drawPath(walls, outline);

    // Siluet keluarga di dalam rumah.
    final family = Paint()
      ..color = AppColors.backdropFamily.withValues(alpha: opacity);

    // Ayah.
    canvas.drawCircle(Offset(w * 0.735, h * 0.940), w * 0.030, family);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(w * 0.688, h * 0.968, w * 0.782, h * 1.032),
        Radius.circular(w * 0.046),
      ),
      family,
    );

    // Ibu.
    canvas.drawCircle(Offset(w * 0.865, h * 0.940), w * 0.030, family);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(w * 0.818, h * 0.968, w * 0.912, h * 1.032),
        Radius.circular(w * 0.046),
      ),
      family,
    );

    // Anak.
    canvas.drawCircle(Offset(w * 0.800, h * 0.970), w * 0.022, family);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(w * 0.766, h * 0.990, w * 0.834, h * 1.034),
        Radius.circular(w * 0.033),
      ),
      family,
    );
  }

  @override
  bool shouldRepaint(covariant _AppBackgroundPainter oldDelegate) =>
      oldDelegate.illustrated != illustrated;
}
