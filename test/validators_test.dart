import 'package:flutter_test/flutter_test.dart';
import 'package:daunsehat_app/ui/widgets/validators.dart';

/// Contoh pengujian unit untuk lapisan validasi masukan pengguna
/// (luaran Tahap 3 butir 6), terpisah dari widget sehingga dapat diuji
/// tanpa merender UI.
void main() {
  group('Validators.email', () {
    test('menolak email kosong', () {
      expect(Validators.email(''), isNotNull);
    });

    test('menolak format email tidak valid', () {
      expect(Validators.email('bukan-email'), isNotNull);
    });

    test('menerima email valid', () {
      expect(Validators.email('petani@contoh.com'), isNull);
    });
  });

  group('Validators.password', () {
    test('menolak kata sandi kurang dari 8 karakter', () {
      expect(Validators.password('abc123'), isNotNull);
    });

    test('menerima kata sandi 8 karakter atau lebih', () {
      expect(Validators.password('kataSandi123'), isNull);
    });
  });

  group('Validators.confirmPassword', () {
    test('menolak jika tidak sama dengan kata sandi asli', () {
      final validator = Validators.confirmPassword(() => 'kataSandi123');
      expect(validator('beda'), isNotNull);
    });

    test('menerima jika sama dengan kata sandi asli', () {
      final validator = Validators.confirmPassword(() => 'kataSandi123');
      expect(validator('kataSandi123'), isNull);
    });
  });
}
