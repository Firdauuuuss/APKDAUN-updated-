import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/detection.dart';

/// Mengelola riwayat deteksi (entitas `detections`) secara lokal pada
/// perangkat memakai SharedPreferences, sesuai keputusan penyimpanan
/// pada Laporan Tahap 2 bagian 4.1 ("riwayat tetap dapat dibaca saat
/// offline"). Data disimpan sebagai daftar JSON di bawah satu kunci.
///
/// Untuk kebutuhan produksi dengan data yang lebih besar, implementasi
/// ini dapat diganti dengan basis data lokal seperti sqflite tanpa
/// mengubah kontrak (method) kelas ini, karena UI hanya bergantung pada
/// [DetectionRepository], bukan pada SharedPreferences secara langsung.
class DetectionRepository {
  static const _kDetections = 'detections';

  Future<List<Detection>> getAll(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_kDetections) ?? [];
    final all = raw
        .map((e) => Detection.fromJson(jsonDecode(e) as Map<String, dynamic>))
        .where((d) => d.userId == userId)
        .toList();
    all.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return all;
  }

  Future<void> add(Detection detection) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_kDetections) ?? [];
    raw.add(jsonEncode(detection.toJson()));
    await prefs.setStringList(_kDetections, raw);
  }

  Future<void> delete(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_kDetections) ?? [];
    raw.removeWhere((e) {
      final map = jsonDecode(e) as Map<String, dynamic>;
      return map['id'] == id;
    });
    await prefs.setStringList(_kDetections, raw);
  }
}
