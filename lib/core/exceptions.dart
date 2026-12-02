// Kumpulan exception kustom agar setiap lapisan (service, provider, UI)
// dapat menangani jenis galat secara spesifik, sesuai kebutuhan F-09,
// F-10, dan perbaikan E-02 (penolakan foto bukan daun / tanaman tidak cocok).

/// Gambar yang dipilih tidak valid (format tidak didukung, berkas rusak,
/// objek bukan daun, atau tanaman tidak sesuai pilihan pengguna).
class InvalidImageException implements Exception {
  final String message;
  final String? errorCode;

  const InvalidImageException(this.message, {this.errorCode});

  @override
  String toString() => message;
}

/// Permintaan ke ML API gagal karena masalah jaringan (offline, timeout,
/// atau galat pada server).
class MlApiException implements Exception {
  final String message;
  final int? statusCode;
  final bool isTimeout;
  final bool isOffline;
  final bool isServerError;

  const MlApiException(
    this.message, {
    this.statusCode,
    this.isTimeout = false,
    this.isOffline = false,
    this.isServerError = false,
  });

  @override
  String toString() => message;
}

/// Data masukan pengguna pada form tidak valid.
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
