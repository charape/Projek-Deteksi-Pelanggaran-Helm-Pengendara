# Laporan Evaluasi Model YOLOv11 (`training/weights/best.pt`)

- **Model**: `best.pt` (YOLOv11n)
- **Resolusi Evaluasi (`imgsz`)**: `640`
- **Dataset**: 124 gambar total (`86` train / `24` valid / `14` test)

> **Catatan Penting Keterbatasan Dataset:**
> Ukuran dataset validasi (`24` gambar) dan uji (`14` gambar) sangat kecil, sehingga angka `mAP@0.50` yang tinggi bersifat optimistis dan belum sepenuhnya mencerminkan keragaman kondisi lapangan di Indonesia (malam hari, hujan, kemacetan, maupun sudut kamera bervariasi).

### Split `val`

- **Hasil tersimpan (confusion matrix & plot)**: `D:/Downloads/Projek-Deteksi-Pelanggaran-Helm-Pengendara/training/runs/eval/val`

| Kelas | Precision | Recall | mAP@0.50 | mAP@0.50:0.95 |
|---|---:|---:|---:|---:|
| **Semua (Mean)** | 0.8468 | 0.8405 | 0.9456 | 0.6465 |
| `rider` | 0.9373 | 0.9600 | 0.9971 | 0.6812 |
| `with_helmet` | 0.7928 | 0.8843 | 0.9278 | 0.7008 |
| `without_helmet` | 0.6854 | 0.9177 | 0.9442 | 0.5706 |
| `number_plate` | 0.9718 | 0.6000 | 0.9132 | 0.6332 |

### Split `test`

- **Hasil tersimpan (confusion matrix & plot)**: `D:/Downloads/Projek-Deteksi-Pelanggaran-Helm-Pengendara/training/runs/eval/test`

| Kelas | Precision | Recall | mAP@0.50 | mAP@0.50:0.95 |
|---|---:|---:|---:|---:|
| **Semua (Mean)** | 0.8682 | 0.7436 | 0.8625 | 0.5606 |
| `rider` | 0.9041 | 0.8824 | 0.8832 | 0.6644 |
| `with_helmet` | 0.7056 | 0.8004 | 0.8399 | 0.6085 |
| `without_helmet` | 0.9619 | 0.6667 | 0.8568 | 0.3544 |
| `number_plate` | 0.9013 | 0.6250 | 0.8703 | 0.6149 |
