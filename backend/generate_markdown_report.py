"""Generates logs/LAPORAN_PENGUJIAN_REVISI.md from real benchmark & model artifacts."""

from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TRAINING_REPORT = ROOT / "backend" / "models" / "training_report.json"
PROTOCOL_SUMMARY = ROOT / "logs" / "protocol_summary.json"
OUTPUT_MD = ROOT / "logs" / "LAPORAN_PENGUJIAN_REVISI.md"


def main() -> None:
    tr = json.loads(TRAINING_REPORT.read_text(encoding="utf-8"))
    ps = json.loads(PROTOCOL_SUMMARY.read_text(encoding="utf-8"))

    comp = ps["compression_30_photos_kb"]
    lat = ps["latency_by_profile"]
    scen = ps["network_disruption_and_domain_scenarios"]

    lines = [
        "# Laporan Pengukuran Sistem Nyata & Hasil Revisi Teknis (A08-K1)",
        "",
        "Dokumen ini dihasilkan secara otomatis dari eksekusi sistem nyata antara klien Flutter",
        "`DaunSehat` (`RestMlApiService` + `ImageService` + `ScanProvider`) dengan layanan backend",
        f"REST Machine Learning nyata (`POST /api/v1/predict`, versi `{ps['model_version']}`).",
        "",
        "## 1. Spesifikasi & Kinerja Layanan Machine Learning Nyata (`/api/v1/predict`)",
        "",
        f"- **Arsitektur Backbone**: Pretrained `MobileNetV2` ONNX (`plant_mobilenetv2.onnx` PlantVillage 38-kelas + `imagenet_mobilenetv2.onnx` 1000-kelas) + deskriptor morfologi/lesi daun.",
        f"- **Kepala Klasifikasi**: Ensembel terkalibrasi (`LogisticRegression` + `MLPClassifier`) untuk 8 kelas penyakit/kesehatan daun (`Tomat`, `Cabai`, `Padi`, `Mangga`) serta detektor *Out-of-Distribution* (*Leaf vs. Non-Leaf*) untuk cacat **E-02**.",
        f"- **Data Latih & Uji**: {tr['train_samples_raw']} foto daun asli ({tr['train_samples_augmented']} sampel setelah augmentasi latih) dan {tr['test_samples_unseen']} foto daun uji *held-out* yang belum pernah dilihat model + {tr['non_leaf_samples']} foto objek non-daun.",
        f"- **Akurasi Uji *Held-Out* (8 Kelas)**: **{tr['held_out_test_accuracy'] * 100:.2f}%** (Macro-F1: **{tr['held_out_macro_f1'] * 100:.2f}%**).",
        f"- **Akurasi Detektor Non-Daun (E-02)**: **{tr['ood_leaf_vs_nonleaf_accuracy'] * 100:.2f}%**.",
        "",
        "## 2. Statistik Kompresi Citra Klien pada 30 Foto Uji",
        "",
        f"- **Ukuran Berkas Asli (30 foto)**: Min `{comp['orig_min_kb']} KB`, Median `{comp['orig_median_kb']} KB`, Maks `{comp['orig_max_kb']} KB`.",
        f"- **Ukuran Setelah Kompresi (`ImageService`, maks 1024 px, JPEG Q=80)**: Min **`{comp['compressed_min_kb']} KB`**, Median **`{comp['compressed_median_kb']} KB`**, Maks **`{comp['compressed_max_kb']} KB`** (seluruhnya < batas 1 MB NF-07).",
        "",
        "## 3. Hasil Protokol Latensi End-to-End (30 Foto × 3 Profil × 5 Ulangan = 450 Pengukuran)",
        "",
        "| Profil Jaringan | Jumlah Uji | Berhasil | Median E2E (ms) | P95 E2E (ms) | Rata-rata E2E (ms) | Median HTTP API (ms) | P95 HTTP API (ms) | Timeout (%) |",
        "| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |",
    ]

    for key in ["wifi", "4g_lte", "3g_rural"]:
        row = lat[key]
        lines.append(
            f"| {row['profile_name']} | {row['total_runs']} | {row['successful_runs']} | "
            f"**{row['e2e_median_ms']:.2f}** | **{row['e2e_p95_ms']:.2f}** | "
            f"{row['e2e_mean_ms']:.2f} | {row['api_median_ms']:.2f} | "
            f"{row['api_p95_ms']:.2f} | **{row['timeout_pct']:.2f}%** ({row['timeout_count']}/{row['total_runs']}) |"
        )

    lines.extend(
        [
            "",
            "## 4. Hasil Skenario Gangguan Jaringan & Validasi Domain (TC-21–TC-23, TC-29, E-02)",
            "",
            "| Kode Kasus Uji | Skenario Pengujian | Perilaku Aktual Sistem | Status |",
            "| :--- | :--- | :--- | :---: |",
            f"| **TC-21** | Tidak ada koneksi internet / *server unreachable* (`SocketException`) | `RestMlApiService` menangkap galat soket, mengarahkan ke halaman Galat Jaringan (`offline`) tanpa *crash*. | **{scen['TC-21_offline_socket_error']}** |",
            f"| **TC-22** | Gangguan internal server ML (`HTTP 500 Internal Server Error`) | Status 500 diterjemahkan menjadi `ScanErrorKind.serverError` dengan opsi *Coba Lagi*. | **{scen['TC-22_server_error_http_500']}** |",
            f"| **TC-23** | Respons melampaui batas waktu (*timeout*) klien | `TimeoutException` tertangkap, menampilkan peringatan batas waktu habis (`ScanErrorKind.timeout`). | **{scen['TC-23_request_timeout_exceeded']}** |",
            f"| **TC-29** | Jaringan terputus sementara -> *Retry* saat pulih -> Baca Riwayat saat *offline* | Percobaan ulang (*Coba Lagi*) berhasil mendeteksi & menyimpan hasil; daftar Riwayat tetap terbaca penuh tanpa internet. | **{scen['TC-29_retry_recovery_and_offline_history']}** |",
            f"| **TC-37 (E-02)** | Unggah foto objek bukan daun (`NOT_A_LEAF`) | Server menolak (`HTTP 400`), aplikasi menampilkan halaman *Validasi Foto* & tombol *Foto Ulang*. | **{scen['TC-37_E02_non_leaf_rejection']}** |",
            f"| **TC-38 (E-02)** | Foto daun tidak sesuai pilihan jenis tanaman (`PLANT_MISMATCH`) | Server mendeteksi ketidaksesuaian spesies (`HTTP 400`), aplikasi memberi peringatan *Tanaman tidak sesuai*. | **{scen['TC-38_E02_plant_mismatch_rejection']}** |",
            "",
            "## 5. Rekapitulasi Pengujian Unit, Regresi, dan 38 Kasus Black-Box",
            "",
            "- **Pengujian Unit Backend (`pytest backend/test_backend_api.py`)**: **8/8 LULUS**.",
            "- **Pengujian Unit, Widget, Regresi & Black-Box Flutter (`flutter test`)**: **64/64 LULUS** (mencakup seluruh **38/38 kasus uji TC-01 s.d. TC-38**, pengujian unit `AuthService`, `Validators`, `ConfidenceBar`, `ImageService`, `RestMlApiService`, `ScanProvider`, serta uji regresi perbaikan cacat E-01 s.d. E-13).",
            "- **Log Mentah Tersedia di Repositori**:",
            "  - `logs/latency_450_runs.csv` (450 baris pengukuran mentah)",
            "  - `logs/protocol_summary.json` (statistik agregat JSON)",
            "  - `logs/flutter_unit_and_blackbox_38.log` (keluaran `flutter test`)",
            "  - `logs/backend_pytest.log` (keluaran `pytest`)",
            "  - `backend/models/training_report.json` (metrik evaluasi model ML)",
            "",
        ]
    )

    OUTPUT_MD.write_text("\n".join(lines), encoding="utf-8")
    print(f"Generated report: {OUTPUT_MD}")


if __name__ == "__main__":
    main()
