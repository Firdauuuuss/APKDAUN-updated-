/// Model data penyakit (entitas `diseases` pada rancangan basis data Tahap 2).
///
/// [labelApi] adalah kunci pencocokan antara label yang dikembalikan oleh
/// ML API (mis. "Tomato_Late_blight") dengan data penjelasan & rekomendasi
/// yang dikelola di sisi aplikasi (lihat [DiseaseRepository]).
class Disease {
  final String id;
  final String plantId;
  final String labelApi;
  final String name;
  final String description;
  final String symptoms;
  final String causes;
  final String treatment;
  final bool isHealthy;

  const Disease({
    required this.id,
    required this.plantId,
    required this.labelApi,
    required this.name,
    required this.description,
    required this.symptoms,
    required this.causes,
    required this.treatment,
    this.isHealthy = false,
  });
}
