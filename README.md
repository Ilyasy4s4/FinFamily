# FinFamily (Flutter)

Aplikasi Capstone **FinFamily** untuk mengelola keuangan keluarga: Kepala
Keluarga/Pasangan mengatur batas belanja, mencatat transaksi, memantau anak,
mengelola Plan Masa Depan dan anggota keluarga; Anak melihat jatah pribadi,
mencatat pengeluaran, dan mengirim umpan balik.

**Anggota Kelompok 2:**

1. Muhammad Ilyas
2. Muhammad Asfa Rizanta
3. Gusti Rizqi Putra Hanif
4. Fauzy Aditiya Maki

## Fitur utama

- Autentikasi email/password dan **Login Google (Android)**.
- Pengaturan Awal keuangan (gaji, kebutuhan pokok, cicilan, tagihan rutin) →
  batas belanja bulanan + status Aman/Waspada/Merah/Melebihi.
- Beranda keluarga & anak, transaksi keluarga/pribadi Anak, pemasukan tambahan.
- **Plan Masa Depan**: rencana tabungan, setoran, saran akselerasi.
- **Analisis** keluarga/anak dan **Pantau Anak** untuk Kepala Keluarga.
- **Keluarga & undangan**: anggota, peran (Kepala/Pasangan/Anak), jatah Anak,
  kode undangan `SMART-xxxxx`, gabung/keluar keluarga.
- **Scan struk**: foto struk → OCR backend (mode demo/manual juga tersedia) →
  edit item → simpan idempoten.
- **Notifikasi** (dihitung backend dari kondisi keuangan) dan **Umpan Balik**.

## Struktur singkat

```text
lib/
├─ api/          # ApiClient HTTP + ApiException
├─ data/         # repository (auth, family, finance, transaction, plan, ...)
├─ models/       # model data
├─ screens/      # layar per fitur
├─ services/     # layanan pendukung (Google auth, budget, OCR demo)
├─ theme/ utils/ widgets/
config/
├─ dev.example.json   # contoh --dart-define-from-file
test/                 # unit + widget test
```

## Menjalankan

### 1. Backend & database

Ikuti `../finfamily-api/README.md`:

```bash
cd ../finfamily-api
docker compose up -d
npm install
# sesuaikan .env (minimal JWT_SECRET & GOOGLE_WEB_CLIENT_ID)
npm run start:dev
```

Backend berjalan di `http://localhost:3000/api/v1`.

### 2. Aplikasi Flutter

```bash
flutter pub get
Copy-Item config/dev.example.json config/dev.json   # sekali saja
flutter run --dart-define-from-file=config/dev.json
```

- `config/dev.json` (tidak ikut git) berisi `GOOGLE_WEB_CLIENT_ID`; samakan
  dengan nilai di `finfamily-api/.env`.
- Base URL API dipilih otomatis: Android emulator `http://10.0.2.2:3000/api/v1`,
  platform lain `http://localhost:3000/api/v1`. Untuk perangkat fisik/backend
  lain, tambahkan `"API_BASE_URL": "http://<ip-host>:3000/api/v1"` di
  `config/dev.json` atau jalankan dengan `--dart-define=API_BASE_URL=...`.
- Akun demo dari seed backend: `ilyas@gmail.com`, `siti.santoso@example.com`,
  `gusti@gmail.com` — password `Keluarga123`.

### Login Google (Android)

1. Salin `config/dev.example.json` menjadi `config/dev.json`, lalu isi
   `GOOGLE_WEB_CLIENT_ID` dengan Web OAuth Client ID yang sama dengan
   `GOOGLE_WEB_CLIENT_ID` di `.env` backend.
2. Jalankan aplikasi dengan
   `flutter run --dart-define-from-file=config/dev.json`.
3. Di Google Cloud Console, buat OAuth Client ID tipe **Android** dengan
   package name `com.example.finfamily` dan SHA-1 debug keystore:
   `keytool -list -v -keystore "%USERPROFILE%\.android\debug.keystore" -alias androiddebugkey -storepass android -keypass android`.
4. Tambahkan akun Google penguji bila OAuth consent screen masih mode testing.
5. Tombol Google hanya tampil di Android saat `GOOGLE_WEB_CLIENT_ID` terisi.

Catatan build Android di Windows: `android/gradle.properties` memuat
`kotlin.incremental=false` untuk menghindari bug cache Kotlin saat Pub Cache
berada di drive berbeda dari folder project. Ini hanya memengaruhi kecepatan
build, bukan aplikasi.

## Scan struk & layanan OCR

- Tanpa layanan OCR, gunakan **mode demo** (contoh struk langsung) atau input
  manual di layar Scan.
- Untuk membaca foto struk sungguhan, jalankan service Python di `../OCR`
  (lihat `../OCR/README.md`) dan isi `OCR_SERVICE_URL=http://127.0.0.1:5001/ocr`
  di `finfamily-api/.env`.
- Di Android, tombol **Ambil Foto Struk** membuka kamera langsung; tombol
  **Pilih dari Galeri** memilih foto yang sudah ada. Di Chrome/web, tombol
  berubah menjadi **Unggah Foto Struk** dan membuka pemilih file karena
  `image_picker` web tidak membuka kamera belakang.
- Jika penyimpanan gagal, pesan error tampil di atas tombol **Simpan** dan
  tombol bisa ditekan lagi dengan kunci idempotensi yang sama (tidak membuat
  transaksi ganda).

## Testing

```bash
flutter analyze
flutter test
```

- `test/*_test.dart` — unit/widget test mode fixture (tanpa jaringan) dan test
  integrasi remote (`family_remote_test.dart`, `remote_features_test.dart`)
  memakai `MockClient` untuk alur keluarga, Pantau Anak, umpan balik,
  notifikasi, dan scan/simpan struk.
- Mode fixture hanya aktif di test (`ApiClient.instance.fixtureMode = true`);
  aplikasi selalu memakai backend sungguhan (`fixtureMode = false`).
