// Kumpulan exception kustom agar setiap lapisan (service, provider, UI)
// dapat menangani jenis galat secara spesifik, sesuai kebutuhan F-09 dan
// F-10 pada Laporan Tahap 1 (penanganan galat gambar, jaringan, dan
// keyakinan rendah pada hasil deteksi).

/// Gambar yang dipilih tidak valid (format tidak didukung atau berkas rusak).
class InvalidImageException implements Exception {
  final String message;
  const InvalidImageException(this.message);
  @override
  String toString() => message;
}

/// Permintaan ke ML API gagal karena masalah jaringan (offline, timeout,
/// atau galat pada server).
class MlApiException implements Exception {
  final String message;
  final int? statusCode;
  const MlApiException(this.message, {this.statusCode});
  @override
  String toString() => message;
}

/// Data masukan pengguna pada form tidak valid. Dipakai oleh validator
/// pada form login/registrasi apabila validasi perlu dilempar sebagai
/// exception (selain validasi inline pada [TextFormField]).
class ValidationException implements Exception {
  final String message;
  const ValidationException(this.message);
  @override
  String toString() => message;
}

/// Kredensial login salah atau email sudah terdaftar saat registrasi.
class AuthException implements Exception {
  final String message;
  const AuthException(this.message);
  @override
  String toString() => message;
}
