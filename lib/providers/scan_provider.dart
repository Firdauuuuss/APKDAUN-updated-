import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import '../core/constants.dart';
import '../core/exceptions.dart';
import '../data/detection_repository.dart';
import '../data/disease_repository.dart';
import '../models/detection.dart';
import '../models/disease.dart';
import '../models/plant.dart';
import '../services/image_service.dart';
import '../services/ml_api_service.dart';

/// Tahapan alur pemeriksaan daun, dari memilih sumber foto hingga hasil akhir.
enum ScanStep {
  pickingImage,
  preview,
  uploading,
  lowConfidence,
  networkError,
  success,
}

/// Jenis gangguan terakhir agar halaman galat menampilkan judul & aksi tepat.
enum ScanErrorKind {
  offline,
  timeout,
  serverError,
  rejectedImage,
  unknown,
}

/// Logika fitur utama aplikasi (F-02 sampai F-11): memilih tanaman,
/// mengambil/memvalidasi/mengompresi foto, mengirim ke REST ML API nyata,
/// menangani hasil (termasuk keyakinan rendah, foto bukan daun/tanaman tidak
/// cocok E-02, dan galat jaringan F-10), serta mencatat latensi & riwayat.
class ScanProvider extends ChangeNotifier {
  final ImageService _imageService;
  final MlApiService _mlApiService;
  final DetectionRepository _detectionRepository;
  final DiseaseRepository _diseaseRepository;

  ScanProvider({
    ImageService? imageService,
    MlApiService? mlApiService,
    DetectionRepository? detectionRepository,
    DiseaseRepository? diseaseRepository,
  })  : _imageService = imageService ?? ImageService(),
        _mlApiService = mlApiService ?? RestMlApiService(),
        _detectionRepository = detectionRepository ?? DetectionRepository(),
        _diseaseRepository = diseaseRepository ?? DiseaseRepository();

  ScanStep step = ScanStep.pickingImage;

  Plant? selectedPlant;
  ProcessedImage? compressedImage;
  int? originalSizeBytes;
  int? compressedSizeBytes;
  double? lastCompressionMs;
  double? lastApiLatencyMs;
  double? lastEndToEndMs;

  Uint8List? get imageBytes => compressedImage?.bytes;
  String? get imageDataUri => compressedImage?.dataUri;

  String? errorMessage;
  String? errorCode;
  ScanErrorKind? errorKind;
  bool isBusy = false;

  MlPredictionResult? _pendingResult;
  Disease? resultDisease;
  double? resultConfidence;
  Detection? lastDetection;

  List<Plant> get plants => _diseaseRepository.getPlants();

  void selectPlant(Plant? plant) {
    selectedPlant = plant;
    notifyListeners();
  }

  /// Mengambil foto dari kamera/galeri, memvalidasi format (F-03), lalu
  /// mengompresinya (F-04) sambil mengukur durasi kompresi.
  Future<void> pickImage(ImageSource source) async {
    errorMessage = null;
    errorCode = null;
    errorKind = null;
    try {
      final picked = await _imageService.pickImage(source);
      if (picked == null) return;

      await loadFromXFile(picked);
    } on InvalidImageException catch (e) {
      errorMessage = e.message;
      errorCode = e.errorCode;
      errorKind = ScanErrorKind.rejectedImage;
    } catch (_) {
      errorMessage = 'Gagal memproses gambar. Silakan coba lagi.';
      errorKind = ScanErrorKind.unknown;
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  /// Memvalidasi dan mengompresi berkas [XFile] secara langsung (dipakai oleh
  /// [pickImage] maupun pengujian integrasi/protokol latensi otomatis).
  Future<void> loadFromXFile(XFile picked) async {
    isBusy = true;
    errorMessage = null;
    errorCode = null;
    errorKind = null;
    notifyListeners();

    try {
      final rawBytes = await picked.readAsBytes();
      originalSizeBytes = rawBytes.length;

      final sw = Stopwatch()..start();
      final compressed = await _imageService.validateAndCompress(picked);
      sw.stop();

      compressedImage = compressed;
      compressedSizeBytes = compressed.bytes.length;
      lastCompressionMs =
          double.parse((sw.elapsedMicroseconds / 1000.0).toStringAsFixed(2));
      step = ScanStep.preview;
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  /// Membatalkan pratinjau dan kembali memilih foto (tombol "Ulangi Foto").
  void retakePhoto() {
    compressedImage = null;
    originalSizeBytes = null;
    compressedSizeBytes = null;
    lastCompressionMs = null;
    errorMessage = null;
    errorCode = null;
    errorKind = null;
    step = ScanStep.pickingImage;
    notifyListeners();
  }

  /// Mengirim foto ke REST ML API (F-06) dan menindaklanjuti hasilnya sesuai
  /// tingkat keyakinan (F-09), validasi objek daun/tanaman (E-02), atau
  /// galat jaringan/timeout/server (F-10).
  Future<void> submit({required String userId}) async {
    if (compressedImage == null) return;

    step = ScanStep.uploading;
    errorMessage = null;
    errorCode = null;
    errorKind = null;
    notifyListeners();

    final e2eWatch = Stopwatch()..start();
    try {
      final result = await _mlApiService.predict(
        imageBytes: compressedImage!.bytes,
        fileName: compressedImage!.fileName,
        plantId: selectedPlant?.id,
      );
      e2eWatch.stop();

      final requestMs =
          result.latencyMs ?? (e2eWatch.elapsedMicroseconds / 1000.0);
      lastApiLatencyMs = double.parse(requestMs.toStringAsFixed(2));
      lastEndToEndMs = double.parse(
        ((lastCompressionMs ?? 0.0) + lastApiLatencyMs!).toStringAsFixed(2),
      );

      _pendingResult = result;
      resultConfidence = result.confidence;
      resultDisease = _diseaseRepository.findByLabelApi(result.labelApi);

      if (result.confidence < AppConfig.confidenceThreshold) {
        step = ScanStep.lowConfidence;
      } else {
        await _finalize(userId: userId, status: DetectionStatus.success);
      }
    } on InvalidImageException catch (e) {
      e2eWatch.stop();
      errorMessage = e.message;
      errorCode = e.errorCode;
      errorKind = ScanErrorKind.rejectedImage;
      step = ScanStep.networkError;
    } on MlApiException catch (e) {
      e2eWatch.stop();
      errorMessage = e.message;
      if (e.isTimeout) {
        errorKind = ScanErrorKind.timeout;
      } else if (e.isServerError) {
        errorKind = ScanErrorKind.serverError;
      } else if (e.isOffline) {
        errorKind = ScanErrorKind.offline;
      } else {
        errorKind = ScanErrorKind.unknown;
      }
      step = ScanStep.networkError;
    } on TimeoutException {
      e2eWatch.stop();
      errorMessage =
          'Permintaan melebihi batas waktu (30 detik). Periksa sinyal Anda.';
      errorKind = ScanErrorKind.timeout;
      step = ScanStep.networkError;
    } catch (_) {
      e2eWatch.stop();
      errorMessage = 'Terjadi kesalahan saat menghubungi layanan deteksi.';
      errorKind = ScanErrorKind.unknown;
      step = ScanStep.networkError;
    } finally {
      notifyListeners();
    }
  }

  /// Dipanggil dari halaman Galat Jaringan (tombol "Coba Lagi").
  Future<void> retrySubmit({required String userId}) => submit(userId: userId);

  /// Dipanggil dari halaman Keyakinan Rendah (tombol "Tetap Lihat Hasil").
  Future<void> acceptLowConfidenceResult({required String userId}) async {
    await _finalize(userId: userId, status: DetectionStatus.lowConfidence);
    notifyListeners();
  }

  Future<void> _finalize({
    required String userId,
    required DetectionStatus status,
  }) async {
    final result = _pendingResult!;
    final disease = _diseaseRepository.findByLabelApi(result.labelApi);

    final detection = Detection(
      id: Random().nextInt(1 << 32).toString(),
      userId: userId,
      plantId: selectedPlant?.id ?? disease?.plantId,
      diseaseId: disease?.id ?? 'unknown',
      imagePath: compressedImage!.dataUri,
      confidence: result.confidence,
      modelVersion: result.modelVersion,
      status: status,
      createdAt: DateTime.now(),
      latencyMs: lastEndToEndMs ?? lastApiLatencyMs,
    );

    await _detectionRepository.add(detection);

    resultDisease = disease;
    resultConfidence = result.confidence;
    lastDetection = detection;
    step = ScanStep.success;
  }

  /// Mengembalikan seluruh alur ke kondisi awal.
  void reset() {
    selectedPlant = null;
    compressedImage = null;
    originalSizeBytes = null;
    compressedSizeBytes = null;
    lastCompressionMs = null;
    lastApiLatencyMs = null;
    lastEndToEndMs = null;
    errorMessage = null;
    errorCode = null;
    errorKind = null;
    _pendingResult = null;
    resultDisease = null;
    resultConfidence = null;
    lastDetection = null;
    step = ScanStep.pickingImage;
    notifyListeners();
  }
}
