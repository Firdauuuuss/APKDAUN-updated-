import 'package:flutter/foundation.dart';

import '../data/detection_repository.dart';
import '../data/disease_repository.dart';
import '../models/detection.dart';
import '../models/disease.dart';
import '../models/plant.dart';

/// Satu baris riwayat yang sudah digabungkan (join) dengan data
/// penyakit & tanaman terkait, siap ditampilkan oleh UI tanpa perlu
/// melakukan pencarian ulang di widget.
class HistoryItem {
  final Detection detection;
  final Disease? disease;
  final Plant? plant;

  const HistoryItem({required this.detection, this.disease, this.plant});
}

/// Logika untuk menampilkan dan mengelola riwayat deteksi (F-11).
class HistoryProvider extends ChangeNotifier {
  final DetectionRepository _detectionRepository;
  final DiseaseRepository _diseaseRepository;

  HistoryProvider({
    DetectionRepository? detectionRepository,
    DiseaseRepository? diseaseRepository,
  })  : _detectionRepository = detectionRepository ?? DetectionRepository(),
        _diseaseRepository = diseaseRepository ?? DiseaseRepository();

  List<HistoryItem> items = [];
  bool isLoading = false;

  Future<void> load(String userId) async {
    isLoading = true;
    notifyListeners();

    final detections = await _detectionRepository.getAll(userId);
    items = detections
        .map((d) => HistoryItem(
              detection: d,
              disease: _diseaseRepository.findById(d.diseaseId),
              plant: _diseaseRepository.findPlantById(d.plantId),
            ))
        .toList();

    isLoading = false;
    notifyListeners();
  }

  Future<void> delete(String detectionId, String userId) async {
    await _detectionRepository.delete(detectionId);
    await load(userId);
  }
}
