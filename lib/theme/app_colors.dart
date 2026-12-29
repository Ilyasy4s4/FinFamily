import 'package:flutter/material.dart';

/// Central palette for the FinFamily look & feel.
abstract final class AppColors {
  static const background = Color(0xFFFFF9F2);

  /// Permukaan kartu: putih hangat, bukan putih murni, supaya menyatu dengan
  /// latar krem. Putih murni tetap dipakai untuk teks/ikon di atas oranye.
  static const card = Color(0xFFFFFCF8);

  static const primary = Color(0xFFF97316);
  static const primaryDeep = Color(0xFFEE6A0A);
  static const primarySoft = Color(0xFFFBB26D);

  static const ink = Color(0xFF241B13);
  static const body = Color(0xFF6F665E);
  static const muted = Color(0xFF938A82);
  static const hint = Color(0xFFA9A099);
  static const fieldBorder = Color(0xFFEADFD4);
  static const danger = Color(0xFFD94A38);

  // Warna tambahan dari desain PDF (UI Design).
  static const accentDeep = Color(0xFFC2410C); // tombol, link "Daftar"/"Masuk"
  static const softFill = Color(0xFFFFE9D2); // kotak info
  static const dangerSoft = Color(0xFFFDE2E2); // banner error
  static const dangerDeep = Color(0xFF9B1C1C); // teks error

  static const buttonGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFFFCAE64), Color(0xFFF97316)],
  );

  /// Gradien tombol utama pada desain PDF (oranye tua, teks putih).
  static const buttonDeepGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFFD9530F), Color(0xFFC2410C)],
  );

  static const logoGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFBA23F), Color(0xFFEE6A0A)],
  );

  // ===== Palet latar bergaya halaman Login (lihat AppBackground) =====
  // Dipakai bersama oleh semua layar supaya bahasa visualnya seragam.
  static const surface = Color(0xFFFFFDF9); // nav bar & permukaan hangat
  static const backdropWash = Color(0xFFFCE7D0); // sapuan peach pita kanan atas
  static const backdropAccent = Color(0xFFF8AE68); // kotak kecil aksen
  static const backdropBubble = Color(0xFFFBE4CD); // gelembung kanan
  static const backdropBubbleSoft = Color(0xFFFDEEE0); // gelembung kiri
  static const backdropSky = Color(0xFFFCE9D6); // langit peach bawah
  static const backdropSun = Color(0xFFFBE2C8); // matahari lembut
  static const backdropCreamWave = Color(0xFFFDE2C8); // ombak krem
  static const backdropHouseLine = Color(0xFFF9D6B2); // garis rumah
  static const backdropFamily = Color(0xFFFFF8F0); // siluet keluarga

  /// Pita oranye di sudut kanan atas (login → layar lain).
  static const ribbonGradient = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [Color(0xFFF5871F), Color(0xFFF9AE63)],
  );

  /// Ombak oranye di sudut kiri bawah.
  static const waveGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFBBE83), Color(0xFFF4761A)],
  );
}
