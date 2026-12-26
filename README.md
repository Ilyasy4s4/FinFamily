Project Capstone FinFamily

Anggota Kelompok 2:
1. Muhammad Ilyas
2. Muhammad Asfa Rizanta
3. Gusti Rizqi Putra Hanif
4. Fauzy Aditiya Maki

# finfamily

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Login Google (Android)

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

c1a9454 (pertama)


