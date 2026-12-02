import 'package:flutter/material.dart';

/// Kumpulan konstanta aplikasi. Nilai yang pada Laporan Tahap 2 ditandai
/// sebagai "usulan" (ambang keyakinan, timeout) dikumpulkan di sini agar
/// mudah disesuaikan sekali saja ketika model/API sebenarnya sudah siap.
class AppColors {
  AppColors._();

  static const Color primary = Color(0xFF2E7D32);
  static const Color primaryLight = Color(0xFFE3F1E1);
  static const Color background = Color(0xFFF5F8F3);
  static const Color warningBg = Color(0xFFFFF3CD);
  static const Color warningBorder = Color(0xFFF9A825);
  static const Color error = Color(0xFFC62828);
  static const Color errorBg = Color(0xFFFDECEA);
  static const Color textMuted = Color(0xFF5F6E62);
}

class AppConfig {
  AppConfig._();

  /// Alamat dasar layanan REST ML nyata (`POST /api/v1/predict`).
  /// Dapat diubah saat kompilasi melalui `--dart-define=ML_API_BASE_URL=...`
  /// atau saat runtime melalui menu Pengaturan Server ML di halaman Profil.
  static const String mlApiBaseUrl = String.fromEnvironment(
    'ML_API_BASE_URL',
    defaultValue: 'http://127.0.0.1:8000',
  );

  /// Ambang tingkat keyakinan minimum agar hasil deteksi dianggap layak
  /// ditampilkan sebagai diagnosis, bukan sekadar tebakan lemah (F-09).
  /// Nilai usulan dari Laporan Tahap 2, bagian 1.2.
  static const double confidenceThreshold = 0.70;

  /// Batas waktu permintaan ke ML API (F-10, NF-06).
  static const Duration requestTimeout = Duration(seconds: 30);

  /// Target ukuran gambar setelah kompresi, dalam byte (F-04, NF-07).
  static const int targetImageBytes = 1024 * 1024; // ~1 MB

  /// Sisi terpanjang gambar setelah di-resize saat kompresi.
  static const int maxImageDimension = 1024;
}
