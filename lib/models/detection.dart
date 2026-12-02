/// Status hasil satu kali deteksi.
enum DetectionStatus { success, lowConfidence }

/// Model data riwayat deteksi (entitas `detections` pada rancangan
/// basis data Tahap 2), dilengkapi pencatatan latensi end-to-end (`latencyMs`).
class Detection {
  final String id;
  final String userId;
  final String? plantId;
  final String diseaseId;
  final String imagePath;
  final double confidence;
  final String modelVersion;
  final DetectionStatus status;
  final DateTime createdAt;
  final double? latencyMs;

  const Detection({
    required this.id,
    required this.userId,
    required this.diseaseId,
    required this.imagePath,
    required this.confidence,
    required this.modelVersion,
    required this.status,
    required this.createdAt,
    this.plantId,
    this.latencyMs,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'userId': userId,
        'plantId': plantId,
        'diseaseId': diseaseId,
        'imagePath': imagePath,
        'confidence': confidence,
        'modelVersion': modelVersion,
        'status': status.name,
        'createdAt': createdAt.toIso8601String(),
        if (latencyMs != null) 'latencyMs': latencyMs,
      };

  factory Detection.fromJson(Map<String, dynamic> json) {
    return Detection(
      id: json['id'] as String,
      userId: json['userId'] as String,
      plantId: json['plantId'] as String?,
      diseaseId: json['diseaseId'] as String,
      imagePath: json['imagePath'] as String,
      confidence: (json['confidence'] as num).toDouble(),
      modelVersion: json['modelVersion'] as String,
      status: DetectionStatus.values.firstWhere(
        (s) => s.name == json['status'],
        orElse: () => DetectionStatus.success,
      ),
      createdAt: DateTime.parse(json['createdAt'] as String),
      latencyMs: (json['latencyMs'] as num?)?.toDouble(),
    );
  }
}
