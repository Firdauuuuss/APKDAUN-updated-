import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../core/constants.dart';
import '../core/exceptions.dart';
import '../data/api_config_repository.dart';

/// Hasil mentah yang dikembalikan ML API, sebelum dicocokkan dengan data
/// penjelasan & rekomendasi di [DiseaseRepository].
class MlPredictionResult {
  final String labelApi;
  final double confidence;
  final String modelVersion;
  final double? latencyMs;
  final double? serverInferenceMs;

  const MlPredictionResult({
    required this.labelApi,
    required this.confidence,
    required this.modelVersion,
    this.latencyMs,
    this.serverInferenceMs,
  });

  factory MlPredictionResult.fromJson(
    Map<String, dynamic> json, {
    double? latencyMs,
  }) {
    final prediction = json['prediction'] as Map<String, dynamic>;
    return MlPredictionResult(
      labelApi: prediction['label'] as String,
      confidence: (prediction['confidence'] as num).toDouble(),
      modelVersion: json['model_version'] as String? ?? 'unknown',
      latencyMs: latencyMs,
      serverInferenceMs: (json['inference_ms'] as num?)?.toDouble(),
    );
  }
}

/// Kontrak layanan deteksi penyakit daun melalui ML API (F-06).
abstract class MlApiService {
  Future<MlPredictionResult> predict({
    required Uint8List imageBytes,
    required String fileName,
    String? plantId,
  });
}

/// Implementasi produksi yang memanggil layanan REST Machine Learning nyata
/// melalui HTTP multipart `POST /api/v1/predict`, dilengkapi pengukuran
/// latensi aktual (Stopwatch) serta pembacaan kode galat domain (E-02:
/// bukan daun / tanaman tidak cocok) dan ketahanan jaringan (TC-21–TC-23).
class RestMlApiService implements MlApiService {
  final String? baseUrlOverride;
  final ApiConfigRepository _configRepository;
  final http.Client _client;
  final Duration timeout;
  final Map<String, String> extraHeaders;

  RestMlApiService({
    String? baseUrl,
    ApiConfigRepository? configRepository,
    http.Client? client,
    this.timeout = AppConfig.requestTimeout,
    this.extraHeaders = const {},
  })  : baseUrlOverride = baseUrl,
        _configRepository = configRepository ?? ApiConfigRepository(),
        _client = client ?? http.Client();

  Future<String> _resolveBaseUrl() async {
    if (baseUrlOverride != null && baseUrlOverride!.trim().isNotEmpty) {
      final cleaned = baseUrlOverride!.trim();
      return cleaned.endsWith('/')
          ? cleaned.substring(0, cleaned.length - 1)
          : cleaned;
    }
    return _configRepository.getBaseUrl();
  }

  /// Mengecek ketersediaan endpoint `/api/v1/health` pada server ML.
  Future<Map<String, dynamic>> checkHealth() async {
    final resolvedBase = await _resolveBaseUrl();
    final uri = Uri.parse('$resolvedBase/api/v1/health');
    try {
      final response =
          await _client.get(uri).timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      throw MlApiException(
        'Server merespons dengan kode ${response.statusCode}.',
        statusCode: response.statusCode,
        isServerError: response.statusCode >= 500,
      );
    } on SocketException {
      throw const MlApiException(
        'Tidak dapat terhubung ke server ML.',
        isOffline: true,
      );
    } on TimeoutException {
      throw const MlApiException(
        'Koneksi ke server ML melebihi batas waktu.',
        isTimeout: true,
      );
    } on http.ClientException {
      throw const MlApiException(
        'Tidak dapat terhubung ke server ML.',
        isOffline: true,
      );
    }
  }

  @override
  Future<MlPredictionResult> predict({
    required Uint8List imageBytes,
    required String fileName,
    String? plantId,
  }) async {
    final stopwatch = Stopwatch()..start();
    try {
      final resolvedBase = await _resolveBaseUrl();
      final uri = Uri.parse('$resolvedBase/api/v1/predict');
      final request = http.MultipartRequest('POST', uri)
        ..headers.addAll(extraHeaders)
        ..files.add(
          http.MultipartFile.fromBytes('image', imageBytes, filename: fileName),
        );
      if (plantId != null && plantId.isNotEmpty) {
        request.fields['plant_id'] = plantId;
      }

      final streamed = await _client.send(request).timeout(timeout);
      final response = await http.Response.fromStream(streamed)
          .timeout(timeout);
      stopwatch.stop();
      final elapsedMs = stopwatch.elapsedMicroseconds / 1000.0;

      Map<String, dynamic>? parsedBody;
      if (response.body.isNotEmpty) {
        try {
          final decoded = jsonDecode(response.body);
          if (decoded is Map<String, dynamic>) {
            parsedBody = decoded;
          }
        } catch (_) {
          parsedBody = null;
        }
      }

      if (response.statusCode == 400 ||
          response.statusCode == 415 ||
          response.statusCode == 422) {
        final serverMsg = parsedBody?['message'] as String? ??
            'Gambar ditolak oleh server (kode ${response.statusCode}).';
        final errCode = parsedBody?['error_code'] as String?;
        throw InvalidImageException(serverMsg, errorCode: errCode);
      }

      if (response.statusCode >= 500) {
        final serverMsg = parsedBody?['message'] as String? ??
            'Server sedang bermasalah. Coba lagi beberapa saat.';
        throw MlApiException(
          serverMsg,
          statusCode: response.statusCode,
          isServerError: true,
        );
      }

      if (response.statusCode != 200) {
        throw MlApiException(
          parsedBody?['message'] as String? ??
              'Permintaan gagal (kode ${response.statusCode}).',
          statusCode: response.statusCode,
        );
      }

      if (parsedBody == null || parsedBody['status'] != 'success') {
        throw MlApiException(
          parsedBody?['message'] as String? ??
              'Server tidak dapat memproses gambar ini.',
        );
      }

      return MlPredictionResult.fromJson(
        parsedBody,
        latencyMs: double.parse(elapsedMs.toStringAsFixed(2)),
      );
    } on InvalidImageException {
      rethrow;
    } on MlApiException {
      rethrow;
    } on SocketException {
      throw const MlApiException(
        'Tidak ada koneksi internet atau server tidak terjangkau.',
        isOffline: true,
      );
    } on TimeoutException {
      throw const MlApiException(
        'Permintaan melebihi batas waktu (30 detik). Periksa sinyal Anda.',
        isTimeout: true,
      );
    } on http.ClientException {
      throw const MlApiException(
        'Koneksi ke layanan ML terputus. Periksa jaringan Anda.',
        isOffline: true,
      );
    }
  }
}

/// Implementasi tiruan (mock) yang hanya dipertahankan sebagai cadangan
/// pengujian terisolasi (offline widget demo), TIDAK dipakai secara default.
class MockMlApiService implements MlApiService {
  final Random _random = Random();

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
  Future<MlPredictionResult> predict({
    required Uint8List imageBytes,
    required String fileName,
    String? plantId,
  }) async {
    await Future.delayed(const Duration(milliseconds: 1600));
    if (_random.nextInt(12) == 0) {
      throw const MlApiException(
        'Tidak ada koneksi internet.',
        isOffline: true,
      );
    }
    final candidates = plantId == null
        ? _labels
        : _labels
            .where((l) => l.toLowerCase().startsWith(_plantPrefix(plantId)))
            .toList();
    final pool = candidates.isEmpty ? _labels : candidates;
    final label = pool[_random.nextInt(pool.length)];
    final confidence = _random.nextInt(5) == 0
        ? 0.40 + _random.nextDouble() * 0.25
        : 0.80 + _random.nextDouble() * 0.19;

    return MlPredictionResult(
      labelApi: label,
      confidence: double.parse(confidence.toStringAsFixed(2)),
      modelVersion: '0.1.0-mock',
      latencyMs: 1600.0,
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
