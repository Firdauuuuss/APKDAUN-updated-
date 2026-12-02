import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:daunsehat_app/core/exceptions.dart';
import 'package:daunsehat_app/data/api_config_repository.dart';
import 'package:daunsehat_app/data/detection_repository.dart';
import 'package:daunsehat_app/models/detection.dart';
import 'package:daunsehat_app/providers/scan_provider.dart';
import 'package:daunsehat_app/services/image_service.dart';
import 'package:daunsehat_app/services/ml_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

Uint8List _createValidJpeg({int width = 1400, int height = 1000}) {
  final canvas = img.Image(width: width, height: height);
  img.fill(canvas, color: img.ColorRgb8(46, 125, 50));
  return Uint8List.fromList(img.encodeJpg(canvas, quality: 92));
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('RestMlApiService Unit Tests (REST Contract & Network Resilience)', () {
    test('berhasil mem-parsing respons 200 OK dan mengukur latensi', () async {
      final client = MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/api/v1/predict');
        return http.Response(
          jsonEncode({
            'status': 'success',
            'prediction': {
              'label': 'Tomato_Late_blight',
              'confidence': 0.94,
            },
            'model_version': '1.0.0-mobilenetv2-onnx',
            'inference_ms': 24.5,
          }),
          200,
        );
      });

      final service = RestMlApiService(
        baseUrl: 'http://127.0.0.1:8000',
        client: client,
      );
      final result = await service.predict(
        imageBytes: _createValidJpeg(width: 224, height: 224),
        fileName: 'leaf.jpg',
        plantId: 'tomat',
      );

      expect(result.labelApi, 'Tomato_Late_blight');
      expect(result.confidence, closeTo(0.94, 0.001));
      expect(result.modelVersion, '1.0.0-mobilenetv2-onnx');
      expect(result.serverInferenceMs, closeTo(24.5, 0.01));
      expect(result.latencyMs, isNotNull);
      expect(result.latencyMs!, greaterThanOrEqualTo(0));
    });

    test('E-02: melempar InvalidImageException saat foto bukan daun (NOT_A_LEAF)', () async {
      final client = MockClient((_) async {
        return http.Response(
          jsonEncode({
            'status': 'error',
            'error_code': 'NOT_A_LEAF',
            'message': 'Objek pada foto tidak terdeteksi sebagai daun tanaman.',
          }),
          400,
        );
      });

      final service = RestMlApiService(
        baseUrl: 'http://127.0.0.1:8000',
        client: client,
      );

      expect(
        () => service.predict(
          imageBytes: _createValidJpeg(width: 224, height: 224),
          fileName: 'meja.jpg',
        ),
        throwsA(
          isA<InvalidImageException>()
              .having((e) => e.errorCode, 'errorCode', 'NOT_A_LEAF')
              .having((e) => e.message, 'message', contains('daun')),
        ),
      );
    });

    test('E-02: melempar InvalidImageException saat tanaman tidak cocok (PLANT_MISMATCH)', () async {
      final client = MockClient((_) async {
        return http.Response(
          jsonEncode({
            'status': 'error',
            'error_code': 'PLANT_MISMATCH',
            'message': 'Foto daun terdeteksi sebagai tanaman Tomat, tidak sesuai pilihan Padi.',
          }),
          400,
        );
      });

      final service = RestMlApiService(
        baseUrl: 'http://127.0.0.1:8000',
        client: client,
      );

      expect(
        () => service.predict(
          imageBytes: _createValidJpeg(width: 224, height: 224),
          fileName: 'tomat.jpg',
          plantId: 'padi',
        ),
        throwsA(
          isA<InvalidImageException>()
              .having((e) => e.errorCode, 'errorCode', 'PLANT_MISMATCH'),
        ),
      );
    });

    test('TC-21: SocketException diterjemahkan menjadi MlApiException(isOffline: true)', () async {
      final client = MockClient((_) async {
        throw const SocketException('Network unreachable');
      });

      final service = RestMlApiService(
        baseUrl: 'http://127.0.0.1:8000',
        client: client,
      );

      expect(
        () => service.predict(
          imageBytes: _createValidJpeg(width: 100, height: 100),
          fileName: 'leaf.jpg',
        ),
        throwsA(isA<MlApiException>().having((e) => e.isOffline, 'isOffline', isTrue)),
      );
    });

    test('TC-22: HTTP 500 diterjemahkan menjadi MlApiException(isServerError: true)', () async {
      final client = MockClient((_) async {
        return http.Response(
          jsonEncode({'status': 'error', 'message': 'Server sedang bermasalah.'}),
          500,
        );
      });

      final service = RestMlApiService(
        baseUrl: 'http://127.0.0.1:8000',
        client: client,
      );

      expect(
        () => service.predict(
          imageBytes: _createValidJpeg(width: 100, height: 100),
          fileName: 'leaf.jpg',
        ),
        throwsA(
          isA<MlApiException>()
              .having((e) => e.isServerError, 'isServerError', isTrue)
              .having((e) => e.statusCode, 'statusCode', 500),
        ),
      );
    });

    test('TC-23: TimeoutException diterjemahkan menjadi MlApiException(isTimeout: true)', () async {
      final client = MockClient((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 120));
        return http.Response('{}', 200);
      });

      final service = RestMlApiService(
        baseUrl: 'http://127.0.0.1:8000',
        client: client,
        timeout: const Duration(milliseconds: 30),
      );

      expect(
        () => service.predict(
          imageBytes: _createValidJpeg(width: 100, height: 100),
          fileName: 'leaf.jpg',
        ),
        throwsA(isA<MlApiException>().having((e) => e.isTimeout, 'isTimeout', isTrue)),
      );
    });
  });

  group('ImageService Compression & Validation Unit Tests (F-03, F-04)', () {
    test('meresize citra > 1024px menjadi <= 1024px dan mengompresi ke JPEG', () async {
      final service = ImageService();
      final rawJpeg = _createValidJpeg(width: 1600, height: 1200);
      final xfile = XFile.fromData(rawJpeg, name: 'kamera_besar.jpg');

      final processed = await service.validateAndCompress(xfile);
      final decoded = img.decodeImage(processed.bytes)!;
      expect(decoded.width, 1024);
      expect(decoded.height, 768);
      expect(processed.mimeType, 'image/jpeg');
      expect(processed.bytes.length, lessThan(1024 * 1024));
    });

    test('menolak berkas bukan gambar (rusak / teks)', () async {
      final service = ImageService();
      final fake = XFile.fromData(
        Uint8List.fromList(utf8.encode('ini bukan berkas gambar')),
        name: 'dokumen.txt',
      );
      expect(
        () => service.validateAndCompress(fake),
        throwsA(isA<InvalidImageException>()),
      );
    });
  });

  group('ScanProvider State Machine & Regression Tests (E-01, E-02, LowConfidence, TC-29)', () {
    test('Regresi Keyakinan Rendah: resultConfidence terisi sebelum LowConfidenceScreen', () async {
      final client = MockClient((_) async {
        return http.Response(
          jsonEncode({
            'status': 'success',
            'prediction': {
              'label': 'Rice_Blast',
              'confidence': 0.54,
            },
            'model_version': '1.0.0-mobilenetv2-onnx',
          }),
          200,
        );
      });

      final provider = ScanProvider(
        mlApiService: RestMlApiService(
          baseUrl: 'http://127.0.0.1:8000',
          client: client,
        ),
      );

      await provider.loadFromXFile(
        XFile.fromData(_createValidJpeg(width: 500, height: 500), name: 'padi.jpg'),
      );
      expect(provider.step, ScanStep.preview);

      await provider.submit(userId: 'user-1');
      expect(provider.step, ScanStep.lowConfidence);
      expect(provider.resultConfidence, closeTo(0.54, 0.001));
      expect(provider.resultDisease?.id, 'padi_blas_daun');

      await provider.acceptLowConfidenceResult(userId: 'user-1');
      expect(provider.step, ScanStep.success);
      expect(provider.lastDetection?.status, DetectionStatus.lowConfidence);
    });

    test('TC-29: Gagal koneksi lalu berhasil saat retry dan tersimpan di riwayat lokal', () async {
      var attempt = 0;
      final client = MockClient((_) async {
        attempt++;
        if (attempt == 1) {
          throw const SocketException('Offline sementara');
        }
        return http.Response(
          jsonEncode({
            'status': 'success',
            'prediction': {
              'label': 'Mango_Anthracnose',
              'confidence': 0.91,
            },
            'model_version': '1.0.0-mobilenetv2-onnx',
          }),
          200,
        );
      });

      final repo = DetectionRepository();
      final provider = ScanProvider(
        mlApiService: RestMlApiService(
          baseUrl: 'http://127.0.0.1:8000',
          client: client,
        ),
        detectionRepository: repo,
      );

      await provider.loadFromXFile(
        XFile.fromData(_createValidJpeg(width: 600, height: 600), name: 'mangga.jpg'),
      );

      // Percobaan pertama: offline
      await provider.submit(userId: 'petani-1');
      expect(provider.step, ScanStep.networkError);
      expect(provider.errorKind, ScanErrorKind.offline);

      // Percobaan kedua (Coba Lagi): jaringan pulih
      await provider.retrySubmit(userId: 'petani-1');
      expect(provider.step, ScanStep.success);
      expect(provider.resultDisease?.id, 'mangga_antraknosa');

      // Riwayat tetap dapat dibaca secara lokal tanpa koneksi jaringan
      final saved = await repo.getAll('petani-1');
      expect(saved.length, 1);
      expect(saved.first.diseaseId, 'mangga_antraknosa');
      expect(saved.first.latencyMs, isNotNull);
    });

    test('ApiConfigRepository menyimpan dan mengembalikan URL kustom', () async {
      final configRepo = ApiConfigRepository();
      expect(await configRepo.getBaseUrl(), 'http://127.0.0.1:8000');

      await configRepo.setBaseUrl('http://192.168.1.25:8000/');
      expect(await configRepo.getBaseUrl(), 'http://192.168.1.25:8000');

      await configRepo.resetToDefault();
      expect(await configRepo.getBaseUrl(), 'http://127.0.0.1:8000');
    });
  });
}
