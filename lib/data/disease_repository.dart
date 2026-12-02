import '../models/disease.dart';
import '../models/plant.dart';

/// Sumber data tanaman & penyakit yang telah diselaraskan dengan rujukan
/// fitopatologi pertanian (gejala visual, taksonomi patogen, dan penanganan
/// budidaya awal yang aman sebelum konsultasi penyuluh).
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
          'Penyakit destruktif pada daun tomat yang ditandai bercak cokelat '
          'kehitaman kebasahan (water-soaked) dan menyebar cepat saat udara '
          'sejuk serta kelembapan tinggi.',
      symptoms:
          'Bercak cokelat tua kebasahan mulai dari tepi atau ujung daun yang '
          'meluas cepat; pada cuaca lembap sering tampak lapisan spora putih '
          'tipis di permukaan bawah daun.',
      causes:
          'Patogen oomisetes (cendawan semu) Phytophthora infestans, dipicu '
          'kelembapan tinggi (>85%) dan suhu sejuk-lembap.',
      treatment:
          '1. Pangkas dan musnahkan bagian tanaman yang terinfeksi berat di luar lahan.\n'
          '2. Perbaiki sirkulasi udara antar-tanaman dan hindari penyiraman curah dari atas tajuk.\n'
          '3. Konsultasikan penggunaan fungisida berbahan aktif yang tepat pada penyuluh pertanian setempat.',
    ),
    Disease(
      id: 'tomat_sehat',
      plantId: 'tomat',
      labelApi: 'Tomato_healthy',
      name: 'Tomat Sehat',
      description:
          'Daun tomat dalam kondisi fisiologis baik dan tidak menunjukkan '
          'gejala bercak patogen maupun nekrosis.',
      symptoms: 'Permukaan daun hijau segar merata, tulang daun normal, tanpa bercak.',
      causes: '-',
      treatment:
          'Pertahankan sanitasi kebun, penyiraman teratur di pangkal batang, '
          'serta pemupukan berimbang sesuai fase tumbuh.',
      isHealthy: true,
    ),
    Disease(
      id: 'cabai_bercak_bakteri',
      plantId: 'cabai',
      labelApi: 'Pepper_Bacterial_spot',
      name: 'Bercak Bakteri',
      description:
          'Infeksi bakteri pada daun cabai yang menimbulkan bercak nekrotik '
          'kecil dan memicu kerontokan daun pada serangan lanjut.',
      symptoms:
          'Bercak kecil kebasahan berwarna cokelat tua hingga kehitaman dengan '
          'tepi kekuningan (halo klorotik); daun terserang mudah menguning dan gugur.',
      causes:
          'Bakteri Xanthomonas campestris pv. vesicatoria (Xanthomonas euvesicatoria), '
          'menyebar melalui percikan air hujan, alat pertanian, atau benih terinfeksi.',
      treatment:
          '1. Kumpulkan dan musnahkan daun gugur maupun daun yang terinfeksi parah.\n'
          '2. Gunakan mulsa dan hindari penyiraman dari atas daun untuk menekan percikan air.\n'
          '3. Konsultasikan pengendalian bakterisida tembaga/hayati pada penyuluh setempat.',
    ),
    Disease(
      id: 'cabai_sehat',
      plantId: 'cabai',
      labelApi: 'Pepper_healthy',
      name: 'Cabai Sehat',
      description:
          'Daun cabai tampak segar dan bebas dari gejala bercak bakteri, '
          'antraknosa, maupun klorosis patogenik.',
      symptoms: 'Helai daun hijau merata, tepi rata tidak menggulung, tanpa bercak.',
      causes: '-',
      treatment:
          'Lanjutkan perawatan rutin, drainase bedengan yang baik, serta '
          'pemantauan hama-penyakit secara berkala.',
      isHealthy: true,
    ),
    Disease(
      id: 'padi_blas_daun',
      plantId: 'padi',
      labelApi: 'Rice_Blast',
      name: 'Blas Daun',
      description:
          'Penyakit utama tanaman padi yang menyerang helai daun pada fase '
          'vegetatif dan berpotensi berlanjut menjadi blas leher malai.',
      symptoms:
          'Bercak khas berbentuk belah ketupat (mata/spindle) meruncing di '
          'kedua ujung dengan pusat abu-abu keputihan dan tepi cokelat kemerahan.',
      causes:
          'Jamur Pyricularia oryzae (teleomorf: Magnaporthe oryzae), dipicu '
          'embun berkepanjangan, jarak tanam terlalu rapat, dan pupuk nitrogen (Urea) berlebih.',
      treatment:
          '1. Hindari pemupukan nitrogen (Urea) berlebihan dan imbangi dengan kalium (K).\n'
          '2. Atur jarak tanam (mis. jajar legowo) serta pengairan berselang agar kelembapan tajuk turun.\n'
          '3. Konsultasikan aplikasi fungisida sasaran blas pada petugas POPT/penyuluh setempat.',
    ),
    Disease(
      id: 'padi_sehat',
      plantId: 'padi',
      labelApi: 'Rice_healthy',
      name: 'Padi Sehat',
      description:
          'Helai daun padi sehat tanpa lesi belah ketupat maupun hawar daun.',
      symptoms: 'Daun hijau segar merata, tegak proporsional, tanpa bercak nekrotik.',
      causes: '-',
      treatment:
          'Pertahankan pengaturan air berselang dan pemupukan berimbang sesuai kalender tanam.',
      isHealthy: true,
    ),
    Disease(
      id: 'mangga_antraknosa',
      plantId: 'mangga',
      labelApi: 'Mango_Anthracnose',
      name: 'Antraknosa',
      description:
          'Penyakit jamur utama pada tanaman mangga yang menyerang daun muda, '
          'malai bunga, hingga buah, terutama saat curah hujan tinggi.',
      symptoms:
          'Bercak cokelat tua hingga hitam tidak beraturan pada helaian atau '
          'tepi daun; bercak meluas dan menyatu sehingga jaringan daun mengering, '
          'pecah/berlubang (shot-hole), dan rontok.',
      causes:
          'Jamur Colletotrichum gloeosporioides, berkembang pesat pada musim hujan '
          'dan tajuk pohon yang rimbun-lembap.',
      treatment:
          '1. Lakukan pemangkasan sanitasi pada ranting/daun terinfeksi agar cahaya matahari masuk ke tajuk.\n'
          '2. Bersihkan sisa guguran daun dan ranting sakit di bawah kanopi pohon.\n'
          '3. Konsultasikan jadwal penyemprotan fungisida pelindung (terutama fase tunas/bunga) pada penyuluh setempat.',
    ),
    Disease(
      id: 'mangga_sehat',
      plantId: 'mangga',
      labelApi: 'Mango_healthy',
      name: 'Mangga Sehat',
      description:
          'Daun mangga sehat, mengilap normal, tanpa gejala nekrosis antraknosa.',
      symptoms: 'Warna daun hijau merata, permukaan utuh tanpa bercak hitam.',
      causes: '-',
      treatment:
          'Pertahankan pemangkasan pemeliharaan tajuk, sanitasi kebun, dan pemupukan rutin.',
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
