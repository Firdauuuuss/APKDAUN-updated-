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
import 'dart:typed_data';
import '../services/ml_api_service.dart';

/// Tahapan alur pemeriksaan daun, mengikuti diagram alur pada Laporan
/// Tahap 2 (Gambar 2 dan Gambar 3): dari memilih sumber foto hingga
/// hasil akhir ditampilkan.
enum ScanStep {
  pickingImage,
  preview,
  uploading,
  lowConfidence,
  networkError,
  success,
}

/// Logika fitur utama aplikasi (F-02 sampai F-11): memilih tanaman,
/// mengambil/memvalidasi/mengompresi foto, mengirim ke ML API, menangani
/// hasil (termasuk keyakinan rendah dan galat jaringan), dan menyimpan
/// hasil ke riwayat. Kelas ini murni logika - tidak memiliki referensi
/// ke widget apa pun, sehingga dapat diuji secara terpisah dari UI.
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
        _mlApiService = mlApiService ?? MockMlApiService(),
        _detectionRepository = detectionRepository ?? DetectionRepository(),
        _diseaseRepository = diseaseRepository ?? DiseaseRepository();

  ScanStep step = ScanStep.pickingImage;

  Plant? selectedPlant;
  ProcessedImage? compressedImage;
  int? compressedSizeBytes;
  Uint8List? get imageBytes => compressedImage?.bytes;
  String? get imageDataUri => compressedImage?.dataUri;

  String? errorMessage;
  bool isBusy = false;

  // Hasil yang sedang/telah diproses.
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
  /// mengompresinya (F-04). Jika berhasil, alur berpindah ke tahap
  /// Pratinjau Foto.
  Future<void> pickImage(ImageSource source) async {
    errorMessage = null;
    try {
      final picked = await _imageService.pickImage(source);
      if (picked == null) return; // pengguna membatalkan pemilihan

      isBusy = true;
      notifyListeners();

      final compressed = await _imageService.validateAndCompress(picked);
      compressedImage = compressed;
      compressedSizeBytes = compressed.bytes.length;
      step = ScanStep.preview;
    } on InvalidImageException catch (e) {
      errorMessage = e.message;
    } catch (_) {
      errorMessage = 'Gagal memproses gambar. Silakan coba lagi.';
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  /// Membatalkan pratinjau dan kembali memilih foto (tombol "Ulangi Foto").
  void retakePhoto() {
    compressedImage = null;
    compressedSizeBytes = null;
    step = ScanStep.pickingImage;
    notifyListeners();
  }

  /// Mengirim foto ke ML API (F-06) dan menindaklanjuti hasilnya sesuai
  /// tingkat keyakinan (F-09) atau galat yang terjadi (F-10).
  Future<void> submit({required String userId}) async {
    if (compressedImage == null) return;

    step = ScanStep.uploading;
    errorMessage = null;
    notifyListeners();

    try {
      final result = await _mlApiService
          .predict(
              imageBytes: compressedImage!.bytes,
              fileName: compressedImage!.fileName,
              plantId: selectedPlant?.id)
          .timeout(AppConfig.requestTimeout);

      _pendingResult = result;

      if (result.confidence < AppConfig.confidenceThreshold) {
        step = ScanStep.lowConfidence;
      } else {
        await _finalize(userId: userId, status: DetectionStatus.success);
      }
    } on MlApiException catch (e) {
      errorMessage = e.message;
      step = ScanStep.networkError;
    } catch (_) {
      errorMessage = 'Terjadi kesalahan. Silakan coba lagi.';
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

  Future<void> _finalize(
      {required String userId, required DetectionStatus status}) async {
    final result = _pendingResult!;
    final disease = _diseaseRepository.findByLabelApi(result.labelApi);

    final detection = Detection(
      id: Random().nextInt(1 << 32).toString(),
      userId: userId,
      plantId: selectedPlant?.id,
      diseaseId: disease?.id ?? 'unknown',
      imagePath: compressedImage!.dataUri,
      confidence: result.confidence,
      modelVersion: result.modelVersion,
      status: status,
      createdAt: DateTime.now(),
    );

    await _detectionRepository.add(detection);

    resultDisease = disease;
    resultConfidence = result.confidence;
    lastDetection = detection;
    step = ScanStep.success;
  }

  /// Mengembalikan seluruh alur ke kondisi awal (dipanggil saat pengguna
  /// menekan "Periksa Lagi" atau membuka kembali menu Pindai).
  void reset() {
    selectedPlant = null;
    compressedImage = null;
    compressedSizeBytes = null;
    errorMessage = null;
    _pendingResult = null;
    resultDisease = null;
    resultConfidence = null;
    lastDetection = null;
    step = ScanStep.pickingImage;
    notifyListeners();
  }
}
