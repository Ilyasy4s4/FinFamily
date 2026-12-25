import 'package:flutter/material.dart';

import '../data/auth_repository.dart';
import '../screens/main_shell.dart';
import '../screens/setup_screen.dart';

/// Tujuan setelah login/registrasi: akun baru ke Pengaturan Awal, akun lama
/// ke Beranda sesuai peran.
Widget postLoginScreenFor(AppUser user) =>
    user.setupDone ? const MainShell() : const SetupScreen();

/// Pindah ke layar pasca-login. [clearStack] dipakai alur Google dari layar
/// Daftar agar tombol Back tidak kembali ke form registrasi.
void goToPostLogin(
  BuildContext context,
  AppUser user, {
  bool clearStack = false,
}) {
  final route = MaterialPageRoute<void>(
    builder: (_) => postLoginScreenFor(user),
  );
  if (clearStack) {
    Navigator.of(context).pushAndRemoveUntil(route, (_) => false);
  } else {
    Navigator.of(context).pushReplacement(route);
  }
}
