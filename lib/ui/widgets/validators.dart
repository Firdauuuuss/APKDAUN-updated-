/// Kumpulan fungsi validasi masukan pengguna (luaran Tahap 3 butir 6),
/// dipakai sebagai `validator` pada [TextFormField] di halaman Login dan
/// Registrasi. Dipisahkan dari widget agar aturan validasi mudah diuji
/// dan tidak terduplikasi di beberapa halaman.
class Validators {
  Validators._();

  static final RegExp _emailPattern = RegExp(r'^[\w\.\-]+@[\w\-]+\.[a-zA-Z]{2,}$');

  static String? required(String? value, {String field = 'Bidang ini'}) {
    if (value == null || value.trim().isEmpty) {
      return '$field tidak boleh kosong.';
    }
    return null;
  }

  static String? email(String? value) {
    final requiredError = required(value, field: 'Email');
    if (requiredError != null) return requiredError;
    if (!_emailPattern.hasMatch(value!.trim())) {
      return 'Format email tidak valid.';
    }
    return null;
  }

  static String? password(String? value) {
    final requiredError = required(value, field: 'Kata sandi');
    if (requiredError != null) return requiredError;
    if (value!.length < 8) {
      return 'Kata sandi minimal 8 karakter.';
    }
    return null;
  }

  static String? Function(String?) confirmPassword(String Function() getPassword) {
    return (value) {
      if (value == null || value.isEmpty) {
        return 'Ulangi kata sandi Anda.';
      }
      if (value != getPassword()) {
        return 'Kata sandi tidak sama.';
      }
      return null;
    };
  }
}
