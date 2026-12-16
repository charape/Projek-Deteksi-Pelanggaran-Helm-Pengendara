"""Download dataset pengendara helm & plat nomor dari Kaggle."""

import os
import sys
import zipfile
from pathlib import Path

DATASET_SLUG = "aneesarom/rider-with-helmet-without-helmet-number-plate"
BASE_DIR = Path(__file__).resolve().parent
RAW_DIR = BASE_DIR / "raw"


def check_kaggle_credentials() -> bool:
    """Pastikan kredensial Kaggle tersedia via env var atau ~/.kaggle/kaggle.json."""
    if os.environ.get("KAGGLE_USERNAME") and os.environ.get("KAGGLE_KEY"):
        return True
    kaggle_json = Path.home() / ".kaggle" / "kaggle.json"
    return kaggle_json.exists()


def download_dataset() -> None:
    """Unduh dan ekstrak dataset dari Kaggle menggunakan Kaggle API."""
    if not check_kaggle_credentials():
        print(
            "[ERROR] Kredensial Kaggle belum ditemukan.\n"
            "Silakan lakukan salah satu langkah berikut:\n"
            "1. Unduh kaggle.json dari https://www.kaggle.com/settings (Create New Token)\n"
            f"   dan simpan ke: {Path.home() / '.kaggle' / 'kaggle.json'}\n"
            "2. Atau set environment variable KAGGLE_USERNAME dan KAGGLE_KEY."
        )
        sys.exit(1)

    try:
        from kaggle.api.kaggle_api_extended import KaggleApi
    except ImportError:
        print("[ERROR] Package 'kaggle' belum terpasang. Jalankan: pip install kaggle")
        sys.exit(1)

    RAW_DIR.mkdir(parents=True, exist_ok=True)
    api = KaggleApi()
    api.authenticate()

    print(f"[INFO] Mengunduh dataset '{DATASET_SLUG}' ke {RAW_DIR} ...")
    api.dataset_download_files(DATASET_SLUG, path=str(RAW_DIR), unzip=True)

    # Jika ada zip yang belum terekstrak, ekstrak otomatis
    for zip_path in RAW_DIR.glob("*.zip"):
        print(f"[INFO] Mengekstrak {zip_path.name} ...")
        with zipfile.ZipFile(zip_path, "r") as zf:
            zf.extractall(RAW_DIR)
        zip_path.unlink()

    print(f"[OK] Dataset selesai diunduh ke: {RAW_DIR}")


if __name__ == "__main__":
    download_dataset()
