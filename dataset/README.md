# Dataset Deteksi Helm & Plat Nomor — CekHelm

## Sumber Dataset
- **Kaggle Slug**: [`aneesarom/rider-with-helmet-without-helmet-number-plate`](https://www.kaggle.com/datasets/aneesarom/rider-with-helmet-without-helmet-number-plate)
- **Skrip Pengunduh & Persiapan**: [download_dataset.py](download_dataset.py), [prepare_dataset.py](prepare_dataset.py)

## Struktur Kelas (`data.yaml`)
- `0`: `rider`
- `1`: `with_helmet`
- `2`: `without_helmet`
- `3`: `number_plate`

*(Catatan: `prepare_dataset.py` memetakan ulang indeks kelas mentah `classes.txt` (`0=with helmet, 1=without helmet, 2=rider, 3=number plate`) ke indeks standar di atas dan mengonversi berkas gambar GIF/AVIF menjadi JPEG RGB).*

## Statistik Split & Distribusi Anotasi (124 Gambar, 0 Tanpa Anotasi)

| Split | Gambar | `rider` | `with_helmet` | `without_helmet` | `number_plate` |
|---|---:|---:|---:|---:|---:|
| `train` | 86 | 101 | 55 | 80 | 97 |
| `valid` | 24 | 25 | 13 | 19 | 25 |
| `test` | 14 | 17 | 9 | 9 | 16 |
| **Total** | **124** | **143** | **77** | **108** | **138** |

## Keterbatasan Dataset
1. **Ukuran sangat kecil (`124` gambar)**: Split `valid` (24 gambar) dan `test` (14 gambar) belum cukup besar untuk merepresentasikan variasi lapangan dunia nyata secara statistik.
2. **Karakteristik plat nomor non-Indonesia**: Sebagian besar foto bersumber dari dataset luar negeri (India), sehingga format huruf/warna plat berbeda dengan TNKB Indonesia (hitam-putih / putih-hitam).
3. **Ketidakseimbangan kelas**: Anotasi `with_helmet` (`77`) lebih sedikit dibanding `without_helmet` (`108`), `number_plate` (`138`), dan `rider` (`143`).

## Saran Pengumpulan Data Tambahan
Untuk meningkatkan akurasi sebelum penerapan produksi di Indonesia, tambahkan minimal 500–1.000 foto lapangan lokal yang mencakup:
- Kondisi pencahayaan beragam (siang terik, sore, malam hari dengan lampu jalan).
- Cuaca hujan / buram gerak (*motion blur*).
- Skenario boncengan (2 pengendara pada satu motor, satu memakai helm dan satu tidak).
- Foto plat nomor TNKB Indonesia terbaru (latar putih tulisan hitam maupun latar hitam tulisan putih).
