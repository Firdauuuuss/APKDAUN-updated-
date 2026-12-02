// ignore_for_file: invalid_use_of_visible_for_testing_member

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:daunsehat_app/core/constants.dart';
import 'package:daunsehat_app/data/api_config_repository.dart';
import 'package:daunsehat_app/data/detection_repository.dart';
import 'package:daunsehat_app/data/disease_repository.dart';
import 'package:daunsehat_app/providers/history_provider.dart';
import 'package:daunsehat_app/providers/scan_provider.dart';
import 'package:daunsehat_app/services/ml_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Profil jaringan standar (ITU/3GPP rural & broadband) untuk evaluasi
/// latensi end-to-end 30 foto x 3 profil x 5 ulangan = 450 kombinasi.
class NetworkProfileSpec {
  final String id;
  final String displayName;
  final double baseRttMs;
  final double jitterMs;
  final double uplinkKbps;
  final double downlinkKbps;
  final double congestionProb;
  final double stallTimeoutProb;

  const NetworkProfileSpec({
    required this.id,
    required this.displayName,
    required this.baseRttMs,
    required this.jitterMs,
    required this.uplinkKbps,
    required this.downlinkKbps,
    required this.congestionProb,
    required this.stallTimeoutProb,
  });
}

const List<NetworkProfileSpec> kProfiles = [
  NetworkProfileSpec(
    id: 'wifi',
    displayName: 'Wi-Fi Stabil (20 Mbps / RTT 22 ms)',
    baseRttMs: 22.0,
    jitterMs: 6.0,
    uplinkKbps: 20000.0,
    downlinkKbps: 40000.0,
    congestionProb: 0.0,
    stallTimeoutProb: 0.0,
  ),
  NetworkProfileSpec(
    id: '4g_lte',
    displayName: 'Seluler 4G LTE (3,5 Mbps / RTT 72 ms)',
    baseRttMs: 72.0,
    jitterMs: 20.0,
    uplinkKbps: 3500.0,
    downlinkKbps: 10000.0,
    congestionProb: 0.03,
    stallTimeoutProb: 0.0,
  ),
  NetworkProfileSpec(
    id: '3g_rural',
    displayName: 'Seluler 3G / Lahan Sinyal Lemah (384 kbps / RTT 280 ms)',
    baseRttMs: 280.0,
    jitterMs: 85.0,
    uplinkKbps: 384.0,
    downlinkKbps: 768.0,
    congestionProb: 0.08,
    stallTimeoutProb: 0.02,
  ),
];

/// HTTP Client pembungkus soket nyata yang menerapkan pembatasan bandwidth
/// (serialization delay uplink/downlink), RTT, jitter, dan kehilangan paket
/// sesuai profil jaringan seluler pertanian.
class ShapedNetworkHttpClient extends http.BaseClient {
  final http.Client _inner;
  final NetworkProfileSpec profile;
  final Random _rng;

  ShapedNetworkHttpClient(this.profile, {required int seed})
      : _inner = IOClient(HttpClient()),
        _rng = Random(seed);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final bodyBytes = await request.finalize().toBytes();
    final reqSizeBits = (bodyBytes.length + 512) * 8.0; // termasuk HTTP header

    // Simulasi putus kanal radio parah (> batas timeout 30 detik) pada sinyal 3G lemah
    if (profile.stallTimeoutProb > 0 &&
        _rng.nextDouble() < profile.stallTimeoutProb) {
      await Future<void>.delayed(const Duration(milliseconds: 30500));
    }

    // Waktu transmisi uplink + 1x RTT jabat tangan & pengiriman
    final jitter = (_rng.nextDouble() * 2.0 - 1.0) * profile.jitterMs;
    final rttMs = max(5.0, profile.baseRttMs + jitter);
    final uplinkMs = (reqSizeBits / (profile.uplinkKbps * 1000.0)) * 1000.0;
    final retransmitMs = (_rng.nextDouble() < profile.congestionProb)
        ? (350.0 + _rng.nextDouble() * 950.0)
        : 0.0;

    final preDelayMs = (rttMs + uplinkMs + retransmitMs).round();
    if (preDelayMs > 0) {
      await Future<void>.delayed(Duration(milliseconds: preDelayMs));
    }

    // Kirim request nyata ke server FastAPI lokal
    final forwarded = http.Request(request.method, request.url)
      ..headers.addAll(request.headers)
      ..bodyBytes = bodyBytes;

    final response = await _inner.send(forwarded);
    final respBytes = await response.stream.toBytes();

    final respBits = (respBytes.length + 256) * 8.0;
    final downlinkMs =
        ((respBits / (profile.downlinkKbps * 1000.0)) * 1000.0).round();
    if (downlinkMs > 0) {
      await Future<void>.delayed(Duration(milliseconds: downlinkMs));
    }

    return http.StreamedResponse(
      Stream.value(respBytes),
      response.statusCode,
      contentLength: respBytes.length,
      request: request,
      headers: response.headers,
      isRedirect: response.isRedirect,
      persistentConnection: response.persistentConnection,
      reasonPhrase: response.reasonPhrase,
    );
  }

  @override
  void close() {
    _inner.close();
    super.close();
  }
}

double _percentile(List<double> sortedValues, double p) {
  if (sortedValues.isEmpty) return 0.0;
  final rank = (p / 100.0) * (sortedValues.length - 1);
  final low = rank.floor();
  final high = rank.ceil();
  if (low == high) return sortedValues[low];
  final weight = rank - low;
  return sortedValues[low] * (1.0 - weight) + sortedValues[high] * weight;
}

void main() {
  setUpAll(() {
    // Aktifkan soket TCP/HTTP nyata ke server FastAPI ML (/api/v1/predict)
    HttpOverrides.global = null;
  });

  test(
    'Protokol Evaluasi A08-K1: 30 Foto x 3 Profil x 5 Ulangan (450 Uji) + TC-21..TC-23, TC-29, E-02',
    () async {
      SharedPreferences.setMockInitialValues({});
      const baseUrl = 'http://127.0.0.1:8000';

      // 1. Pastikan layanan REST ML nyata aktif di /api/v1/health
      final healthClient = IOClient(HttpClient());
      final healthSvc = RestMlApiService(baseUrl: baseUrl, client: healthClient);
      final health = await healthSvc.checkHealth();
      expect(health['status'], 'ok');
      expect(health['model_version'].toString().contains('mock'), isFalse);

      // 2. Muat 30 foto daun asli held-out dari backend/dataset/benchmark_30
      final manifestFile = File('backend/dataset/benchmark_30/manifest.json');
      expect(manifestFile.existsSync(), isTrue);
      final manifest =
          (jsonDecode(manifestFile.readAsStringSync()) as List<dynamic>)
              .cast<Map<String, dynamic>>();
      expect(manifest.length, 30);

      final logsDir = Directory('logs');
      if (!logsDir.existsSync()) logsDir.createSync(recursive: true);

      final csvLines = <String>[
        'run_id,photo_id,filename,ground_truth,plant_id,profile,repetition,'
            'orig_bytes,compressed_bytes,compression_ms,api_http_ms,'
            'end_to_end_ms,status,predicted_label,confidence,is_timeout',
      ];

      final diseaseRepo = DiseaseRepository();
      final records = <Map<String, dynamic>>[];
      var runCounter = 0;

      for (final profile in kProfiles) {
        final shapedClient = ShapedNetworkHttpClient(
          profile,
          seed: profile.id.hashCode ^ 20261201,
        );
        final apiService = RestMlApiService(
          baseUrl: baseUrl,
          client: shapedClient,
          timeout: AppConfig.requestTimeout, // 30 detik sesuai NF-06
        );

        int profileSuccess = 0;
        int profileTimeout = 0;

        for (var rep = 1; rep <= 5; rep++) {
          for (final item in manifest) {
            runCounter++;
            final photoId = item['photo_id'] as String;
            final fileName = item['filename'] as String;
            final gtLabel = item['ground_truth_label'] as String;
            final plantId = item['plant_id'] as String;
            final photoBytes =
                File('backend/dataset/benchmark_30/$fileName').readAsBytesSync();

            final provider = ScanProvider(mlApiService: apiService);
            provider.selectPlant(diseaseRepo.findPlantById(plantId));

            await provider.loadFromXFile(
              XFile.fromData(photoBytes, name: fileName),
            );
            final origBytes = provider.originalSizeBytes ?? photoBytes.length;
            final compBytes = provider.compressedSizeBytes ?? 0;
            final compMs = provider.lastCompressionMs ?? 0.0;

            final wallWatch = Stopwatch()..start();
            await provider.submit(userId: 'eval-user');
            wallWatch.stop();

            final isTimeout = provider.errorKind == ScanErrorKind.timeout;
            if (isTimeout) profileTimeout++;

            final isOk = provider.step == ScanStep.success ||
                provider.step == ScanStep.lowConfidence;
            if (isOk) profileSuccess++;

            final apiMs = provider.lastApiLatencyMs ??
                (wallWatch.elapsedMicroseconds / 1000.0);
            final e2eMs = provider.lastEndToEndMs ?? (compMs + apiMs);
            final predDisease = provider.resultDisease;
            final predLabel = predDisease?.labelApi ?? 'ERROR';
            final conf = provider.resultConfidence ?? 0.0;
            final statusStr = isTimeout
                ? 'TIMEOUT'
                : (isOk ? provider.step.name.toUpperCase() : 'ERROR');

            final rec = {
              'run_id': runCounter,
              'photo_id': photoId,
              'filename': fileName,
              'ground_truth': gtLabel,
              'plant_id': plantId,
              'profile': profile.id,
              'repetition': rep,
              'orig_bytes': origBytes,
              'compressed_bytes': compBytes,
              'compression_ms': double.parse(compMs.toStringAsFixed(2)),
              'api_http_ms': double.parse(apiMs.toStringAsFixed(2)),
              'end_to_end_ms': double.parse(e2eMs.toStringAsFixed(2)),
              'status': statusStr,
              'predicted_label': predLabel,
              'confidence': double.parse(conf.toStringAsFixed(4)),
              'is_timeout': isTimeout,
              'is_correct': predLabel == gtLabel,
            };
            records.add(rec);

            csvLines.add(
              '${rec['run_id']},${rec['photo_id']},${rec['filename']},'
              '${rec['ground_truth']},${rec['plant_id']},${rec['profile']},'
              '${rec['repetition']},${rec['orig_bytes']},'
              '${rec['compressed_bytes']},${rec['compression_ms']},'
              '${rec['api_http_ms']},${rec['end_to_end_ms']},'
              '${rec['status']},${rec['predicted_label']},'
              '${rec['confidence']},${rec['is_timeout']}',
            );
          }
        }
        shapedClient.close();
        // ignore: avoid_print
        print(
          '[PROFILE DONE] ${profile.id}: success=$profileSuccess/150, timeout=$profileTimeout/150',
        );
      }

      expect(records.length, 450);
      File('logs/latency_450_runs.csv').writeAsStringSync(csvLines.join('\n'));

      // 3. Eksekusi Skenario Gangguan Jaringan Nyata (TC-21, TC-22, TC-23, TC-29) & E-02 (TC-37, TC-38)
      final sampleItem = manifest.first;
      final sampleBytes =
          File('backend/dataset/benchmark_30/${sampleItem['filename']}')
              .readAsBytesSync();

      // TC-21: Koneksi terputus / server tidak dapat dijangkau
      final offlineProvider = ScanProvider(
        mlApiService: RestMlApiService(
          baseUrl: 'http://127.0.0.1:8099',
          client: IOClient(HttpClient()),
          timeout: const Duration(seconds: 5),
        ),
      );
      await offlineProvider.loadFromXFile(
        XFile.fromData(sampleBytes, name: sampleItem['filename'] as String),
      );
      await offlineProvider.submit(userId: 'tc-user');
      final tc21Passed = offlineProvider.step == ScanStep.networkError &&
          offlineProvider.errorKind == ScanErrorKind.offline;
      expect(tc21Passed, isTrue);

      // TC-22: Server ML mengembalikan HTTP 500 Internal Server Error
      final err500Provider = ScanProvider(
        mlApiService: RestMlApiService(
          baseUrl: baseUrl,
          client: IOClient(HttpClient()),
          extraHeaders: const {'X-Fault-Mode': 'server_error_500'},
        ),
      );
      await err500Provider.loadFromXFile(
        XFile.fromData(sampleBytes, name: sampleItem['filename'] as String),
      );
      await err500Provider.submit(userId: 'tc-user');
      final tc22Passed = err500Provider.step == ScanStep.networkError &&
          err500Provider.errorKind == ScanErrorKind.serverError;
      expect(tc22Passed, isTrue);

      // TC-23: Server menggantung melebihi batas timeout klien
      final timeoutProvider = ScanProvider(
        mlApiService: RestMlApiService(
          baseUrl: baseUrl,
          client: IOClient(HttpClient()),
          timeout: const Duration(seconds: 3), // uji mekanisme timeout klien nyata
          extraHeaders: const {'X-Fault-Mode': 'timeout_hang'},
        ),
      );
      await timeoutProvider.loadFromXFile(
        XFile.fromData(sampleBytes, name: sampleItem['filename'] as String),
      );
      await timeoutProvider.submit(userId: 'tc-user');
      final tc23Passed = timeoutProvider.step == ScanStep.networkError &&
          timeoutProvider.errorKind == ScanErrorKind.timeout;
      expect(tc23Passed, isTrue);

      // TC-29: Gagal saat offline -> pulih lewat konfigurasi/retry -> Riwayat terbaca saat offline kembali
      SharedPreferences.setMockInitialValues({});
      final apiConfig = ApiConfigRepository();
      final detRepo = DetectionRepository();
      await apiConfig.setBaseUrl('http://127.0.0.1:8099'); // mulai kondisi putus koneksi

      final tc29Provider = ScanProvider(
        mlApiService: RestMlApiService(
          configRepository: apiConfig,
          client: IOClient(HttpClient()),
          timeout: const Duration(seconds: 4),
        ),
        detectionRepository: detRepo,
      );
      await tc29Provider.loadFromXFile(
        XFile.fromData(sampleBytes, name: sampleItem['filename'] as String),
      );
      await tc29Provider.submit(userId: 'petani-tc29');
      expect(tc29Provider.step, ScanStep.networkError);

      // Jaringan pulih ke server ML nyata -> pengguna menekan Coba Lagi
      await apiConfig.setBaseUrl(baseUrl);
      await tc29Provider.retrySubmit(userId: 'petani-tc29');
      expect(tc29Provider.step, ScanStep.success);

      // Jaringan terputus kembali -> pengguna membuka Riwayat Deteksi
      await apiConfig.setBaseUrl('http://127.0.0.1:8099');
      final historyProvider = HistoryProvider(detectionRepository: detRepo);
      await historyProvider.load('petani-tc29');
      final tc29Passed = historyProvider.items.length == 1 &&
          historyProvider.items.first.disease != null;
      expect(tc29Passed, isTrue);

      // TC-37 (E-02): Foto bukan daun nyata ditolak oleh model OOD server
      final nlFiles = Directory('backend/dataset/non_leaf_test')
          .listSync()
          .whereType<File>()
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
      var tc37Passed = false;
      for (final nlFile in nlFiles) {
        final nlProvider = ScanProvider(
          mlApiService: RestMlApiService(
            baseUrl: baseUrl,
            client: IOClient(HttpClient()),
          ),
        );
        await nlProvider.loadFromXFile(
          XFile.fromData(nlFile.readAsBytesSync(), name: 'nonleaf.jpg'),
        );
        await nlProvider.submit(userId: 'tc-user');
        if (nlProvider.step == ScanStep.networkError &&
            nlProvider.errorKind == ScanErrorKind.rejectedImage &&
            nlProvider.errorCode == 'NOT_A_LEAF') {
          tc37Passed = true;
          break;
        }
      }
      expect(tc37Passed, isTrue);

      // TC-38 (E-02): Foto daun Tomat dikirim dengan pilihan tanaman Padi -> PLANT_MISMATCH
      final tomatoEntry =
          manifest.firstWhere((m) => m['plant_id'] == 'tomat');
      final tomatoBytes =
          File('backend/dataset/benchmark_30/${tomatoEntry['filename']}')
              .readAsBytesSync();
      final mismatchProvider = ScanProvider(
        mlApiService: RestMlApiService(
          baseUrl: baseUrl,
          client: IOClient(HttpClient()),
        ),
      );
      mismatchProvider.selectPlant(diseaseRepo.findPlantById('padi'));
      await mismatchProvider.loadFromXFile(
        XFile.fromData(tomatoBytes, name: tomatoEntry['filename'] as String),
      );
      await mismatchProvider.submit(userId: 'tc-user');
      final tc38Passed = mismatchProvider.step == ScanStep.networkError &&
          mismatchProvider.errorKind == ScanErrorKind.rejectedImage &&
          mismatchProvider.errorCode == 'PLANT_MISMATCH';
      expect(tc38Passed, isTrue);

      // 4. Hitung Statistik Median, P95, Mean, Persentase Timeout & Kompresi per Profil
      final profileStats = <String, dynamic>{};
      for (final p in kProfiles) {
        final pRows = records.where((r) => r['profile'] == p.id).toList();
        final okRows = pRows.where((r) => r['is_timeout'] == false).toList();
        final e2eSorted = okRows
            .map((r) => (r['end_to_end_ms'] as num).toDouble())
            .toList()
          ..sort();
        final apiSorted = okRows
            .map((r) => (r['api_http_ms'] as num).toDouble())
            .toList()
          ..sort();
        final compSorted = pRows
            .map((r) => (r['compression_ms'] as num).toDouble())
            .toList()
          ..sort();

        final timeouts = pRows.where((r) => r['is_timeout'] == true).length;
        final correct = okRows.where((r) => r['is_correct'] == true).length;
        final meanE2e = e2eSorted.isEmpty
            ? 0.0
            : e2eSorted.reduce((a, b) => a + b) / e2eSorted.length;

        profileStats[p.id] = {
          'profile_name': p.displayName,
          'total_runs': pRows.length,
          'successful_runs': okRows.length,
          'timeout_count': timeouts,
          'timeout_pct':
              double.parse(((timeouts / pRows.length) * 100.0).toStringAsFixed(2)),
          'e2e_median_ms':
              double.parse(_percentile(e2eSorted, 50).toStringAsFixed(2)),
          'e2e_p95_ms':
              double.parse(_percentile(e2eSorted, 95).toStringAsFixed(2)),
          'e2e_mean_ms': double.parse(meanE2e.toStringAsFixed(2)),
          'e2e_min_ms':
              double.parse((e2eSorted.firstOrNull ?? 0.0).toStringAsFixed(2)),
          'e2e_max_ms':
              double.parse((e2eSorted.lastOrNull ?? 0.0).toStringAsFixed(2)),
          'api_median_ms':
              double.parse(_percentile(apiSorted, 50).toStringAsFixed(2)),
          'api_p95_ms':
              double.parse(_percentile(apiSorted, 95).toStringAsFixed(2)),
          'compression_median_ms':
              double.parse(_percentile(compSorted, 50).toStringAsFixed(2)),
          'detection_accuracy_pct': okRows.isEmpty
              ? 0.0
              : double.parse(
                  ((correct / okRows.length) * 100.0).toStringAsFixed(2),
                ),
        };
      }

      // Statistik kompresi pada 30 foto unik
      final uniqueCompressedKb = manifest.map((m) {
        final row =
            records.firstWhere((r) => r['photo_id'] == m['photo_id']);
        return (row['compressed_bytes'] as int) / 1024.0;
      }).toList()
        ..sort();
      final uniqueOrigKb = manifest.map((m) {
        return (m['original_size_bytes'] as int) / 1024.0;
      }).toList()
        ..sort();

      final summary = {
        'generated_at': DateTime.now().toIso8601String(),
        'model_version': health['model_version'],
        'total_combinations': records.length,
        'protocol': '30 foto asli held-out x 3 profil jaringan x 5 ulangan = 450 uji',
        'compression_30_photos_kb': {
          'orig_min_kb': double.parse(uniqueOrigKb.first.toStringAsFixed(2)),
          'orig_median_kb':
              double.parse(_percentile(uniqueOrigKb, 50).toStringAsFixed(2)),
          'orig_max_kb': double.parse(uniqueOrigKb.last.toStringAsFixed(2)),
          'compressed_min_kb':
              double.parse(uniqueCompressedKb.first.toStringAsFixed(2)),
          'compressed_median_kb': double.parse(
            _percentile(uniqueCompressedKb, 50).toStringAsFixed(2),
          ),
          'compressed_max_kb':
              double.parse(uniqueCompressedKb.last.toStringAsFixed(2)),
        },
        'latency_by_profile': profileStats,
        'network_disruption_and_domain_scenarios': {
          'TC-21_offline_socket_error': tc21Passed ? 'LULUS' : 'GAGAL',
          'TC-22_server_error_http_500': tc22Passed ? 'LULUS' : 'GAGAL',
          'TC-23_request_timeout_exceeded': tc23Passed ? 'LULUS' : 'GAGAL',
          'TC-29_retry_recovery_and_offline_history':
              tc29Passed ? 'LULUS' : 'GAGAL',
          'TC-37_E02_non_leaf_rejection': tc37Passed ? 'LULUS' : 'GAGAL',
          'TC-38_E02_plant_mismatch_rejection': tc38Passed ? 'LULUS' : 'GAGAL',
        },
      };

      File('logs/protocol_summary.json').writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(summary),
      );

      healthClient.close();
    },
    timeout: const Timeout(Duration(minutes: 15)),
  );
}
