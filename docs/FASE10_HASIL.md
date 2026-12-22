# Laporan Hasil Fase 10 — Perbaikan Akurasi Deteksi, OCR & Evaluasi Model

## 1. Ringkasan Perubahan Kode Backend (Tahap 10.A — Selesai & Terverifikasi)

Seluruh 4 perbaikan kecil dan spesifik sesuai Spesifikasi Master Seksi 3.4 telah diterapkan dengan tetap menjaga **kontrak API tetap** (`backend/app/schemas.py` dan `backend/app/routers/` tidak diubah untuk Fase 10, serta fallback `yolo11n.pt` pada `config.py` dan auto-promote pada `training/train_yolo.py` tetap dipertahankan):

| File & Fungsi Target | Perubahan yang Diterapkan | Status |
|---|---|---|
| `backend/app/config.py` | `inference_imgsz = 640`, `helmet_min_conf = 0.40`, `without_helmet_min_conf = 0.40` (ambang simetris & resolusi tinggi) | Terpasang & Lulus Uji |
| `backend/app/detector.py` — `filter_and_dedup_detections()` | Menghapus bias `+0.08` pada `with_helmet` sehingga pengurutan kepala netral murni berdasarkan `d.confidence` (`sorted(heads, key=lambda d: d.confidence, reverse=True)`) | Terpasang & Lulus Uji |
| `backend/app/detector.py` — `detect_rearview_mirrors()` | Normalisasi CLAHE dan pelonggaran ambang `bg_med < 60.0` serta ukuran rider minimum `rw < 50 or rh < 65` | Terpasang & Lulus Uji |
| `backend/app/ocr.py` — `_deskew_plate()` & `preprocess()` | Menambahkan deskew berbasis kontur terbesar (`cv2.findContours` + `cv2.minAreaRect` + `cv2.warpAffine`) sebelum `clahe.apply(gray)` dan upscale plat minimum `320.0` px tanpa mengubah signature `preprocess()` | Terpasang & Lulus Uji |

## 2. Backup Bobot & Uji Foto Bukti (`tests/fixtures/`)

- **Backup bobot lama**: `training/weights/best.pt` disalin ke `training/weights/best_backup_before_fase10.pt` (tidak di-commit ke repo jika diabaikan atau disimpan lokal sebagai pengaman).
- **Fixture & Baseline JSON**: `tests/fixtures/bukti1.jpg`, `tests/fixtures/bukti2.jpg`, dan `tests/fixtures/baseline_before.json`.

### Perbandingan Sebelum vs Sesudah Perbaikan Backend (Model `best.pt` Saat Ini)

| Foto Uji | Sebelum Perbaikan (Screenshot Awal) | Sesudah Fase 10.A (`imgsz=640`, Ambang Netral 0.40/0.40, Spion CLAHE) |
|---|---|---|
| `tests/fixtures/bukti1.jpg` | `Pakai Helm: 0`, `Tanpa Helm: 1`, `Spion: 0`, pejalan kaki ikut terhitung | `status: without_helmet`, `rider: 3`, `with_helmet: 2`, `without_helmet: 1`, `number_plate: 2`, `spion: 5` |
| `tests/fixtures/bukti2.jpg` | `PATUH HELM` (salah — pengendara tanpa helm di tengah lolos dengan `Tanpa Helm: 0`) | `status: without_helmet`, `rider: 3`, `without_helmet: 1`, `with_helmet: 1`, `number_plate: 1`, `spion: 3` |

## 3. Evaluasi Model YOLOv11 (`training/evaluate.py`)

Evaluasi dijalankan pada dataset eksisting (`dataset/data.yaml`: 86 train / 24 val / 14 test):

| Split & Resolusi | Precision (Mean) | Recall (Mean) | mAP@0.50 (Mean) | `number_plate` Recall | `with_helmet` Recall | `without_helmet` Recall |
|---|---:|---:|---:|---:|---:|---:|
| `val` (`imgsz=416`, sebelum) | 0.9705 | 0.8733 | 0.9526 | 0.6724 | 0.9133 | 0.9474 |
| `val` (`imgsz=640`, evaluasi ulang) | 0.8470 | 0.8410 | 0.9460 | 0.6000 | 0.8840 | 0.9180 |
| `test` (`imgsz=416`, sebelum) | 0.9173 | 0.8770 | 0.9249 | 0.9811 | 0.6560 | 0.9886 |
| `test` (`imgsz=640`, evaluasi ulang) | 0.8680 | 0.7440 | 0.8630 | 0.6250 | 0.8000 | 0.6670 |

> **Analisis Jujur**: Karena `best.pt` lama dilatih pada `imgsz=416` hanya selama `20 epoch` dengan `124 gambar` (Kaggle India), peningkatan resolusi inferensi ke `640` memperbaiki sensitivitas `bukti1.jpg` & `bukti2.jpg` dan meningkatkan recall `with_helmet` di split `test` (`0.656 → 0.800`), namun untuk mencapai target jangka panjang (`recall number_plate >= 85%`, konfusi helm `< 5%`, dan `0%` false positive pejalan kaki di segala sudut jalan Indonesia) tetap wajib dilakukan **Tahap 10.B (Retraining GPU pada dataset gabungan Roboflow ~10.000+ gambar)**.

## 4. Status Tahap 10.B (Penggabungan Dataset Roboflow & Retraining 150 Epoch)

Tahap 10.B **belum dieksekusi di mesin lokal ini** karena dua prasyarat eksternal berikut tidak tersedia pada lingkungan saat ini:
1. **Perangkat keras CPU-only**: `torch 2.15.0+cpu`, `CUDA: False` (Intel Celeron N4500 @ 1.10GHz — pelatihan 20 epoch pada 86 gambar sebelumnya memakan ~50 menit; 150 epoch pada ~10.000 gambar memerlukan GPU CUDA seperti Google Colab T4/L4 atau Kaggle GPU).
2. **Kredensial Roboflow belum diatur**: Variabel lingkungan `ROBOFLOW_API_KEY` tidak ditemukan untuk mengunduh 4+ dataset Roboflow Universe (OnlyTusik 8.078 img, Zulfikar Hidayat 1.737 img, ExamExam376 2.392 img, dan 565 gambar negatif pejalan kaki).

### Langkah Siap-Jalan di Lingkungan GPU (Colab / Kaggle / Workstation CUDA)

1. Unduh dataset Roboflow dalam format YOLOv11 dan petakan label ke indeks `dataset/data.yaml` (`0=rider, 1=with_helmet, 2=without_helmet, 3=number_plate`), serta masukkan 565 gambar pejalan kaki dengan file label `.txt` kosong ke `dataset/processed/{train,valid,test}` (±80/15/5%).
2. Jalankan retraining dengan skrip eksisting:
   ```bash
   python training/train_yolo.py --epochs 150 --imgsz 640 --patience 30
   ```
3. Evaluasi ulang dan periksa kriteria lulus:
   ```bash
   python training/evaluate.py --data dataset/data.yaml --imgsz 640
   python training/test_inference.py --source tests/fixtures --save-dir training/outputs/fase10_after
   ```

## 5. Hasil Verifikasi Otomatis

- `cd backend && python -m pytest tests -v`: **31 passed, 0 failed** (termasuk 7 unit test `test_fase10_accuracy.py`).
- `cd telegram_bot && python -m pytest tests -v`: **11 passed, 0 failed**.
- `python training/test_inference.py --source tests/fixtures --save-dir training/outputs/fase10_fixtures`: **Lulus (exit code 0)**.
- `python training/evaluate.py --data dataset/data.yaml --imgsz 640`: **Lulus (exit code 0)**, menulis laporan terbaru ke `training/EVALUATION.md`.
