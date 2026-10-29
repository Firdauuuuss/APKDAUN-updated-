import 'package:flutter/foundation.dart';

/// Pengatur perpindahan tab pada kerangka utama (MainShell) dari halaman
/// mana pun, misalnya tautan "Lihat semua" di Beranda atau tombol
/// "Riwayat" di halaman Hasil Deteksi.
///
/// Indeks tab: 0 Beranda, 1 Riwayat, 2 Pustaka, 3 Profil.
class ShellNavigation {
  ShellNavigation._();

  static const int tabBeranda = 0;
  static const int tabRiwayat = 1;
  static const int tabPustaka = 2;
  static const int tabProfil = 3;

  static final ValueNotifier<int?> request = ValueNotifier<int?>(null);

  static void goTo(int tabIndex) {
    // Nilai di-reset dulu agar permintaan ke tab yang sama tetap memicu listener.
    request.value = null;
    request.value = tabIndex;
  }
}
