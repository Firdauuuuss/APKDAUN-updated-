import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:math';

import 'package:http/http.dart' as http;

import '../core/constants.dart';
import '../core/exceptions.dart';

/// Hasil mentah yang dikembalikan ML API, sebelum dicocokkan dengan data
/// penjelasan & rekomendasi di [DiseaseRepository]. Bentuknya mengikuti
/// rancangan kontrak API pada Laporan Tahap 1 / pemetaan pada Tahap 2
/// bagian 4.4: `status`, `prediction.label`, `prediction.confidence`,
/// `model_version`.
class MlPredictionResult {
  final String labelApi;
  final double confidence;
  final String modelVersion;

  const MlPredictionResult({
    required this.labelApi,
    required this.confidence,
    required this.modelVersion,
  });

  factory MlPredictionResult.fromJson(Map<String, dynamic> json) {
    final prediction = json['prediction'] as Map<String, dynamic>;
    return MlPredictionResult(
      labelApi: prediction['label'] as String,
      confidence: (prediction['confidence'] as num).toDouble(),
      modelVersion: json['model_version'] as String? ?? 'unknown',
    );
  }
}

/// Kontrak layanan deteksi penyakit daun melalui ML API (F-06).
///
/// Dibuat sebagai abstract class agar [ScanProvider] tidak bergantung
/// pada implementasi tertentu (mock atau REST sungguhan) - hanya pada
/// kontrak ini. Lihat [MockMlApiService] dan [RestMlApiService] di bawah.
abstract class MlApiService {
  Future<MlPredictionResult> predict({required Uint8List imageBytes, required String fileName, String? plantId});
}

/// Implementasi sungguhan yang memanggil ML API melalui HTTP multipart,
/// mengikuti rancangan kontrak `POST /api/v1/predict` pada Laporan
/// Tahap 1. Dipakai setelah backend ML tersedia - lihat `lib/app.dart`
/// untuk cara menukar [MockMlApiService] dengan kelas ini.
class RestMlApiService implements MlApiService {
  final String baseUrl;
  final http.Client _client;

  RestMlApiService({this.baseUrl = AppConfig.mlApiBaseUrl, http.Client? client})
      : _client = client ?? http.Client();

  @override
  Future<MlPredictionResult> predict({required Uint8List imageBytes, required String fileName, String? plantId}) async {
    try {
      final uri = Uri.parse('$baseUrl/api/v1/predict');
      final request = http.MultipartRequest('POST', uri)
        ..files.add(http.MultipartFile.fromBytes('image', imageBytes, filename: fileName));
      if (plantId != null) request.fields['plant_id'] = plantId;

      final streamed = await _client.send(request).timeout(AppConfig.requestTimeout);
      final response = await http.Response.fromStream(streamed);

      if (response.statusCode == 400 || response.statusCode == 415) {
        throw InvalidImageException(
          'Gambar ditolak oleh server (kode ${response.statusCode}).',
        );
      }
      if (response.statusCode >= 500) {
        throw MlApiException(
          'Server sedang bermasalah. Coba lagi beberapa saat.',
          statusCode: response.statusCode,
        );
      }
      if (response.statusCode != 200) {
        throw MlApiException(
          'Permintaan gagal (kode ${response.statusCode}).',
          statusCode: response.statusCode,
        );
      }

      final body = jsonDecode(response.body) as Map<String, dynamic>;
      if (body['status'] != 'success') {
        throw const MlApiException('Server tidak dapat memproses gambar ini.');
      }
      return MlPredictionResult.fromJson(body);
    } on SocketException {
      throw const MlApiException('Tidak ada koneksi internet.');
    } on TimeoutException {
      throw const MlApiException('Permintaan melebihi batas waktu.');
    }
  }
}

/// Implementasi tiruan (mock) yang dipakai selama ML API sungguhan belum
/// tersedia, agar fitur utama aplikasi (F-06 sampai F-09) tetap dapat
/// didemonstrasikan secara end-to-end pada MVP ini. Perilakunya dibuat
/// menyerupai REST API sungguhan: ada jeda (simulasi latensi jaringan)
/// dan keluaran berbentuk [MlPredictionResult] yang sama persis dengan
/// yang akan dikembalikan oleh [RestMlApiService].
class MockMlApiService implements MlApiService {
  final Random _random = Random();

  /// Daftar label yang "dikenali" model, dipasangkan dengan kemungkinan
  /// kemunculan dasar agar hasil bervariasi tiap percobaan.
  static const _labels = [
    'Tomato_Late_blight',
    'Tomato_healthy',
    'Pepper_Bacterial_spot',
    'Pepper_healthy',
    'Rice_Blast',
    'Rice_healthy',
    'Mango_Anthracnose',
    'Mango_healthy',
  ];

  @override
  Future<MlPredictionResult> predict({required Uint8List imageBytes, required String fileName, String? plantId}) async {
    // Simulasi latensi jaringan ke server ML (lihat F-06, halaman Memproses).
    await Future.delayed(const Duration(milliseconds: 1600));

    // Simulasi sesekali gagal (offline/server error) agar alur Galat
    // Jaringan (F-10) dapat didemonstrasikan - sekitar 1 dari 12 kali.
    if (_random.nextInt(12) == 0) {
      throw const MlApiException('Tidak ada koneksi internet.');
    }

    // Pilih label yang sesuai jenis tanaman bila diketahui, agar hasil
    // tetap relevan dengan tanaman yang dipilih pengguna.
    final candidates = plantId == null
        ? _labels
        : _labels.where((l) => l.toLowerCase().startsWith(_plantPrefix(plantId))).toList();
    final pool = candidates.isEmpty ? _labels : candidates;
    final label = pool[_random.nextInt(pool.length)];

    // Simulasi sesekali keyakinan rendah (F-09) - sekitar 1 dari 5 kali.
    final confidence = _random.nextInt(5) == 0
        ? 0.40 + _random.nextDouble() * 0.25 // 40%-65%
        : 0.80 + _random.nextDouble() * 0.19; // 80%-99%

    return MlPredictionResult(
      labelApi: label,
      confidence: double.parse(confidence.toStringAsFixed(2)),
      modelVersion: '0.1.0-mock',
    );
  }

  String _plantPrefix(String plantId) {
    switch (plantId) {
      case 'tomat':
        return 'tomato';
      case 'cabai':
        return 'pepper';
      case 'padi':
        return 'rice';
      case 'mangga':
        return 'mango';
      default:
        return '';
    }
  }
}
