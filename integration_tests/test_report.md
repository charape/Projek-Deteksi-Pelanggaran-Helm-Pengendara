# Laporan Hasil Integration Testing End-to-End

Pengujian otomatis (`integration_tests/test_e2e.py`) menguji kompatibilitas skema dan alur request/response Backend FastAPI (`POST /detect`) terhadap simulasi client **Flutter** dan **Bot Telegram** (termasuk anotasi gambar & ringkasan teks bot).

> **Catatan Penting Mengenai Mode Uji (`Mock Detector`)**:
> Skrip `integration_tests/test_e2e.py` mengganti layanan inferensi dengan **`_MockDetector`** agar cepat dan dapat dijalankan di CI maupun lingkungan tanpa bobot/GPU. Oleh karena itu, angka waktu respons di bawah ini **mencerminkan latensi serialization/HTTP mock** dan **bukan latensi inferensi YOLOv11 + EasyOCR nyata**. Untuk mengukur latensi nyata pada gambar split uji (`dataset/processed/test/images`), jalankan manual `python integration_tests/benchmark_real.py`.

| Skenario Uji (`_MockDetector`) | Flutter | Telegram | Konsistensi | Waktu Mock Flutter (ms) | Waktu Mock Telegram (ms) | Hasil Deteksi Mock |
|---|---|---|---|---|---|---|
| Pelanggar Tanpa Helm + Plat Terbaca | PASS | PASS | 100% Sama | 17.06 | 33.08 | `without_helmet` / Plat: `B 1234 XYZ` |
| Pengendara Pakai Helm + Plat Terbaca | PASS | PASS | 100% Sama | 14.32 | 23.04 | `with_helmet` / Plat: `D 5678 ABC` |
| Pelanggar Tanpa Helm + Plat Tidak Terbaca | PASS | PASS | 100% Sama | 22.70 | 22.05 | `without_helmet` / Plat: `-` |

## Ringkasan & Catatan Arsitektur
- **Konsistensi antar client**: 100% identik karena client Flutter dan Bot Telegram memanggil endpoint backend yang sama.
- **Model Produksi**: Backend v2.0 otomatis memuat bobot **YOLOv11n** di `training/weights/best.pt` saat startup (`app.main.lifespan`). Hasil evaluasi model pada split `valid` (`24` gambar) dan `test` (`14` gambar) tercatat lengkap pada `training/EVALUATION.md`.
- **Benchmark Latensi Nyata**: Gunakan `python integration_tests/benchmark_real.py --limit 5` pada mesin target (CPU atau GPU) untuk mengukur waktu proses YOLOv11 + EasyOCR yang sesungguhnya.
