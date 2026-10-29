import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/exceptions.dart';
import '../models/app_user.dart';

/// Lapisan layanan autentikasi (F-01).
///
/// Pada MVP ini akun disimpan secara lokal pada perangkat (bukan di
/// server) agar aplikasi dapat dijalankan dan didemonstrasikan tanpa
/// bergantung pada backend yang sebenarnya. Kata sandi tidak pernah
/// disimpan sebagai teks biasa - hanya hash SHA-256 dengan salt acak (NF-05), sesuai
/// keputusan pada Laporan Tahap 2 bagian 4.1. Ketika backend autentikasi
/// sudah tersedia, kelas ini dapat diganti dengan implementasi yang
/// memanggil REST API tanpa mengubah kode yang memanggilnya (ScanProvider/
/// AuthProvider hanya bergantung pada kontrak method di bawah ini).
class AuthService {
  static const _kUsersKey = 'registered_users';

  static const int _hashRounds = 10000;

  /// Hash lama (Tahap 3): SHA-256 polos tanpa salt. Hanya dipakai untuk
  /// memverifikasi akun lama; akun tersebut otomatis ditingkatkan saat login.
  String _legacyHash(String password) => sha256.convert(utf8.encode(password)).toString();

  /// Hash baru (Tahap 4): SHA-256 dengan salt acak per akun dan pengulangan.
  String _hash(String password, String salt) {
    var digest = sha256.convert(utf8.encode('$salt:$password'));
    for (var i = 0; i < _hashRounds; i++) {
      digest = sha256.convert([...digest.bytes, ...utf8.encode(salt)]);
    }
    return digest.toString();
  }

  String _newSalt() {
    final rnd = Random.secure();
    return base64Url.encode(List<int>.generate(16, (_) => rnd.nextInt(256)));
  }

  Future<Map<String, dynamic>> _readUsers() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kUsersKey);
    if (raw == null) return {};
    return jsonDecode(raw) as Map<String, dynamic>;
  }

  Future<void> _writeUsers(Map<String, dynamic> users) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kUsersKey, jsonEncode(users));
  }

  /// Mendaftarkan akun baru. Melempar [AuthException] jika email sudah
  /// terdaftar.
  Future<AppUser> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final users = await _readUsers();
    final key = email.toLowerCase().trim();
    if (users.containsKey(key)) {
      throw const AuthException('Email sudah terdaftar. Silakan masuk.');
    }

    final id = Random().nextInt(1 << 32).toString();
    final salt = _newSalt();
    users[key] = {
      'id': id,
      'name': name.trim(),
      'email': key,
      'salt': salt,
      'passwordHash': _hash(password, salt),
    };
    await _writeUsers(users);

    return AppUser(id: id, name: name.trim(), email: key);
  }

  /// Memvalidasi email & kata sandi. Melempar [AuthException] jika data
  /// tidak cocok (alur alternatif A1 pada skenario UC-02, Laporan Tahap 2).
  Future<AppUser> login({required String email, required String password}) async {
    final users = await _readUsers();
    final key = email.toLowerCase().trim();
    final data = users[key] as Map<String, dynamic>?;

    if (data == null) {
      throw const AuthException('Email atau kata sandi salah.');
    }

    final salt = data['salt'] as String?;
    if (salt == null) {
      // Akun lama tanpa salt: verifikasi dengan hash lama, lalu tingkatkan.
      if (data['passwordHash'] != _legacyHash(password)) {
        throw const AuthException('Email atau kata sandi salah.');
      }
      final newSalt = _newSalt();
      data['salt'] = newSalt;
      data['passwordHash'] = _hash(password, newSalt);
      users[key] = data;
      await _writeUsers(users);
    } else if (data['passwordHash'] != _hash(password, salt)) {
      throw const AuthException('Email atau kata sandi salah.');
    }

    return AppUser(
      id: data['id'] as String,
      name: data['name'] as String,
      email: data['email'] as String,
    );
  }

  /// Menghasilkan token sesi sederhana (bukan JWT sungguhan - lihat
  /// catatan README tentang batasan MVP).
  String generateToken(AppUser user) {
    final raw = '${user.id}-${DateTime.now().microsecondsSinceEpoch}';
    return base64Url.encode(utf8.encode(raw));
  }
}
