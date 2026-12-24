# Plan: Implementasi FinFamily Fase 0 + Fase 1 (Sesuai PRD)

Dokumen rencana kerja perbaikan baseline (Fase 0) dan penambahan label kondisi keuangan dewasa (Fase 1) berdasarkan dokumen PRD (`docs/backend/PRD-FinFamily.md`).

---

## 1. Fase 0: Higiene Baseline & Core Fixes

### 1.1 Perbaikan Fixture & Sinkronisasi Email Test
- **`test/notification_test.dart`:**
  - Tambah required argument `startDate: DateTime(2026, 1, 1)` pada konstruktor fixture `Plan` baris 56.
  - Ganti login `ilyas@example.com` menjadi `ilyas@gmail.com`.
- **`test/plan_test.dart`:**
  - Tambah required argument `startDate: DateTime(2026, 1, 1)` pada helper `_plan()` baris 14.
  - Ganti login `ilyas@example.com` menjadi `ilyas@gmail.com`.
- **`test/home_test.dart`:**
  - Ganti email login `ilyas@example.com` menjadi `ilyas@gmail.com`.
- **`test/transaction_test.dart`:**
  - Ganti `_ilyas = 'ilyas@example.com'` menjadi `_ilyas = 'ilyas@gmail.com'`.
- **`test/setup_test.dart`:**
  - Ganti `ilyas@example.com` menjadi `ilyas@gmail.com` pada pengujian mode sunting.
- **`test/analysis_test.dart`:**
  - Ganti `ilyas@example.com` menjadi `ilyas@gmail.com`.
  - Sesuaikan ekspektasi teks total dan banner tautan plan agar sesuai dengan status transaksi seed bulan berjalan.
- **`test/family_test.dart`:**
  - Perbarui ekspektasi jumlah tab anak dari `3` menjadi `4` (GAB_021 dan ROL_010).
  - Perbaiki finder `find.text('Waspada 70%')` yang ambigu di `ChildHomeScreen` menggunakan finder bertarget spesifik.

### 1.2 Perbaikan Overflow UI 360 px (UI-01, R3)
- **`lib/widgets/category_selector.dart`:**
  - Bungkus `Row` atau teks label chip dengan `Flexible` / `FittedBox` atau sesuaikan padding agar tidak overflow di lebar 360 px.
- **`lib/widgets/google_sign_in_button.dart`:**
  - Bungkus label teks dengan `Flexible` dan `overflow: TextOverflow.ellipsis` agar muat pada container sempit.
- **`lib/screens/transaction_screen.dart`:**
  - Bungkus label switch mode `Input Manual` / `Scan Struk` dengan `Flexible` / `FittedBox`.
- **`lib/screens/receipt_confirm_screen.dart`:**
  - Sesuaikan baris `Total` dan nominal dengan `Flexible` / `FittedBox`.

### 1.3 Core Logic & Fitur Tambahan (AUTH-03, FAM-09, A10, A3)
- **Login Ulang Google (`AUTH-03`):**
  - Di `lib/data/auth_repository.dart`, perbarui method `signInWithGoogle`:
    - Jika email sudah ada dengan `isGoogle == true`, izinkan masuk kembali (`currentUser = user; return user;`).
    - Jika email sudah ada dengan `isGoogle == false`, tolak.
  - Di `test/google_auth_test.dart`, sesuaikan tes login ulang Google.
- **Pembatalan Undangan (`FAM-09`):**
  - Di `lib/data/family_repository.dart`, tambahkan method `cancelInvite(String owner, String code)`.
  - Di `lib/screens/family_screen.dart`, sediakan UI daftar undangan aktif milik Kepala Keluarga beserta tombol batalkan.
- **Fitur Hapus Plan (`A10`):**
  - Di `lib/data/plan_repository.dart`, tambahkan method `remove(String email, String planId)`.
  - Di `lib/screens/plan_screen.dart`, tambahkan opsi hapus plan via dialog konfirmasi.
- **Kunci UI Anak (`A3`):**
  - Pastikan pengguna dengan peran `FamilyRole.anak` selalu menggunakan 4 tab khusus anak di `MainShell`.

---

## 2. Fase 1: Label Kondisi Keuangan Dewasa (COND_001–COND_003, ANL-04, UI-04)

### 2.1 Model & Ekstensi
- Di `lib/models/financial_insight.dart`:
  - Tambahkan ekstensi `FinancialConditionX` dengan getter `String get label`:
    - `FinancialCondition.aman` → `'Aman'`
    - `FinancialCondition.cukup` → `'Cukup'`
    - `FinancialCondition.kritis` → `'Kritis'`
    - `FinancialCondition.overleveraged` → `'Beban berlebih'`

### 2.2 Komponen UI Kartu Saran
- Di `lib/widgets/financial_insight_card.dart`:
  - Tambahkan parameter `bool showCondition = false`.
  - Saat `showCondition == true`, tampilkan chip badge kondisi keuangan di samping judul rekomendasi.

### 2.3 Integrasi Layar Dewasa
- **`lib/screens/home_screen.dart`:**
  - Berikan nilai `showCondition: true` pada `FinancialInsightCard`.
- **`lib/screens/analysis_screen.dart`:**
  - Tambahkan kartu insight keuangan dengan `showCondition: true` untuk peran Kepala & Pasangan.
- **Layar Anak (`ChildHomeScreen` & `ChildAnalysisScreen`):**
  - Pastikan label kondisi tidak ditampilkan pada antarmuka anak.

### 2.4 Pengujian Kepatuhan (Acceptance Criteria Baru)
- Buat file tes baru atau tambahkan suite pengujian:
  - `COND_001`: Label `"Beban berlebih"` muncul untuk kondisi `overleveraged`.
  - `COND_002`: Label kondisi tidak muncul pada layar anak.
  - `COND_003`: Label `"Cukup"` muncul untuk data seed Ilyas (biaya tetap 68,75% dari gaji).

---

## 3. Langkah Verifikasi
1. Jalankan `flutter analyze` dan pastikan tidak ada error maupun warning.
2. Jalankan `flutter test` dan pastikan seluruh test suite (unit test dan widget test) berstatus hijau (pass).
