# Laporan Evaluasi Model YOLOv11 (`training/weights/best.pt`)

- **Model**: `best.pt` (YOLOv11n)
- **Resolusi Evaluasi (`imgsz`)**: `416`
- **Dataset**: 124 gambar total (`86` train / `24` valid / `14` test)

> **Catatan Penting Keterbatasan Dataset:**
> Ukuran dataset validasi (`24` gambar) dan uji (`14` gambar) sangat kecil, sehingga angka `mAP@0.50` yang tinggi bersifat optimistis dan belum sepenuhnya mencerminkan keragaman kondisi lapangan di Indonesia (malam hari, hujan, kemacetan, maupun sudut kamera bervariasi).

### Split `val`

- **Hasil tersimpan (confusion matrix & plot)**: `D:/Downloads/Projek-Deteksi-Pelanggaran-Helm-Pengendara/training/runs/eval/val`

| Kelas | Precision | Recall | mAP@0.50 | mAP@0.50:0.95 |
|---|---:|---:|---:|---:|
| **Semua (Mean)** | 0.9705 | 0.8733 | 0.9526 | 0.7507 |
| `rider` | 0.9794 | 0.9600 | 0.9971 | 0.8622 |
| `with_helmet` | 1.0000 | 0.9133 | 0.9338 | 0.7372 |
| `without_helmet` | 0.9024 | 0.9474 | 0.9876 | 0.7312 |
| `number_plate` | 1.0000 | 0.6724 | 0.8920 | 0.6720 |

### Split `test`

- **Hasil tersimpan (confusion matrix & plot)**: `D:/Downloads/Projek-Deteksi-Pelanggaran-Helm-Pengendara/training/runs/eval/test`

| Kelas | Precision | Recall | mAP@0.50 | mAP@0.50:0.95 |
|---|---:|---:|---:|---:|
| **Semua (Mean)** | 0.9173 | 0.8770 | 0.9249 | 0.7072 |
| `rider` | 0.8745 | 0.8824 | 0.9236 | 0.8196 |
| `with_helmet` | 0.8549 | 0.6560 | 0.7947 | 0.5701 |
| `without_helmet` | 1.0000 | 0.9886 | 1.0000 | 0.8164 |
| `number_plate` | 0.9401 | 0.9811 | 0.9814 | 0.6225 |
