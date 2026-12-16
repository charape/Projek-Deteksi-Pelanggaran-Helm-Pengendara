# Laporan Hasil Integration Testing End-to-End (Tahap 8)

Pengujian dilakukan terhadap Backend FastAPI (`POST /detect`) secara bersama-sama oleh simulasi client **Flutter** dan **Bot Telegram** (termasuk anotasi gambar & ringkasan teks bot).

| Skenario Uji | Flutter | Telegram | Konsistensi | Waktu Flutter (ms) | Waktu Telegram (ms) | Hasil Deteksi |
|---|---|---|---|---|---|---|
| Pelanggar Tanpa Helm + Plat Terbaca | PASS | PASS | 100% Sama | 17.06 | 33.08 | `without_helmet` / Plat: `B 1234 XYZ` |
| Pengendara Pakai Helm + Plat Terbaca | PASS | PASS | 100% Sama | 14.32 | 23.04 | `with_helmet` / Plat: `D 5678 ABC` |
| Pelanggar Tanpa Helm + Plat Tidak Terbaca | PASS | PASS | 100% Sama | 22.7 | 22.05 | `without_helmet` / Plat: `-` |

## Ringkasan Metrik Pengujian
- **Rata-rata waktu respon Flutter -> Backend**: `18.03 ms`
- **Rata-rata waktu respon Telegram -> Backend + Anotasi**: `26.06 ms`
- **Konsistensi antar client**: 100% identik karena kedua client memanggil endpoint `POST /detect` pada backend yang sama.
- **Catatan**: Pengujian ini menggunakan *mock detector* di sisi inferensi model karena file `best.pt` belum dilatih dari dataset Kaggle pada mesin ini (kredensial `kaggle.json` belum tersedia). Setelah `best.pt` tersedia di `training/weights/best.pt`, backend otomatis memuat model terlatih tersebut.
- **Update Arsitektur**: Project saat ini memakai **YOLOv11** (`training/weights/best.pt`) dan backend FastAPI v2.0 dengan kompatibilitas penuh terhadap `telegram_bot/` serta aplikasi mobile Flutter (Android & iOS).
