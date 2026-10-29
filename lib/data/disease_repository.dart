import '../models/disease.dart';
import '../models/plant.dart';

/// Sumber data tanaman & penyakit yang dikelola di sisi aplikasi (bukan
/// di server ML), sesuai keputusan pada Laporan Tahap 2 bagian 4.1:
/// "server hanya mengembalikan label dan keyakinan, sedangkan penjelasan
/// dan rekomendasi dikelola di sisi aplikasi".
///
/// Pada MVP ini data disimpan sebagai daftar statis di dalam kode
/// (in-memory). Struktur kelas sengaja dipisah sebagai repository agar
/// pada tahap berikutnya sumber data ini dapat diganti tanpa mengubah
/// kode UI, misalnya dipindah ke berkas JSON lokal atau basis data.
class DiseaseRepository {
  static const List<Plant> _plants = [
    Plant(id: 'tomat', name: 'Tomat'),
    Plant(id: 'cabai', name: 'Cabai'),
    Plant(id: 'padi', name: 'Padi'),
    Plant(id: 'mangga', name: 'Mangga'),
  ];

  static const List<Disease> _diseases = [
    Disease(
      id: 'tomat_hawar_daun',
      plantId: 'tomat',
      labelApi: 'Tomato_Late_blight',
      name: 'Hawar Daun (Late Blight)',
      description:
          'Penyakit pada daun tomat yang ditandai bercak cokelat tidak '
          'beraturan dan dapat menyebar cepat pada kondisi lembap.',
      symptoms: 'Bercak cokelat kebasahan pada daun, menyebar dari tepi daun.',
      causes: 'Jamur Phytophthora infestans, berkembang pada kelembapan tinggi.',
      treatment:
          '1. Pisahkan tanaman yang terinfeksi parah.\n'
          '2. Kurangi kelembapan di sekitar tanaman.\n'
          '3. Tanyakan pilihan obat pada penyuluh setempat.',
    ),
    Disease(
      id: 'tomat_sehat',
      plantId: 'tomat',
      labelApi: 'Tomato_healthy',
      name: 'Tomat Sehat',
      description: 'Daun tomat tidak menunjukkan gejala penyakit.',
      symptoms: 'Warna daun hijau merata, tidak ada bercak.',
      causes: '-',
      treatment: 'Pertahankan penyiraman teratur dan pemupukan sesuai jadwal.',
      isHealthy: true,
    ),
    Disease(
      id: 'cabai_bercak_bakteri',
      plantId: 'cabai',
      labelApi: 'Pepper_Bacterial_spot',
      name: 'Bercak Bakteri',
      description: 'Infeksi bakteri yang menimbulkan bercak kecil pada daun cabai.',
      symptoms: 'Bercak kecil kehitaman dengan tepi kekuningan.',
      causes: 'Bakteri Xanthomonas campestris, menyebar lewat percikan air hujan.',
      treatment:
          '1. Buang daun yang terinfeksi berat.\n'
          '2. Hindari penyiraman dari atas daun.\n'
          '3. Konsultasikan penggunaan bakterisida pada penyuluh.',
    ),
    Disease(
      id: 'cabai_sehat',
      plantId: 'cabai',
      labelApi: 'Pepper_healthy',
      name: 'Cabai Sehat',
      description: 'Daun cabai tidak menunjukkan gejala penyakit.',
      symptoms: 'Warna daun hijau merata.',
      causes: '-',
      treatment: 'Pertahankan perawatan rutin dan pemantauan berkala.',
      isHealthy: true,
    ),
    Disease(
      id: 'padi_blas_daun',
      plantId: 'padi',
      labelApi: 'Rice_Blast',
      name: 'Blas Daun',
      description: 'Penyakit jamur yang umum menyerang tanaman padi.',
      symptoms: 'Bercak berbentuk belah ketupat dengan pusat abu-abu.',
      causes: 'Jamur Magnaporthe oryzae.',
      treatment:
          '1. Kurangi pemupukan nitrogen berlebih.\n'
          '2. Jaga jarak tanam agar sirkulasi udara baik.\n'
          '3. Konsultasikan fungisida yang sesuai pada penyuluh.',
    ),
    Disease(
      id: 'padi_sehat',
      plantId: 'padi',
      labelApi: 'Rice_healthy',
      name: 'Padi Sehat',
      description: 'Daun padi tidak menunjukkan gejala penyakit.',
      symptoms: 'Warna daun hijau merata.',
      causes: '-',
      treatment: 'Pertahankan pengairan dan pemupukan sesuai jadwal tanam.',
      isHealthy: true,
    ),
    Disease(
      id: 'mangga_antraknosa',
      plantId: 'mangga',
      labelApi: 'Mango_Anthracnose',
      name: 'Antraknosa',
      description:
          'Penyakit jamur yang umum menyerang daun, bunga, dan buah mangga, '
          'ditandai bercak hitam kecokelatan yang dapat meluas dan '
          'menyatu pada kondisi lembap.',
      symptoms:
          'Bercak cokelat kehitaman tidak beraturan pada daun, kadang '
          'dengan tepi kekuningan; pada serangan berat daun dapat mengering '
          'dan rontok.',
      causes: 'Jamur Colletotrichum gloeosporioides, berkembang pada musim hujan.',
      treatment:
          '1. Pangkas dan buang daun/ranting yang terinfeksi berat.\n'
          '2. Jaga sirkulasi udara dengan jarak tanam yang cukup.\n'
          '3. Konsultasikan penggunaan fungisida pada penyuluh setempat.',
    ),
    Disease(
      id: 'mangga_sehat',
      plantId: 'mangga',
      labelApi: 'Mango_healthy',
      name: 'Mangga Sehat',
      description: 'Daun mangga tidak menunjukkan gejala penyakit.',
      symptoms: 'Warna daun hijau merata, tidak ada bercak.',
      causes: '-',
      treatment: 'Pertahankan penyiraman dan pemupukan sesuai jadwal perawatan.',
      isHealthy: true,
    ),
  ];

  List<Plant> getPlants() => List.unmodifiable(_plants);

  List<Disease> getAllDiseases() => List.unmodifiable(_diseases);

  List<Disease> getDiseasesByPlant(String plantId) =>
      _diseases.where((d) => d.plantId == plantId).toList();

  Disease? findByLabelApi(String labelApi) {
    for (final d in _diseases) {
      if (d.labelApi == labelApi) return d;
    }
    return null;
  }

  Disease? findById(String id) {
    for (final d in _diseases) {
      if (d.id == id) return d;
    }
    return null;
  }

  Plant? findPlantById(String? id) {
    if (id == null) return null;
    for (final p in _plants) {
      if (p.id == id) return p;
    }
    return null;
  }
}
