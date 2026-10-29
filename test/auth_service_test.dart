import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:daunsehat_app/core/exceptions.dart';
import 'package:daunsehat_app/services/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Pengujian AuthService (F-01, NF-05) tanpa UI: registrasi, login,
/// penolakan data salah, email ganda, hash ber-salt, dan peningkatan
/// akun lama (hash SHA-256 tanpa salt dari Tahap 3).
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('registrasi lalu login dengan data benar berhasil', () async {
    final service = AuthService();
    await service.register(name: 'Slamet', email: 'slamet@email.com', password: 'kataSandi123');
    final user = await service.login(email: 'slamet@email.com', password: 'kataSandi123');
    expect(user.name, 'Slamet');
    expect(user.email, 'slamet@email.com');
  });

  test('login dengan kata sandi salah ditolak', () async {
    final service = AuthService();
    await service.register(name: 'Slamet', email: 'slamet@email.com', password: 'kataSandi123');
    expect(
      () => service.login(email: 'slamet@email.com', password: 'salah-salah'),
      throwsA(isA<AuthException>()),
    );
  });

  test('login dengan email belum terdaftar ditolak', () async {
    final service = AuthService();
    expect(
      () => service.login(email: 'tidakada@email.com', password: 'kataSandi123'),
      throwsA(isA<AuthException>()),
    );
  });

  test('registrasi email yang sama dua kali ditolak', () async {
    final service = AuthService();
    await service.register(name: 'A', email: 'a@email.com', password: 'kataSandi123');
    expect(
      () => service.register(name: 'B', email: 'A@email.com', password: 'kataSandi456'),
      throwsA(isA<AuthException>()),
    );
  });

  test('kata sandi tidak tersimpan sebagai teks biasa dan memakai salt berbeda', () async {
    final service = AuthService();
    await service.register(name: 'A', email: 'a@email.com', password: 'kataSandi123');
    await service.register(name: 'B', email: 'b@email.com', password: 'kataSandi123');

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('registered_users')!;
    expect(raw.contains('kataSandi123'), isFalse);

    final users = jsonDecode(raw) as Map<String, dynamic>;
    final a = users['a@email.com'] as Map<String, dynamic>;
    final b = users['b@email.com'] as Map<String, dynamic>;
    expect(a['salt'], isNot(b['salt']));
    expect(a['passwordHash'], isNot(b['passwordHash']));
  });

  test('akun lama tanpa salt tetap bisa login dan ditingkatkan', () async {
    final legacyHash = sha256.convert(utf8.encode('kataSandi123')).toString();
    SharedPreferences.setMockInitialValues({
      'registered_users': jsonEncode({
        'lama@email.com': {
          'id': '1',
          'name': 'Lama',
          'email': 'lama@email.com',
          'passwordHash': legacyHash,
        },
      }),
    });

    final service = AuthService();
    final user = await service.login(email: 'lama@email.com', password: 'kataSandi123');
    expect(user.name, 'Lama');

    final prefs = await SharedPreferences.getInstance();
    final users = jsonDecode(prefs.getString('registered_users')!) as Map<String, dynamic>;
    final data = users['lama@email.com'] as Map<String, dynamic>;
    expect(data['salt'], isNotNull);
    expect(data['passwordHash'], isNot(legacyHash));

    // Setelah ditingkatkan, login tetap berhasil.
    final again = await service.login(email: 'lama@email.com', password: 'kataSandi123');
    expect(again.id, '1');
  });
}
