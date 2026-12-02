import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:daunsehat_app/core/exceptions.dart';
import 'package:daunsehat_app/core/shell_navigation.dart';
import 'package:daunsehat_app/core/theme.dart';
import 'package:daunsehat_app/data/api_config_repository.dart';
import 'package:daunsehat_app/data/detection_repository.dart';
import 'package:daunsehat_app/data/disease_repository.dart';
import 'package:daunsehat_app/data/session_repository.dart';
import 'package:daunsehat_app/models/detection.dart';
import 'package:daunsehat_app/models/plant.dart';
import 'package:daunsehat_app/providers/auth_provider.dart';
import 'package:daunsehat_app/providers/history_provider.dart';
import 'package:daunsehat_app/providers/scan_provider.dart';
import 'package:daunsehat_app/routes.dart';
import 'package:daunsehat_app/services/auth_service.dart';
import 'package:daunsehat_app/services/image_service.dart';
import 'package:daunsehat_app/services/ml_api_service.dart';
import 'package:daunsehat_app/ui/screens/history/history_detail_screen.dart';
import 'package:daunsehat_app/ui/screens/history/history_screen.dart';
import 'package:daunsehat_app/ui/screens/home/beranda_screen.dart';
import 'package:daunsehat_app/ui/screens/library/disease_library_screen.dart';
import 'package:daunsehat_app/ui/screens/profile/profile_screen.dart';
import 'package:daunsehat_app/ui/screens/scan/low_confidence_screen.dart';
import 'package:daunsehat_app/ui/screens/scan/network_error_screen.dart';
import 'package:daunsehat_app/ui/screens/scan/preview_screen.dart';
import 'package:daunsehat_app/ui/screens/scan/result_screen.dart';
import 'package:daunsehat_app/ui/screens/scan/scan_screen.dart';
import 'package:daunsehat_app/ui/widgets/validators.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Uint8List _makeJpeg({int w = 800, int h = 600}) {
  final image = img.Image(width: w, height: h);
  img.fill(image, color: img.ColorRgb8(50, 140, 55));
  return Uint8List.fromList(img.encodeJpg(image, quality: 88));
}

Uint8List _makePng({int w = 640, int h = 480}) {
  final image = img.Image(width: w, height: h);
  img.fill(image, color: img.ColorRgb8(45, 135, 60));
  return Uint8List.fromList(img.encodePng(image));
}

Widget _wrapWithProviders({
  required Widget home,
  AuthProvider? auth,
  ScanProvider? scan,
  HistoryProvider? history,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>.value(value: auth ?? AuthProvider()),
      ChangeNotifierProvider<ScanProvider>.value(value: scan ?? ScanProvider()),
      ChangeNotifierProvider<HistoryProvider>.value(
        value: history ?? HistoryProvider(),
      ),
    ],
    child: MaterialApp(
      theme: AppTheme.light,
      home: home,
      routes: {
        Routes.login: (_) => const Scaffold(body: Text('Halaman Login')),
      },
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Bagian 1: Autentikasi & Keamanan Akun (TC-01 s.d. TC-10)', () {
    test('TC-01: Registrasi akun baru dengan masukan valid berhasil', () async {
      final auth = AuthProvider();
      final ok = await auth.register(
        name: 'Budi Petani',
        email: 'budi@desa.id',
        password: 'password123',
      );
      expect(ok, isTrue);
      expect(auth.currentUser?.name, 'Budi Petani');
    });

    test('TC-02: Validasi menolak nama kosong saat registrasi', () {
      expect(Validators.required('', field: 'Nama'), isNotNull);
    });

    test('TC-03: Validasi menolak format email tidak valid', () {
      expect(Validators.email('budi-tanpa-domain'), isNotNull);
    });

    test('TC-04: Validasi menolak kata sandi kurang dari 8 karakter', () {
      expect(Validators.password('1234567'), isNotNull);
    });

    test('TC-05: Validasi menolak konfirmasi kata sandi berbeda', () {
      final check = Validators.confirmPassword(() => 'password123');
      expect(check('password999'), isNotNull);
    });

    test('TC-06: Registrasi menolak email yang sudah terdaftar (case-insensitive)', () async {
      final auth = AuthProvider();
      await auth.register(name: 'A', email: 'petani@desa.id', password: 'password123');
      final second = await auth.register(
        name: 'B',
        email: 'PETANI@desa.id',
        password: 'password456',
      );
      expect(second, isFalse);
      expect(auth.errorMessage, contains('terdaftar'));
    });

    test('TC-07: Login berhasil dengan kredensial terdaftar & sesi tersimpan', () async {
      final service = AuthService();
      await service.register(name: 'Siti', email: 'siti@desa.id', password: 'password123');

      final auth = AuthProvider(authService: service);
      final ok = await auth.login(email: 'siti@desa.id', password: 'password123');
      expect(ok, isTrue);

      final savedUser = await SessionRepository().getUser();
      final savedToken = await SessionRepository().getToken();
      expect(savedUser?.email, 'siti@desa.id');
      expect(savedToken, isNotNull);
    });

    test('TC-08: Login ditolak bila kata sandi salah', () async {
      final auth = AuthProvider();
      await auth.register(name: 'Siti', email: 'siti@desa.id', password: 'password123');
      await auth.logout();

      final ok = await auth.login(email: 'siti@desa.id', password: 'salahsandi');
      expect(ok, isFalse);
      expect(auth.errorMessage, isNotNull);
    });

    test('TC-09: Login ditolak bila email belum terdaftar', () async {
      final auth = AuthProvider();
      final ok = await auth.login(email: 'belumada@desa.id', password: 'password123');
      expect(ok, isFalse);
      expect(auth.errorMessage, isNotNull);
    });

    test('TC-10: Kata sandi tersimpan sebagai hash SHA-256 ber-salt unik (Regresi E-05)', () async {
      final svc = AuthService();
      await svc.register(name: 'U1', email: 'u1@desa.id', password: 'passwordSama123');
      await svc.register(name: 'U2', email: 'u2@desa.id', password: 'passwordSama123');
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('registered_users')!;
      expect(raw.contains('passwordSama123'), isFalse);
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      expect(decoded['u1@desa.id']['salt'], isNot(decoded['u2@desa.id']['salt']));
    });
  });

  group('Bagian 2: Beranda & Pemilihan Tanaman (TC-11 s.d. TC-13)', () {
    testWidgets('TC-11: Beranda menampilkan sapaan pengguna & tombol Mulai Periksa', (tester) async {
      final auth = AuthProvider();
      await auth.register(name: 'Pak Tani', email: 'tani@desa.id', password: 'password123');

      await tester.pumpWidget(_wrapWithProviders(home: const BerandaScreen(), auth: auth));
      await tester.pumpAndSettle();

      expect(find.text('Halo, Pak Tani'), findsOneWidget);
      expect(find.text('Mulai Periksa'), findsOneWidget);
    });

    testWidgets('TC-12: Tombol Lihat semua di Beranda mengaktifkan navigasi tab Riwayat (Regresi E-04)', (tester) async {
      final auth = AuthProvider();
      await auth.register(name: 'Pak Tani', email: 'tani@desa.id', password: 'password123');
      ShellNavigation.request.value = 0;

      await tester.pumpWidget(_wrapWithProviders(home: const BerandaScreen(), auth: auth));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Lihat semua'));
      await tester.pump();
      expect(ShellNavigation.request.value, ShellNavigation.tabRiwayat);
    });

    testWidgets('TC-13: Pemilihan dan pembatalan chip jenis tanaman pada ScanScreen', (tester) async {
      final scan = ScanProvider();
      await tester.pumpWidget(_wrapWithProviders(home: const ScanScreen(), scan: scan));

      await tester.tap(find.text('Tomat'));
      await tester.pump();
      expect(scan.selectedPlant?.id, 'tomat');

      await tester.tap(find.text('Tomat'));
      await tester.pump();
      expect(scan.selectedPlant, isNull);
    });
  });

  group('Bagian 3: Validasi Format, Kompresi & Pratinjau Citra (TC-14 s.d. TC-19)', () {
    test('TC-14: Menerima foto format JPEG yang valid', () async {
      final svc = ImageService();
      final out = await svc.validateAndCompress(
        XFile.fromData(_makeJpeg(), name: 'daun.jpg'),
      );
      expect(out.mimeType, 'image/jpeg');
      expect(out.bytes, isNotEmpty);
    });

    test('TC-15: Menerima foto format PNG valid & mengonversi ke JPEG terkompresi', () async {
      final svc = ImageService();
      final out = await svc.validateAndCompress(
        XFile.fromData(_makePng(), name: 'daun.png'),
      );
      expect(out.mimeType, 'image/jpeg');
      expect(out.bytes.length, greaterThan(100));
    });

    test('TC-16: Menolak berkas gambar kosong (0 byte)', () async {
      final svc = ImageService();
      expect(
        () => svc.validateAndCompress(XFile.fromData(Uint8List(0), name: 'kosong.jpg')),
        throwsA(isA<InvalidImageException>()),
      );
    });

    test('TC-17: Menolak berkas bukan gambar / korup', () async {
      final svc = ImageService();
      expect(
        () => svc.validateAndCompress(
          XFile.fromData(Uint8List.fromList([1, 2, 3, 4, 5]), name: 'bukan.pdf'),
        ),
        throwsA(isA<InvalidImageException>()),
      );
    });

    test('TC-18: Meresize citra besar (1800x1200) menjadi <= 1024px dan ukuran < 1 MB', () async {
      final svc = ImageService();
      final out = await svc.validateAndCompress(
        XFile.fromData(_makeJpeg(w: 1800, h: 1200), name: 'kamera.jpg'),
      );
      final decoded = img.decodeImage(out.bytes)!;
      expect(decoded.width, 1024);
      expect(out.bytes.length, lessThan(1024 * 1024));
    });

    testWidgets('TC-19: Pratinjau menampilkan ukuran kompresi & Ulangi Foto mereset gambar', (tester) async {
      final scan = ScanProvider();
      await scan.loadFromXFile(XFile.fromData(_makeJpeg(w: 900, h: 900), name: 'daun.jpg'));

      await tester.pumpWidget(_wrapWithProviders(home: const PreviewScreen(), scan: scan));
      expect(find.textContaining('dikompresi'), findsOneWidget);

      scan.retakePhoto();
      expect(scan.compressedImage, isNull);
      expect(scan.step, ScanStep.pickingImage);
    });
  });

  group('Bagian 4: Deteksi REST ML, Keyakinan Rendah & Ketahanan Jaringan (TC-20 s.d. TC-29)', () {
    testWidgets('TC-20: Deteksi penyakit berhasil menampilkan nama penyakit, rekomendasi & latensi (Regresi E-01)', (tester) async {
      final client = MockClient((_) async => http.Response(
            jsonEncode({
              'status': 'success',
              'prediction': {'label': 'Tomato_Late_blight', 'confidence': 0.92},
              'model_version': '1.0.0-mobilenetv2-onnx',
              'inference_ms': 22.0,
            }),
            200,
          ));
      final scan = ScanProvider(mlApiService: RestMlApiService(baseUrl: 'http://localhost:8000', client: client));
      await scan.loadFromXFile(XFile.fromData(_makeJpeg(w: 400, h: 400), name: 'tomat.jpg'));
      await scan.submit(userId: 'u1');

      await tester.pumpWidget(_wrapWithProviders(home: const ResultScreen(), scan: scan));
      expect(find.text('Hawar Daun (Late Blight)'), findsOneWidget);
      expect(find.text('Rekomendasi Penanganan'), findsOneWidget);
      expect(find.textContaining('1.0.0-mobilenetv2-onnx'), findsOneWidget);
    });

    testWidgets('TC-21: Gangguan tanpa koneksi internet menampilkan halaman Galat Jaringan Offline', (tester) async {
      final client = MockClient((_) async => throw const SocketException('Offline'));
      final scan = ScanProvider(mlApiService: RestMlApiService(baseUrl: 'http://localhost:8000', client: client));
      await scan.loadFromXFile(XFile.fromData(_makeJpeg(w: 300, h: 300), name: 'leaf.jpg'));
      await scan.submit(userId: 'u1');

      await tester.pumpWidget(_wrapWithProviders(home: const NetworkErrorScreen(), scan: scan));
      expect(find.text('Tidak ada koneksi internet'), findsOneWidget);
      expect(find.text('Coba Lagi'), findsOneWidget);
    });

    testWidgets('TC-22: Gangguan server HTTP 500 menampilkan judul Server sedang bermasalah', (tester) async {
      final client = MockClient((_) async => http.Response(
            jsonEncode({'status': 'error', 'message': 'Server sedang bermasalah.'}),
            500,
          ));
      final scan = ScanProvider(mlApiService: RestMlApiService(baseUrl: 'http://localhost:8000', client: client));
      await scan.loadFromXFile(XFile.fromData(_makeJpeg(w: 300, h: 300), name: 'leaf.jpg'));
      await scan.submit(userId: 'u1');

      await tester.pumpWidget(_wrapWithProviders(home: const NetworkErrorScreen(), scan: scan));
      expect(find.text('Server sedang bermasalah'), findsOneWidget);
    });

    testWidgets('TC-23: Gangguan timeout menampilkan judul Permintaan melebihi batas waktu', (tester) async {
      final client = MockClient((_) async {
        throw TimeoutException('Request timeout');
      });
      final scan = ScanProvider(
        mlApiService: RestMlApiService(
          baseUrl: 'http://localhost:8000',
          client: client,
        ),
      );
      await scan.loadFromXFile(XFile.fromData(_makeJpeg(w: 300, h: 300), name: 'leaf.jpg'));
      await scan.submit(userId: 'u1');

      await tester.pumpWidget(_wrapWithProviders(home: const NetworkErrorScreen(), scan: scan));
      expect(find.text('Permintaan melebihi batas waktu'), findsOneWidget);
    });

    testWidgets('TC-24: Daun sehat menampilkan lencana Sehat tanpa bagian Rekomendasi Penanganan penyakit', (tester) async {
      final client = MockClient((_) async => http.Response(
            jsonEncode({
              'status': 'success',
              'prediction': {'label': 'Pepper_healthy', 'confidence': 0.95},
              'model_version': '1.0.0-mobilenetv2-onnx',
            }),
            200,
          ));
      final scan = ScanProvider(mlApiService: RestMlApiService(baseUrl: 'http://localhost:8000', client: client));
      await scan.loadFromXFile(XFile.fromData(_makeJpeg(w: 300, h: 300), name: 'cabai.jpg'));
      await scan.submit(userId: 'u1');

      await tester.pumpWidget(_wrapWithProviders(home: const ResultScreen(), scan: scan));
      expect(find.text('Sehat'), findsOneWidget);
      expect(find.text('Cabai Sehat'), findsOneWidget);
      expect(find.text('Rekomendasi Penanganan'), findsNothing);
    });

    testWidgets('TC-25: Keyakinan rendah (<70%) menampilkan persentase tepat di LowConfidenceScreen', (tester) async {
      final client = MockClient((_) async => http.Response(
            jsonEncode({
              'status': 'success',
              'prediction': {'label': 'Rice_Blast', 'confidence': 0.58},
              'model_version': '1.0.0-mobilenetv2-onnx',
            }),
            200,
          ));
      final scan = ScanProvider(mlApiService: RestMlApiService(baseUrl: 'http://localhost:8000', client: client));
      await scan.loadFromXFile(XFile.fromData(_makeJpeg(w: 300, h: 300), name: 'padi.jpg'));
      await scan.submit(userId: 'u1');

      await tester.pumpWidget(_wrapWithProviders(home: const LowConfidenceScreen(), scan: scan));
      expect(find.text('Keyakinan rendah (58%)'), findsOneWidget);
    });

    test('TC-26: Foto Ulang pada keyakinan rendah mereset state tanpa menyimpan ke riwayat', () async {
      final client = MockClient((_) async => http.Response(
            jsonEncode({
              'status': 'success',
              'prediction': {'label': 'Rice_Blast', 'confidence': 0.50},
              'model_version': '1.0.0-mobilenetv2-onnx',
            }),
            200,
          ));
      final repo = DetectionRepository();
      final scan = ScanProvider(
        mlApiService: RestMlApiService(baseUrl: 'http://localhost:8000', client: client),
        detectionRepository: repo,
      );
      await scan.loadFromXFile(XFile.fromData(_makeJpeg(w: 300, h: 300), name: 'padi.jpg'));
      await scan.submit(userId: 'u1');
      expect(scan.step, ScanStep.lowConfidence);

      scan.reset();
      expect(await repo.getAll('u1'), isEmpty);
    });

    test('TC-27: Tetap Lihat Hasil pada keyakinan rendah menyimpan status lowConfidence', () async {
      final client = MockClient((_) async => http.Response(
            jsonEncode({
              'status': 'success',
              'prediction': {'label': 'Rice_Blast', 'confidence': 0.52},
              'model_version': '1.0.0-mobilenetv2-onnx',
            }),
            200,
          ));
      final repo = DetectionRepository();
      final scan = ScanProvider(
        mlApiService: RestMlApiService(baseUrl: 'http://localhost:8000', client: client),
        detectionRepository: repo,
      );
      await scan.loadFromXFile(XFile.fromData(_makeJpeg(w: 300, h: 300), name: 'padi.jpg'));
      await scan.submit(userId: 'u1');
      await scan.acceptLowConfidenceResult(userId: 'u1');

      final items = await repo.getAll('u1');
      expect(items.single.status, DetectionStatus.lowConfidence);
    });

    test('TC-28: Reset saat memproses mengembalikan langkah ke pickingImage dengan bersih', () {
      final scan = ScanProvider();
      scan.step = ScanStep.uploading;
      scan.reset();
      expect(scan.step, ScanStep.pickingImage);
      expect(scan.compressedImage, isNull);
    });

    test('TC-29: Retry pascagangguan jaringan berhasil & riwayat tetap terbaca saat offline', () async {
      var online = false;
      final client = MockClient((_) async {
        if (!online) throw const SocketException('Offline');
        return http.Response(
          jsonEncode({
            'status': 'success',
            'prediction': {'label': 'Mango_Anthracnose', 'confidence': 0.89},
            'model_version': '1.0.0-mobilenetv2-onnx',
          }),
          200,
        );
      });
      final repo = DetectionRepository();
      final scan = ScanProvider(
        mlApiService: RestMlApiService(baseUrl: 'http://localhost:8000', client: client),
        detectionRepository: repo,
      );
      await scan.loadFromXFile(XFile.fromData(_makeJpeg(w: 300, h: 300), name: 'mangga.jpg'));

      await scan.submit(userId: 'u1');
      expect(scan.step, ScanStep.networkError);

      online = true;
      await scan.retrySubmit(userId: 'u1');
      expect(scan.step, ScanStep.success);

      // Matikan jaringan lagi: riwayat lokal tetap dapat dimuat penuh
      online = false;
      final history = HistoryProvider(detectionRepository: repo);
      await history.load('u1');
      expect(history.items.length, 1);
      expect(history.items.first.disease?.name, 'Antraknosa');
    });
  });

  group('Bagian 5: Riwayat, Pustaka Penyakit, Profil & Validasi E-02 (TC-30 s.d. TC-38)', () {
    test('TC-30: Riwayat terisolasi per akun pengguna yang sedang login', () async {
      final repo = DetectionRepository();
      await repo.add(Detection(
        id: '1',
        userId: 'user-A',
        diseaseId: 'tomat_sehat',
        imagePath: 'data:image/jpeg;base64,',
        confidence: 0.90,
        modelVersion: '1.0.0',
        status: DetectionStatus.success,
        createdAt: DateTime(2026, 11, 1),
      ));
      await repo.add(Detection(
        id: '2',
        userId: 'user-B',
        diseaseId: 'padi_blas_daun',
        imagePath: 'data:image/jpeg;base64,',
        confidence: 0.88,
        modelVersion: '1.0.0',
        status: DetectionStatus.success,
        createdAt: DateTime(2026, 11, 2),
      ));

      expect((await repo.getAll('user-A')).single.id, '1');
      expect((await repo.getAll('user-B')).single.id, '2');
    });

    testWidgets('TC-31: Riwayat kosong menampilkan pesan kosong & tombol Periksa Daun (Regresi E-04)', (tester) async {
      final auth = AuthProvider();
      await auth.register(name: 'Ani', email: 'ani@desa.id', password: 'password123');

      await tester.pumpWidget(_wrapWithProviders(home: const HistoryScreen(), auth: auth));
      await tester.pumpAndSettle();

      expect(find.text('Belum ada riwayat deteksi.'), findsOneWidget);
      expect(find.text('Periksa Daun'), findsOneWidget);
    });

    testWidgets('TC-32: Detail riwayat menampilkan penjelasan & penanganan penyakit tersimpan', (tester) async {
      final diseaseRepo = DiseaseRepository();
      final item = HistoryItem(
        detection: Detection(
          id: 'det-1',
          userId: 'u1',
          plantId: 'cabai',
          diseaseId: 'cabai_bercak_bakteri',
          imagePath: 'data:image/jpeg;base64,',
          confidence: 0.87,
          modelVersion: '1.0.0-mobilenetv2-onnx',
          status: DetectionStatus.success,
          createdAt: DateTime(2026, 11, 10),
        ),
        disease: diseaseRepo.findById('cabai_bercak_bakteri'),
        plant: diseaseRepo.findPlantById('cabai'),
      );

      await tester.pumpWidget(_wrapWithProviders(home: HistoryDetailScreen(item: item)));
      expect(find.text('Bercak Bakteri'), findsOneWidget);
      expect(find.text('Tingkat keyakinan 87%'), findsOneWidget);
      expect(find.text('Rekomendasi Penanganan'), findsOneWidget);
    });

    test('TC-33: Menghapus item riwayat memperbarui daftar riwayat pengguna', () async {
      final repo = DetectionRepository();
      await repo.add(Detection(
        id: 'hapus-1',
        userId: 'u1',
        diseaseId: 'mangga_sehat',
        imagePath: 'data:image/jpeg;base64,',
        confidence: 0.93,
        modelVersion: '1.0.0',
        status: DetectionStatus.success,
        createdAt: DateTime.now(),
      ));
      final history = HistoryProvider(detectionRepository: repo);
      await history.load('u1');
      expect(history.items.length, 1);

      await history.delete('hapus-1', 'u1');
      expect(history.items, isEmpty);
    });

    testWidgets('TC-34: Pustaka Penyakit menampilkan seluruh 8 entri penyakit/tanaman', (tester) async {
      await tester.pumpWidget(_wrapWithProviders(home: const DiseaseLibraryScreen()));
      expect(DiseaseRepository().getAllDiseases().length, 8);
      expect(find.text('Hawar Daun (Late Blight)'), findsOneWidget);
    });

    testWidgets('TC-35: Pencarian & filter tanaman pada Pustaka Penyakit menyaring entri secara tepat', (tester) async {
      await tester.pumpWidget(_wrapWithProviders(home: const DiseaseLibraryScreen()));

      await tester.tap(find.widgetWithText(ChoiceChip, 'Padi'));
      await tester.pumpAndSettle();
      expect(find.text('Blas Daun'), findsOneWidget);
      expect(find.text('Hawar Daun (Late Blight)'), findsNothing);

      await tester.enterText(find.byType(TextField), 'Sehat');
      await tester.pumpAndSettle();
      expect(find.text('Padi Sehat'), findsOneWidget);
      expect(find.text('Blas Daun'), findsNothing);
    });

    testWidgets('TC-36: Profil menampilkan akun, Pengaturan Server ML, dan Logout menghapus sesi', (tester) async {
      final auth = AuthProvider();
      await auth.register(name: 'Rudi', email: 'rudi@desa.id', password: 'password123');
      await ApiConfigRepository().setBaseUrl('http://192.168.1.50:8000');

      await tester.pumpWidget(_wrapWithProviders(home: const ProfileScreen(), auth: auth));
      await tester.pumpAndSettle();

      expect(find.text('Rudi'), findsWidgets);
      expect(find.text('Pengaturan Server ML'), findsOneWidget);
      expect(find.text('http://192.168.1.50:8000'), findsOneWidget);

      await tester.tap(find.text('Keluar'));
      await tester.pumpAndSettle();
      expect(auth.currentUser, isNull);
    });

    testWidgets('TC-37: E-02 Foto bukan daun ditolak server & menampilkan halaman Validasi Foto', (tester) async {
      final client = MockClient((_) async => http.Response(
            jsonEncode({
              'status': 'error',
              'error_code': 'NOT_A_LEAF',
              'message': 'Objek pada foto tidak terdeteksi sebagai daun tanaman.',
            }),
            400,
          ));
      final scan = ScanProvider(mlApiService: RestMlApiService(baseUrl: 'http://localhost:8000', client: client));
      await scan.loadFromXFile(XFile.fromData(_makeJpeg(w: 300, h: 300), name: 'kursi.jpg'));
      await scan.submit(userId: 'u1');

      await tester.pumpWidget(_wrapWithProviders(home: const NetworkErrorScreen(), scan: scan));
      expect(find.text('Foto tidak dapat dianalisis'), findsOneWidget);
      expect(find.text('Foto Ulang / Pilih Tanaman'), findsOneWidget);
    });

    testWidgets('TC-38: E-02 Tanaman tidak cocok ditolak server & menampilkan peringatan Tanaman tidak sesuai', (tester) async {
      final client = MockClient((_) async => http.Response(
            jsonEncode({
              'status': 'error',
              'error_code': 'PLANT_MISMATCH',
              'message': 'Foto daun terdeteksi sebagai tanaman Tomat, tidak sesuai pilihan Mangga.',
            }),
            400,
          ));
      final scan = ScanProvider(mlApiService: RestMlApiService(baseUrl: 'http://localhost:8000', client: client));
      scan.selectPlant(const DiseaseRepositorySnapshot().mangga);
      await scan.loadFromXFile(XFile.fromData(_makeJpeg(w: 300, h: 300), name: 'tomat.jpg'));
      await scan.submit(userId: 'u1');

      await tester.pumpWidget(_wrapWithProviders(home: const NetworkErrorScreen(), scan: scan));
      expect(find.text('Tanaman tidak sesuai'), findsOneWidget);
      expect(find.textContaining('Tomat'), findsOneWidget);
    });
  });
}

class DiseaseRepositorySnapshot {
  const DiseaseRepositorySnapshot();
  Plant get mangga => DiseaseRepository().findPlantById('mangga')!;
}
